import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/album.dart';
import '../models/artist.dart';
import '../models/track.dart';
import '../models/track_override.dart';
import 'local_file_store.dart';
import 'web_proxy_helper.dart';

typedef ResolvedTrackSource = ({
  Uri? uri,
  String? filePath,
  String? altYandexTrackId,
  bool isOverridden,
  String sourceLabel,
});

/// Manages user-configured overrides and full `FckCensorData` `list_v2.json`
/// parity: multi-ID (`id`/`realId`/`substituted`) audio & metadata spoofing,
/// restored album volumes, artist profile insertions (`artistsInsertions` +
/// `collectAutoInsertions`), and manual track metadata editing.
class OverrideService extends ChangeNotifier {
  OverrideService({http.Client? httpClient})
      : _client = httpClient ?? http.Client();

  static const String _legacyCatalogUrl =
      'https://raw.githubusercontent.com/Hazzz895/FckCensorData/refs/heads/main/list_v2.json';
  static const String defaultCatalogUrl =
      'https://raw.githubusercontent.com/fcensor-data/FkCensorData/refs/heads/main/list_v2.json';

  static const String _overridesKey = 'track_overrides_v1';
  static const String _manualMetaKey = 'manual_track_meta_v1';
  static const String _masterEnabledKey = 'override_master_enabled';
  static const String _catalogEnabledKey = 'remote_catalog_enabled';
  static const String _catalogUrlKey = 'remote_catalog_url';
  static const String _catalogCacheKey = 'remote_catalog_cache_v1';

  final http.Client _client;
  SharedPreferences? _prefs;

  final Map<String, TrackOverride> _manualOverrides = {};
  final Map<String, TrackMetadataOverride> _manualTrackMeta = {};

  final Map<String, String> _remoteCatalogMap = {};
  final Map<String, TrackMetadataOverride> _trackMetadataOverrides = {};
  final Map<String, AlbumMetadataOverride> _albumMetadataOverrides = {};
  final Map<String, ArtistMetadataOverride> _artistMetadataOverrides = {};
  final Map<String, ArtistInsertions> _artistInsertions = {};

  bool _masterEnabled = true;
  bool _remoteCatalogEnabled = true;
  String _remoteCatalogUrl = defaultCatalogUrl;
  String? _catalogStatusError;
  int _catalogEntryCount = 0;
  int _catalogMetaTrackCount = 0;
  int _catalogAlbumCount = 0;
  bool _isRefreshingCatalog = false;

  bool get masterEnabled => _masterEnabled;
  bool get remoteCatalogEnabled => _remoteCatalogEnabled;
  String get remoteCatalogUrl => _remoteCatalogUrl;
  String? get catalogStatusError => _catalogStatusError;
  int get catalogEntryCount => _catalogEntryCount;
  int get catalogMetaTrackCount => _catalogMetaTrackCount;
  int get catalogAlbumCount => _catalogAlbumCount;
  bool get isRefreshingCatalog => _isRefreshingCatalog;

  List<TrackOverride> get allManualOverrides =>
      _manualOverrides.values.toList(growable: false);

  /// All unique track IDs present in the loaded remote catalog (audio + metadata).
  List<String> get allCatalogTrackIds {
    final ids = <String>{
      ..._trackMetadataOverrides.keys,
      ..._remoteCatalogMap.keys,
    };
    return ids.toList(growable: false);
  }

  bool get _usesUrlTemplate =>
      _remoteCatalogEnabled &&
      _remoteCatalogUrl.trim().contains('{trackId}');

  bool get _isDefaultFckCensorCatalog =>
      _remoteCatalogUrl.trim().contains('FkCensorData') ||
      _remoteCatalogUrl.trim().contains('FckCensorData');

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    _masterEnabled = _prefs?.getBool(_masterEnabledKey) ?? true;

    final savedUrl = _prefs?.getString(_catalogUrlKey);
    final savedEnabled = _prefs?.getBool(_catalogEnabledKey);

    if (savedUrl == null ||
        (savedUrl.trim().isEmpty && savedEnabled != true) ||
        savedUrl.trim() == _legacyCatalogUrl) {
      _remoteCatalogEnabled = true;
      _remoteCatalogUrl = defaultCatalogUrl;
      await _prefs?.setBool(_catalogEnabledKey, true);
      await _prefs?.setString(_catalogUrlKey, defaultCatalogUrl);
      if (savedUrl?.trim() == _legacyCatalogUrl) {
        await _prefs?.remove(_catalogCacheKey);
      }
    } else {
      _remoteCatalogEnabled = savedEnabled ?? true;
      _remoteCatalogUrl = savedUrl;
    }

