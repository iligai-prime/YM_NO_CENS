import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/track.dart';
import '../models/track_override.dart';

typedef ResolvedTrackSource = ({
  Uri? uri,
  String? filePath,
  String? altYandexTrackId,
  bool isOverridden,
  String sourceLabel,
});

/// Manages user-configured track overrides (local audio files, direct URLs,
/// alternate Yandex track IDs, and an optional external JSON/template catalog)
/// so older/original versions of re-uploaded tracks can replace the stream.
class OverrideService extends ChangeNotifier {
  OverrideService({http.Client? httpClient})
      : _client = httpClient ?? http.Client();

  static const String _overridesKey = 'track_overrides_v1';
  static const String _masterEnabledKey = 'override_master_enabled';
  static const String _catalogEnabledKey = 'remote_catalog_enabled';
  static const String _catalogUrlKey = 'remote_catalog_url';

  final http.Client _client;
  SharedPreferences? _prefs;

  final Map<String, TrackOverride> _manualOverrides = {};
  final Map<String, String> _remoteCatalogMap = {};

  bool _masterEnabled = true;
  bool _remoteCatalogEnabled = false;
  String _remoteCatalogUrl = '';
  String? _catalogStatusError;
  int _catalogEntryCount = 0;
  bool _isRefreshingCatalog = false;

  bool get masterEnabled => _masterEnabled;
  bool get remoteCatalogEnabled => _remoteCatalogEnabled;
  String get remoteCatalogUrl => _remoteCatalogUrl;
  String? get catalogStatusError => _catalogStatusError;
  int get catalogEntryCount => _catalogEntryCount;
  bool get isRefreshingCatalog => _isRefreshingCatalog;

  List<TrackOverride> get allManualOverrides =>
      _manualOverrides.values.toList(growable: false);

  bool get _usesUrlTemplate =>
      _remoteCatalogEnabled &&
      _remoteCatalogUrl.trim().contains('{trackId}');

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    _masterEnabled = _prefs?.getBool(_masterEnabledKey) ?? true;
    _remoteCatalogEnabled = _prefs?.getBool(_catalogEnabledKey) ?? false;
    _remoteCatalogUrl = _prefs?.getString(_catalogUrlKey) ?? '';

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
      } catch (_) {
        // Ignore corrupt cache and start clean.
      }
    }

    if (_remoteCatalogEnabled &&
        _remoteCatalogUrl.trim().isNotEmpty &&
        !_usesUrlTemplate) {
      await refreshRemoteCatalog();
    }
    notifyListeners();
  }

  bool hasManualOverride(String trackId) =>
      _manualOverrides.containsKey(trackId);

  TrackOverride? getManualOverride(String trackId) =>
      _manualOverrides[trackId];

  bool hasAnyAvailableOverride(String trackId) {
    final manual = _manualOverrides[trackId];
    if (manual != null && manual.enabled) return true;
    if (_remoteCatalogEnabled && _remoteCatalogMap.containsKey(trackId)) {
      return true;
    }
    return false;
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

  /// Picks an audio file from the iOS Files app / device storage and copies
  /// it into the app's Documents/overrides directory.
  Future<TrackOverride?> pickLocalFileForTrack(Track track) async {
    final PlatformFile? picked = await FilePicker.platform.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['mp3', 'm4a', 'wav', 'flac', 'aac'],
    );
    if (picked == null) return null;

    final docsDir = await getApplicationDocumentsDirectory();
    final overridesDir = Directory('${docsDir.path}/overrides');
    if (!await overridesDir.exists()) {
      await overridesDir.create(recursive: true);
    }

    final ext = _extractExtension(picked.name);
    final safeId = track.id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final destPath = '${overridesDir.path}/$safeId.$ext';

    if (picked.path != null && picked.path!.isNotEmpty) {
      await File(picked.path!).copy(destPath);
    } else {
      final bytes = await picked.readAsBytes();
      await File(destPath).writeAsBytes(bytes, flush: true);
    }

    final override = TrackOverride(
      trackId: track.id,
      type: OverrideSourceType.localFile,
      value: destPath,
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
    final cleanId = altTrackId.trim();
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
      try {
        final file = File(removed.value);
        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {
        // Ignore cleanup failure.
      }
    }
    await _persistOverrides();
    notifyListeners();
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
        _remoteCatalogMap.clear();
        _catalogStatusError = null;
        _catalogEntryCount = 0;
      } else {
        await refreshRemoteCatalog();
      }
    } else {
      _remoteCatalogMap.clear();
      _catalogStatusError = null;
      _catalogEntryCount = 0;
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
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 12));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('HTTP ${response.statusCode}');
      }

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      final parsedMap = <String, String>{};

      if (decoded is Map<String, dynamic>) {
        final dynamic tracksNode = decoded['tracks'] is Map<String, dynamic>
            ? decoded['tracks']
            : decoded;
        if (tracksNode is Map<String, dynamic>) {
          for (final entry in tracksNode.entries) {
            final value = entry.value;
            if (value is String && value.trim().isNotEmpty) {
              parsedMap[entry.key] = value.trim();
            } else if (value is Map<String, dynamic> &&
                value['url'] is String) {
              final entryUrl = (value['url'] as String).trim();
              if (entryUrl.isNotEmpty) {
                parsedMap[entry.key] = entryUrl;
              }
            }
          }
        }
      }

      _remoteCatalogMap
        ..clear()
        ..addAll(parsedMap);
      _catalogEntryCount = _remoteCatalogMap.length;
    } catch (e) {
      _catalogStatusError = 'Не удалось загрузить каталог: $e';
    } finally {
      _isRefreshingCatalog = false;
      notifyListeners();
    }
  }

  /// Resolves the playback source for [trackId].
  /// Returns standard Yandex Music fallback when overrides are disabled or absent.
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
          final file = File(manual.value);
          if (await file.exists()) {
            return (
              uri: null,
              filePath: manual.value,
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
            sourceLabel: 'Внешний каталог',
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
                .head(parsed)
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
          } catch (_) {
            // Template did not return an audio file; fall back to Yandex.
          }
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
    final encoded = jsonEncode(
      _manualOverrides.values.map((e) => e.toJson()).toList(growable: false),
    );
    await _prefs?.setString(_overridesKey, encoded);
  }

  String _extractExtension(String fileName) {
    final dot = fileName.lastIndexOf('.');
    if (dot == -1 || dot == fileName.length - 1) return 'mp3';
    return fileName.substring(dot + 1).toLowerCase();
  }
}