    final rawJson = _prefs?.getString(_overridesKey);
    if (rawJson != null && rawJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawJson);
        if (decoded is List<dynamic>) {
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              final entry = TrackOverride.fromJson(item);
              if (entry.trackId.isNotEmpty) {
                _manualOverrides[entry.trackId] = entry;
              }
            }
          }
        }
      } catch (_) {}
    }

    final rawMetaJson = _prefs?.getString(_manualMetaKey);
    if (rawMetaJson != null && rawMetaJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawMetaJson);
        if (decoded is Map<String, dynamic>) {
          for (final entry in decoded.entries) {
            if (entry.value is Map<String, dynamic>) {
              _manualTrackMeta[entry.key] = TrackMetadataOverride.fromJson(
                entry.value as Map<String, dynamic>,
              );
            }
          }
        }
      } catch (_) {}
    }

    if (_remoteCatalogEnabled &&
        _remoteCatalogUrl.trim().isNotEmpty &&
        !_usesUrlTemplate) {
      final cachedCatalog = _prefs?.getString(_catalogCacheKey);
      if (cachedCatalog != null && cachedCatalog.isNotEmpty) {
        try {
          parseCatalogPayload(jsonDecode(cachedCatalog));
        } catch (_) {}
      }
      unawaited(refreshRemoteCatalog());
    }
    notifyListeners();
  }

  bool hasManualOverride(String trackId) =>
      _manualOverrides.containsKey(trackId);

  TrackOverride? getManualOverride(String trackId) =>
      _manualOverrides[trackId];

  TrackMetadataOverride? getManualTrackMeta(String trackId) =>
      _manualTrackMeta[trackId];

  bool hasAnyAvailableOverride(String trackId) {
    final manual = _manualOverrides[trackId];
    if (manual != null && manual.enabled) return true;
    if (_manualTrackMeta.containsKey(trackId)) return true;
    if (_remoteCatalogEnabled) {
      if (_remoteCatalogMap.containsKey(trackId)) return true;
      if (_trackMetadataOverrides.containsKey(trackId)) return true;
    }
    return false;
  }

  bool hasAnyAvailableOverrideForTrack(Track track) {
    for (final id in track.candidateIds) {
      if (hasAnyAvailableOverride(id)) return true;
    }
    return false;
  }

  /// Searches spoofed/restored track metadata in the catalog by title or artist
  /// so hidden/censored tracks appear in Search even if Yandex Search hides them.
  List<String> searchCatalogMetadataTrackIds(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty || !_masterEnabled) return const [];

    final matches = <String>[];
    final combinedKeys = <String>{
      ..._manualTrackMeta.keys,
      if (_remoteCatalogEnabled) ..._trackMetadataOverrides.keys,
    };

    for (final id in combinedKeys) {
      final manual = _manualTrackMeta[id];
      final remote = _remoteCatalogEnabled ? _trackMetadataOverrides[id] : null;
      final title = (manual?.title ?? remote?.title ?? '').toLowerCase();
      final artists =
          (manual?.artists ?? remote?.artists ?? const []).join(' ').toLowerCase();

      if (title.contains(q) || artists.contains(q)) {
        matches.add(id);
      }
    }
    return matches;
  }

  /// Applies manual + catalog metadata overrides across all `track.candidateIds`,
  /// plus album-level cover inheritance (`spoofTrack` parity with FckCensor).
  Track applyTrackMetadata(Track track) {
    if (!_masterEnabled) return track;

    TrackMetadataOverride? merged;
    var hasAudio = false;

    for (final id in track.candidateIds) {
      final manual = _manualTrackMeta[id];
      if (manual != null) {
        merged = merged != null ? merged.mergeWith(manual) : manual;
      }
      final manualAudio = _manualOverrides[id];
      if (manualAudio != null && manualAudio.enabled) {
        hasAudio = true;
      }
      if (_remoteCatalogEnabled) {
        final remote = _trackMetadataOverrides[id];
        if (remote != null) {
          merged = merged != null ? merged.mergeWith(remote) : remote;
        }
        if (_remoteCatalogMap.containsKey(id)) {
          hasAudio = true;
        }
      }
    }

    String? inheritedAlbumCover;
    if (_remoteCatalogEnabled &&
        track.albumId != null &&
        (merged?.coverUri == null || merged!.coverUri!.isEmpty)) {
      inheritedAlbumCover = _albumMetadataOverrides[track.albumId!]?.coverUri;
    }

    if (merged == null && !hasAudio && inheritedAlbumCover == null) {
      return track;
    }

    return track.copyWith(
      title: merged?.title,
      version: merged?.version,
      artists: (merged?.artists != null && merged!.artists!.isNotEmpty)
          ? merged.artists
          : null,
      artistRefs: (merged?.artistRefs != null && merged!.artistRefs!.isNotEmpty)
          ? merged.artistRefs
          : null,
      coverUri: merged?.coverUri ?? inheritedAlbumCover,
      durationMs: merged?.durationMs,
      available: hasAudio ? true : track.available,
    );
  }

  Album applyAlbumMetadata(Album album) {
    if (!_masterEnabled || !_remoteCatalogEnabled) return album;
    final meta = _albumMetadataOverrides[album.id];
    if (meta == null) return album;

    return album.copyWith(
      title: meta.title,
      artists: (meta.artists != null && meta.artists!.isNotEmpty)
          ? meta.artists
          : null,
      artistRefs: (meta.artistRefs != null && meta.artistRefs!.isNotEmpty)
          ? meta.artistRefs
          : null,
      coverUri: meta.coverUri,
    );
  }

  Artist applyArtistMetadata(Artist artist) {
    if (!_masterEnabled || !_remoteCatalogEnabled) return artist;
    final meta = _artistMetadataOverrides[artist.id];
    if (meta == null) return artist;
    return artist.copyWith(
      name: meta.name,
      coverUri: meta.coverUri,
    );
  }

  List<List<String>>? getAlbumRestoredVolumes(String albumId) {
    if (!_masterEnabled || !_remoteCatalogEnabled) return null;
    return _albumMetadataOverrides[albumId]?.volumes;
  }

  AlbumMetadataOverride? getAlbumMetadataOverride(String albumId) {
    if (!_masterEnabled || !_remoteCatalogEnabled) return null;
    return _albumMetadataOverrides[albumId];
  }

  /// Builds a standalone [Track] from catalog/manual metadata when Yandex API
  /// does not return the track (e.g. completely removed tracks).
  Track? buildSyntheticTrack(String trackId) {
    if (!_masterEnabled) return null;
    const sentinel = '__betka_missing__';
    final built = applyTrackMetadata(
      Track(
        id: trackId,
        title: sentinel,
        artists: const [],
        durationMs: 0,
      ),
    );
    if (built.title == sentinel || built.title.isEmpty) return null;
    return built;
  }

  ArtistInsertions? getArtistInsertions(String artistId) {
    if (!_masterEnabled || !_remoteCatalogEnabled) return null;
    return _artistInsertions[artistId];
  }

  Future<void> setManualTrackMetadata(
    String trackId, {
    String? title,
    String? artistName,
    String? coverUri,
  }) async {
    final cleanTitle = title?.trim();
    final cleanArtist = artistName?.trim();
    final cleanCover = coverUri?.trim();

    if ((cleanTitle == null || cleanTitle.isEmpty) &&
        (cleanArtist == null || cleanArtist.isEmpty) &&
        (cleanCover == null || cleanCover.isEmpty)) {
      _manualTrackMeta.remove(trackId);
    } else {
      _manualTrackMeta[trackId] = TrackMetadataOverride(
        title: (cleanTitle != null && cleanTitle.isNotEmpty) ? cleanTitle : null,
        artists: (cleanArtist != null && cleanArtist.isNotEmpty)
            ? cleanArtist
                .split(',')
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty)
                .toList()
            : null,
        coverUri:
            (cleanCover != null && cleanCover.isNotEmpty) ? cleanCover : null,
      );
    }

    await _prefs?.setString(
      _manualMetaKey,
      jsonEncode(
        _manualTrackMeta.map((k, v) => MapEntry(k, v.toJson())),
      ),
    );
    notifyListeners();
  }

  Future<void> toggleMasterEnabled(bool value) async {
    _masterEnabled = value;
    await _prefs?.setBool(_masterEnabledKey, value);
    notifyListeners();
  }

  Future<void> toggleOverrideEnabled(String trackId, bool enabled) async {
    final existing = _manualOverrides[trackId];
    if (existing == null) return;
    _manualOverrides[trackId] = existing.copyWith(enabled: enabled);
    await _persistOverrides();
    notifyListeners();
  }

  Future<TrackOverride?> pickLocalFileForTrack(Track track) async {
    final PlatformFile? picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['mp3', 'm4a', 'wav', 'flac', 'aac'],
    );
    if (picked == null) return null;

    final ext = _extractExtension(picked.name);
    final safeId = track.id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');

    final storedLocation = await saveOverrideAudio(
      safeTrackId: safeId,
      extension: ext,
      sourcePath: picked.path,
      readBytes: picked.readAsBytes,
    );

    final override = TrackOverride(
      trackId: track.id,
      type: OverrideSourceType.localFile,
      value: storedLocation,
      label: picked.name,
      enabled: true,
      trackTitle: track.displayTitle,
      trackArtist: track.artistNames,
    );
    _manualOverrides[track.id] = override;
    await _persistOverrides();
    notifyListeners();
    return override;
  }

  Future<void> setRemoteUrlOverride(
    Track track,
    String url, {
    String? label,
  }) async {
    final cleanUrl = url.trim();
    if (cleanUrl.isEmpty) return;

    _manualOverrides[track.id] = TrackOverride(
      trackId: track.id,
      type: OverrideSourceType.remoteUrl,
      value: cleanUrl,
      label: (label != null && label.trim().isNotEmpty)
          ? label.trim()
          : 'URL-подмена',
      enabled: true,
      trackTitle: track.displayTitle,
      trackArtist: track.artistNames,
    );
    await _persistOverrides();
    notifyListeners();
  }

  Future<void> setAlternateTrackIdOverride(
    Track track,
    String altTrackId, {
    String? label,
  }) async {
    final cleanId = altTrackId.trim().split(':').first;
    if (cleanId.isEmpty) return;

    _manualOverrides[track.id] = TrackOverride(
      trackId: track.id,
      type: OverrideSourceType.alternateTrackId,
      value: cleanId,
      label: (label != null && label.trim().isNotEmpty)
          ? label.trim()
          : 'ID: $cleanId',
      enabled: true,
      trackTitle: track.displayTitle,
      trackArtist: track.artistNames,
    );
    await _persistOverrides();
    notifyListeners();
  }

  Future<void> removeOverride(String trackId) async {
    final removed = _manualOverrides.remove(trackId);
    if (removed != null && removed.type == OverrideSourceType.localFile) {
      await deleteLocalOverride(removed.value);
    }
    await _persistOverrides();
    notifyListeners();
  }

  Future<void> resetCatalogToDefault() {
    return updateRemoteCatalog(enabled: true, url: defaultCatalogUrl);
  }

  Future<void> updateRemoteCatalog({
    required bool enabled,
    required String url,
  }) async {
    _remoteCatalogEnabled = enabled;
    _remoteCatalogUrl = url.trim();
    await _prefs?.setBool(_catalogEnabledKey, _remoteCatalogEnabled);
    await _prefs?.setString(_catalogUrlKey, _remoteCatalogUrl);

    if (_remoteCatalogEnabled && _remoteCatalogUrl.isNotEmpty) {
      if (_usesUrlTemplate) {
        _clearCatalogMaps();
      } else {
        await refreshRemoteCatalog();
      }
    } else {
      _clearCatalogMaps();
    }
    notifyListeners();
  }

  Future<void> refreshRemoteCatalog() async {
    final url = _remoteCatalogUrl.trim();
    if (url.isEmpty || url.contains('{trackId}')) {
      _catalogStatusError = null;
      notifyListeners();
      return;
    }

    _isRefreshingCatalog = true;
    _catalogStatusError = null;
    notifyListeners();

    try {
      final response = await _client
          .get(maybeProxyUri(Uri.parse(url)))
          .timeout(const Duration(seconds: 20));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('HTTP ${response.statusCode}');
      }

      final bodyText = utf8.decode(response.bodyBytes);
      parseCatalogPayload(jsonDecode(bodyText));
      await _prefs?.setString(_catalogCacheKey, bodyText);
    } catch (e) {
      _catalogStatusError = 'Не удалось загрузить каталог: $e';
    } finally {
      _isRefreshingCatalog = false;
      notifyListeners();
    }
  }

  @visibleForTesting
  void parseCatalogPayload(dynamic decoded) {
    _clearCatalogMaps();

    if (decoded is Map<String, dynamic> &&
        decoded['sources'] is List<dynamic>) {
      _parseFckCensorV2Sources(decoded['sources'] as List<dynamic>);
    } else if (decoded is Map<String, dynamic>) {
      final dynamic tracksNode = decoded['tracks'] is Map<String, dynamic>
          ? decoded['tracks']
          : decoded;
      if (tracksNode is Map<String, dynamic>) {
        for (final entry in tracksNode.entries) {
          final value = entry.value;
          if (value is String && value.trim().isNotEmpty) {
            _remoteCatalogMap[entry.key] = _ensureHttps(value.trim());
          } else if (value is Map<String, dynamic> && value['url'] is String) {
            final entryUrl = (value['url'] as String).trim();
            if (entryUrl.isNotEmpty) {
              _remoteCatalogMap[entry.key] = _ensureHttps(entryUrl);
            }
          }
        }
      }
    }

    _catalogEntryCount = _remoteCatalogMap.length;
    _catalogMetaTrackCount = _trackMetadataOverrides.length;
    _catalogAlbumCount = _albumMetadataOverrides.length;
  }

  void _parseFckCensorV2Sources(List<dynamic> sources) {
    final trackInsertionsByArtist = <String, List<ArtistInsertionEntry>>{};
    final albumInsertionsByArtist = <String, List<ArtistInsertionEntry>>{};

    void addInsertion(
      Map<String, List<ArtistInsertionEntry>> map,
      String artistId,
      ArtistInsertionEntry entry,
    ) {
      final list = map.putIfAbsent(artistId, () => <ArtistInsertionEntry>[]);
      if (!list.any((e) => e.releaseId == entry.releaseId)) {
        list.add(entry);
      }
    }

    for (final rawSource in sources) {
      if (rawSource is! Map<String, dynamic>) continue;

      final artistsMap = rawSource['artists'];
      if (artistsMap is Map<String, dynamic>) {
        for (final entry in artistsMap.entries) {
          if (entry.value is Map<String, dynamic> &&
              !_artistMetadataOverrides.containsKey(entry.key)) {
            final json = entry.value as Map<String, dynamic>;
            _artistMetadataOverrides[entry.key] = ArtistMetadataOverride(
              name: (json['name'] as String?)?.trim(),
              coverUri: (json['coverUri'] as String?)?.trim(),
            );
          }
        }
      }

      final explicitInsertions = rawSource['artistsInsertions'];
      if (explicitInsertions is Map<String, dynamic>) {
        for (final entry in explicitInsertions.entries) {
          final artistId = entry.key;
          final val = entry.value;
          if (val is Map<String, dynamic>) {
            final rawTracks = val['tracks'];
            if (rawTracks is List<dynamic>) {
              for (final item in rawTracks) {
                final parsed = _parseInsertionEntry(item);
                if (parsed != null) {
                  addInsertion(trackInsertionsByArtist, artistId, parsed);
                }
              }
            }
            final rawAlbums = val['albums'];
            if (rawAlbums is List<dynamic>) {
              for (final item in rawAlbums) {
                final parsed = _parseInsertionEntry(item);
                if (parsed != null) {
                  addInsertion(albumInsertionsByArtist, artistId, parsed);
                }
              }
            }
          }
        }
      }

      final tracksMap = rawSource['tracks'];
      if (tracksMap is Map<String, dynamic>) {
        for (final entry in tracksMap.entries) {
          if (entry.value is Map<String, dynamic>) {
            final rawTrack = entry.value as Map<String, dynamic>;
            final meta = _parseTrackMeta(rawTrack);
            final existing = _trackMetadataOverrides[entry.key];
            _trackMetadataOverrides[entry.key] =
                existing != null ? existing.mergeWith(meta) : meta;

            // FckCensor collectAutoInsertions parity:
            final fckMeta = rawTrack['__fckCensor'];
            final hasNullIndex = fckMeta is Map<String, dynamic> &&
                fckMeta.containsKey('insertionIndex') &&
                fckMeta['insertionIndex'] == null;
            if (!hasNullIndex && meta.artistRefs != null) {
              final idxRaw = fckMeta is Map<String, dynamic>
                  ? fckMeta['insertionIndex']
                  : null;
              final idx =
                  idxRaw is int ? idxRaw : int.tryParse('${idxRaw ?? ''}');
              for (final artistRef in meta.artistRefs!) {
                addInsertion(
                  trackInsertionsByArtist,
                  artistRef.id,
                  ArtistInsertionEntry(releaseId: entry.key, index: idx),
                );
              }
            }
          }
        }
      }

      final albumsMap = rawSource['albums'];
      if (albumsMap is Map<String, dynamic>) {
        for (final entry in albumsMap.entries) {
          if (entry.value is Map<String, dynamic> &&
              !_albumMetadataOverrides.containsKey(entry.key)) {
            final rawAlbum = entry.value as Map<String, dynamic>;
            final meta = _parseAlbumMeta(rawAlbum);
            _albumMetadataOverrides[entry.key] = meta;

            final fckMeta = rawAlbum['__fckCensor'];
            final hasNullIndex = fckMeta is Map<String, dynamic> &&
                fckMeta.containsKey('insertionIndex') &&
                fckMeta['insertionIndex'] == null;
            if (!hasNullIndex && meta.artistRefs != null) {
              final idxRaw = fckMeta is Map<String, dynamic>
                  ? fckMeta['insertionIndex']
                  : null;
              final idx =
                  idxRaw is int ? idxRaw : int.tryParse('${idxRaw ?? ''}');
              for (final artistRef in meta.artistRefs!) {
                addInsertion(
                  albumInsertionsByArtist,
                  artistRef.id,
                  ArtistInsertionEntry(releaseId: entry.key, index: idx),
                );
              }
            }
          }
        }
      }

      final storages = rawSource['tracksStorages'];
      if (storages is List<dynamic>) {
        for (final rawStorage in storages) {
          if (rawStorage is! Map<String, dynamic>) continue;
          final rawTemplate = (rawStorage['urlTemplate'] as String?)?.trim();
          final template = rawTemplate != null && rawTemplate.isNotEmpty
              ? _ensureHttps(rawTemplate)
              : null;

          final trackIds = rawStorage['trackIds'];
          if (trackIds is List<dynamic>) {
            for (final item in trackIds) {
              String? trackId;
              int? durationMs;
              if (item is int || item is String) {
                trackId = '$item';
              } else if (item is Map<String, dynamic> && item['id'] != null) {
                trackId = '${item['id']}';
                final rawDur = item['durationMs'];
                durationMs =
                    rawDur is int ? rawDur : int.tryParse('$rawDur');
              }

              if (trackId == null || trackId.isEmpty) continue;
              if (template != null) {
                _remoteCatalogMap.putIfAbsent(
                  trackId,
                  () => template.replaceAll('%%', trackId!),
                );
              }
              if (durationMs != null) {
                final durMeta = TrackMetadataOverride(durationMs: durationMs);
                final existing = _trackMetadataOverrides[trackId];
                _trackMetadataOverrides[trackId] =
                    existing != null ? existing.mergeWith(durMeta) : durMeta;
              }
            }
          }

          final storageTracks = rawStorage['tracks'];
          if (storageTracks is Map<String, dynamic>) {
            for (final entry in storageTracks.entries) {
              final trackId = entry.key;
              final val = entry.value;
              String? rawUrl;
              int? durationMs;

              if (val is String || val is int) {
                rawUrl = '$val'.trim();
              } else if (val is Map<String, dynamic>) {
                if (val['url'] != null) {
                  rawUrl = '${val['url']}'.trim();
                }
                final rawDur = val['durationMs'];
                durationMs =
                    rawDur is int ? rawDur : int.tryParse('$rawDur');
              }

              if (rawUrl != null && rawUrl.isNotEmpty) {
                final resolved = (!rawUrl.contains('://') && template != null)
                    ? template.replaceAll('%%', rawUrl)
                    : _ensureHttps(rawUrl);
                _remoteCatalogMap.putIfAbsent(trackId, () => resolved);
              }

              if (durationMs != null) {
                final durMeta = TrackMetadataOverride(durationMs: durationMs);
                final existing = _trackMetadataOverrides[trackId];
                _trackMetadataOverrides[trackId] =
                    existing != null ? existing.mergeWith(durMeta) : durMeta;
              }
            }
          }
        }
      }
    }

    // FckCensor inheritAlbumCovers parity:
    for (final albumMeta in _albumMetadataOverrides.values) {
      final cover = albumMeta.coverUri;
      final volumes = albumMeta.volumes;
      if (cover == null || cover.isEmpty || volumes == null) continue;
      for (final disc in volumes) {
        for (final tid in disc) {
          final existing = _trackMetadataOverrides[tid];
          if (existing != null &&
              (existing.coverUri == null || existing.coverUri!.isEmpty)) {
            _trackMetadataOverrides[tid] =
                existing.mergeWith(TrackMetadataOverride(coverUri: cover));
          }
        }
      }
    }

    final allArtistIds = <String>{
      ...trackInsertionsByArtist.keys,
      ...albumInsertionsByArtist.keys,
    };
    for (final aid in allArtistIds) {
      _artistInsertions[aid] = ArtistInsertions(
        tracks: trackInsertionsByArtist[aid] ?? const [],
        albums: albumInsertionsByArtist[aid] ?? const [],
      );
    }
  }

  ArtistInsertionEntry? _parseInsertionEntry(dynamic item) {
    if (item is int || item is String) {
      return ArtistInsertionEntry(releaseId: '$item');
    }
    if (item is Map<String, dynamic>) {
      final rawId = item['releaseId'] ?? item['id'];
      if (rawId == null) return null;
      final rawIdx = item['index'];
      final idx = rawIdx is int ? rawIdx : int.tryParse('${rawIdx ?? ''}');
      return ArtistInsertionEntry(releaseId: '$rawId', index: idx);
    }
    return null;
  }

  TrackMetadataOverride _parseTrackMeta(Map<String, dynamic> json) {
    final parsedArtists = _extractArtists(json['artists']);
    final rawDur = json['durationMs'];
    final durationMs = rawDur is int
        ? rawDur
        : (rawDur != null ? int.tryParse('$rawDur') : null);
    final fckMeta = json['__fckCensor'];
    final rawLyrics = fckMeta is Map<String, dynamic>
        ? (fckMeta['lyrics'] as String?)?.trim()
        : null;
    final lyricsUrl = (rawLyrics != null && rawLyrics.isNotEmpty)
        ? _ensureHttps(rawLyrics)
        : null;

    return TrackMetadataOverride(
      title: (json['title'] as String?)?.trim(),
      version: (json['version'] as String?)?.trim(),
      artists: parsedArtists.names.isNotEmpty ? parsedArtists.names : null,
      artistRefs: parsedArtists.refs.isNotEmpty ? parsedArtists.refs : null,
      coverUri: (json['coverUri'] as String?)?.trim(),
      durationMs: durationMs,
      lyricsUrl: lyricsUrl,
    );
  }

  /// Fetches uncensored lyrics from `FkCensorData` if available for [track],
  /// stripping LRC timestamps (`[00:12.34]`) and metadata tags (`[ar:...]`).
  Future<String?> getCatalogLyrics(Track track) async {
    if (!_masterEnabled || !_remoteCatalogEnabled) return null;
    String? url;
    for (final id in track.candidateIds) {
      final candidate = _trackMetadataOverrides[id]?.lyricsUrl;
      if (candidate != null && candidate.isNotEmpty) {
        url = candidate;
        break;
      }
    }
    if (url == null) return null;

    try {
      final response = await _client
          .get(maybeProxyUri(Uri.parse(url)))
          .timeout(const Duration(seconds: 12));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }
      final rawText = utf8.decode(response.bodyBytes);
      final isLrc = url.split('?').first.toLowerCase().endsWith('.lrc');
      final formatted = isLrc ? lrcToPlainText(rawText) : rawText.trim();
      return formatted.isNotEmpty ? formatted : null;
    } catch (_) {
      return null;
    }
  }

  @visibleForTesting
  static String lrcToPlainText(String lrc) {
    final lines = <String>[];
    final tagRegex = RegExp(r'\[[^\]]*\]');
    for (final raw in lrc.split('\n')) {
      final trimmed = raw.trim();
      final withoutTags = trimmed.replaceAll(tagRegex, '').trim();
      if (withoutTags.isEmpty &&
          trimmed.startsWith('[') &&
          trimmed.contains(':') &&
          !RegExp(r'^\[\d+:\d+').hasMatch(trimmed)) {
        continue;
      }
      lines.add(withoutTags);
    }
    return lines.join('\n').trim();
  }

  AlbumMetadataOverride _parseAlbumMeta(Map<String, dynamic> json) {
    final parsedArtists = _extractArtists(json['artists']);
    List<List<String>>? volumes;
    final rawVolumes = json['volumes'];
    if (rawVolumes is List<dynamic>) {
      final parsedDiscs = <List<String>>[];
      for (final rawDisc in rawVolumes) {
        if (rawDisc is List<dynamic>) {
          final discIds = <String>[];
          for (final item in rawDisc) {
            if (item is int || item is String) {
              discIds.add('$item');
            } else if (item is Map<String, dynamic> && item['id'] != null) {
              discIds.add('${item['id']}');
            }
          }
          if (discIds.isNotEmpty) {
            parsedDiscs.add(discIds);
          }
        }
      }
      if (parsedDiscs.isNotEmpty) {
        volumes = parsedDiscs;
      }
    }

    return AlbumMetadataOverride(
      title: (json['title'] as String?)?.trim(),
      artists: parsedArtists.names.isNotEmpty ? parsedArtists.names : null,
      artistRefs: parsedArtists.refs.isNotEmpty ? parsedArtists.refs : null,
      coverUri: (json['coverUri'] as String?)?.trim(),
      volumes: volumes,
    );
  }

  ({List<String> names, List<ArtistRef> refs}) _extractArtists(
    dynamic rawArtists,
  ) {
    if (rawArtists is! List<dynamic>) {
      return (names: const [], refs: const []);
    }
    final names = <String>[];
    final refs = <ArtistRef>[];
    for (final item in rawArtists) {
      if (item is Map<String, dynamic>) {
        final name = (item['name'] as String?)?.trim();
        if (name != null && name.isNotEmpty) {
          names.add(name);
          if (item['id'] != null) {
            refs.add(ArtistRef(id: '${item['id']}', name: name));
          }
        }
      } else if (item is String && item.trim().isNotEmpty) {
        names.add(item.trim());
      }
    }
    return (names: names, refs: refs);
  }

  void _clearCatalogMaps() {
    _remoteCatalogMap.clear();
    _trackMetadataOverrides.clear();
    _albumMetadataOverrides.clear();
    _artistMetadataOverrides.clear();
    _artistInsertions.clear();
    _catalogEntryCount = 0;
    _catalogMetaTrackCount = 0;
    _catalogAlbumCount = 0;
  }

  String _ensureHttps(String url) {
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return url;
    }
    return 'https://$url';
  }

  /// Resolves override across all `track.candidateIds` (`id`, `realId`, `substitutedId`).
  /// Also chains `alternateTrackId` through the remote catalog so linking a re-upload
  /// to an uncensored catalog ID plays the uncensored audio automatically.
  Future<ResolvedTrackSource> resolveOverrideForTrack(
    Track track, {
    bool forceOriginalYandex = false,
  }) async {
    if (forceOriginalYandex || !_masterEnabled) {
      return (
        uri: null,
        filePath: null,
        altYandexTrackId: null,
        isOverridden: false,
        sourceLabel: 'Яндекс Музыка',
      );
    }

    for (final candidateId in track.candidateIds) {
      final result = await resolveOverride(
        candidateId,
        forceOriginalYandex: false,
      );
      if (result.isOverridden) {
        if (result.altYandexTrackId != null) {
          final chained = await resolveOverride(
            result.altYandexTrackId!,
            forceOriginalYandex: false,
          );
          if (chained.isOverridden &&
              (chained.uri != null || chained.filePath != null)) {
            return chained;
          }
        }
        return result;
      }
    }

    return (
      uri: null,
      filePath: null,
      altYandexTrackId: null,
      isOverridden: false,
      sourceLabel: 'Яндекс Музыка',
    );
  }

  Future<ResolvedTrackSource> resolveOverride(
    String trackId, {
    bool forceOriginalYandex = false,
  }) async {
    if (forceOriginalYandex || !_masterEnabled) {
      return (
        uri: null,
        filePath: null,
        altYandexTrackId: null,
        isOverridden: false,
        sourceLabel: 'Яндекс Музыка',
      );
    }

    final manual = _manualOverrides[trackId];
    if (manual != null && manual.enabled) {
      switch (manual.type) {
        case OverrideSourceType.localFile:
          final resolved = await resolveLocalOverrideLocation(manual.value);
          if (resolved.filePath != null || resolved.webUri != null) {
            return (
              uri: resolved.webUri,
              filePath: resolved.filePath,
              altYandexTrackId: null,
              isOverridden: true,
              sourceLabel: 'Файл: ${manual.label}',
            );
          }
          break;
        case OverrideSourceType.remoteUrl:
          final parsed = Uri.tryParse(manual.value);
          if (parsed != null && parsed.hasScheme) {
            return (
              uri: parsed,
              filePath: null,
              altYandexTrackId: null,
              isOverridden: true,
              sourceLabel: manual.label,
            );
          }
          break;
        case OverrideSourceType.alternateTrackId:
          return (
            uri: null,
            filePath: null,
            altYandexTrackId: manual.value,
            isOverridden: true,
            sourceLabel: 'Другой ID (${manual.value})',
          );
      }
    }

    if (_remoteCatalogEnabled) {
      final mappedUrl = _remoteCatalogMap[trackId];
      if (mappedUrl != null) {
        final parsed = Uri.tryParse(mappedUrl);
        if (parsed != null && parsed.hasScheme) {
          return (
            uri: parsed,
            filePath: null,
            altYandexTrackId: null,
            isOverridden: true,
            sourceLabel: _isDefaultFckCensorCatalog
                ? 'Без цензуры (FkCensorData)'
                : 'Внешний каталог',
          );
        }
      }

      if (_usesUrlTemplate) {
        final candidateUrl =
            _remoteCatalogUrl.trim().replaceAll('{trackId}', trackId);
        final parsed = Uri.tryParse(candidateUrl);
        if (parsed != null && parsed.hasScheme) {
          try {
            final headResp = await _client
                .head(maybeProxyUri(parsed))
                .timeout(const Duration(seconds: 3));
            if (headResp.statusCode >= 200 && headResp.statusCode < 300) {
              return (
                uri: parsed,
                filePath: null,
                altYandexTrackId: null,
                isOverridden: true,
                sourceLabel: 'Внешний каталог',
              );
            }
          } catch (_) {}
        }
      }
    }

    return (
      uri: null,
      filePath: null,
      altYandexTrackId: null,
      isOverridden: false,
      sourceLabel: 'Яндекс Музыка',
    );
  }

  Future<void> _persistOverrides() async {
    final persistable = _manualOverrides.values
        .where((e) => !e.value.startsWith('webmem:'))
        .map((e) => e.toJson())
        .toList(growable: false);
    await _prefs?.setString(_overridesKey, jsonEncode(persistable));
  }

  String _extractExtension(String fileName) {
    final dot = fileName.lastIndexOf('.');
    if (dot == -1 || dot == fileName.length - 1) return 'mp3';
    return fileName.substring(dot + 1).toLowerCase();
  }
}
