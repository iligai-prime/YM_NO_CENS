import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/track.dart';
import 'local_file_store.dart';
import 'override_service.dart';
import 'web_proxy_helper.dart';
import 'yandex_music_api.dart';

class _DownloadedEntry {
  const _DownloadedEntry({
    required this.track,
    required this.storedLocation,
  });

  final Track track;
  final String storedLocation;

  Map<String, dynamic> toJson() => {
        'id': track.id,
        'albumId': track.albumId,
        'title': track.title,
        'version': track.version,
        'artists': track.artists,
        'albumTitle': track.albumTitle,
        'coverUri': track.coverUri,
        'durationMs': track.durationMs,
        'explicit': track.explicit,
        'storedLocation': storedLocation,
      };

  factory _DownloadedEntry.fromJson(Map<String, dynamic> json) {
    final rawArtists = json['artists'] as List<dynamic>? ?? const [];
    final track = Track(
      id: '${json['id'] ?? ''}',
      albumId: json['albumId'] as String?,
      title: (json['title'] as String?) ?? 'Без названия',
      version: json['version'] as String?,
      artists: rawArtists.whereType<String>().toList(growable: false),
      albumTitle: json['albumTitle'] as String?,
      coverUri: json['coverUri'] as String?,
      durationMs: (json['durationMs'] as int?) ?? 0,
      explicit: (json['explicit'] as bool?) ?? false,
      available: true,
    );
    return _DownloadedEntry(
      track: track,
      storedLocation: (json['storedLocation'] as String?) ?? '',
    );
  }
}

/// Manages permanent offline downloads of tracks (respecting uncensored
/// FkCensorData / manual overrides) and batch "Download All" queues.
class DownloadService extends ChangeNotifier {
  DownloadService({
    required this.api,
    required this.overrideService,
    http.Client? httpClient,
  }) : _client = httpClient ?? http.Client();

  static const String _storageKey = 'downloaded_tracks_v1';

  final YandexMusicApi api;
  final OverrideService overrideService;
  final http.Client _client;

  SharedPreferences? _prefs;
  final Map<String, _DownloadedEntry> _entries = {};
  final Set<String> _activeDownloads = {};

  bool _isBatchRunning = false;
  bool _batchCancelled = false;
  int _batchCompleted = 0;
  int _batchTotal = 0;

  bool get isBatchDownloading => _isBatchRunning;
  int get batchCompleted => _batchCompleted;
  int get batchTotal => _batchTotal;

  List<Track> get downloadedTracks => _entries.values
      .map((e) => e.track)
      .toList(growable: false)
      .reversed
      .toList(growable: false);

  bool isDownloaded(String trackId) => _entries.containsKey(trackId);
  bool isDownloading(String trackId) => _activeDownloads.contains(trackId);

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs?.getString(_storageKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List<dynamic>) {
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              final entry = _DownloadedEntry.fromJson(item);
              if (entry.track.id.isNotEmpty &&
                  entry.storedLocation.isNotEmpty &&
                  !entry.storedLocation.startsWith('webdl:')) {
                _entries[entry.track.id] = entry;
              }
            }
          }
        }
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<({String? filePath, Uri? webUri})> resolveOfflineAudio(
    String trackId,
  ) async {
    final entry = _entries[trackId];
    if (entry == null) return (filePath: null, webUri: null);
    final resolved = await resolveDownloadedAudioLocation(entry.storedLocation);
    if (resolved.filePath == null && resolved.webUri == null) {
      _entries.remove(trackId);
      unawaited(_persist());
      notifyListeners();
    }
    return resolved;
  }

  Future<bool> downloadTrack(Track track) async {
    if (_entries.containsKey(track.id) || _activeDownloads.contains(track.id)) {
      return _entries.containsKey(track.id);
    }

    _activeDownloads.add(track.id);
    notifyListeners();

    try {
      final displayTrack = overrideService.applyTrackMetadata(track);
      final resolved = await overrideService.resolveOverrideForTrack(track);

      late final Uint8List bytes;
      if (resolved.filePath != null) {
        bytes = await readLocalFileBytes(resolved.filePath!);
      } else {
        final Uri targetUri;
        if (resolved.uri != null) {
          targetUri = resolved.uri!;
        } else {
          final targetId = resolved.altYandexTrackId ?? track.id;
          targetUri = await api.getDirectStreamUrl(targetId);
        }

        final resp = await _client
            .get(maybeProxyUri(targetUri))
            .timeout(const Duration(seconds: 45));
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
          throw Exception('HTTP ${resp.statusCode}');
        }
        bytes = resp.bodyBytes;
      }

      final stored = await savePermanentDownloadAudio(
        trackId: track.id,
        bytes: bytes,
      );

      _entries[track.id] = _DownloadedEntry(
        track: displayTrack,
        storedLocation: stored,
      );
      await _persist();
      return true;
    } catch (_) {
      return false;
    } finally {
      _activeDownloads.remove(track.id);
      notifyListeners();
    }
  }

  Future<void> downloadAll(List<Track> tracks) async {
    if (_isBatchRunning) return;

    final pending = tracks
        .where((t) => !_entries.containsKey(t.id))
        .toList(growable: false);
    if (pending.isEmpty) return;

    _isBatchRunning = true;
    _batchCancelled = false;
    _batchCompleted = 0;
    _batchTotal = pending.length;
    notifyListeners();

    var cursor = 0;
    Future<void> worker() async {
      while (!_batchCancelled) {
        if (cursor >= pending.length) break;
        final track = pending[cursor++];
        await downloadTrack(track);
        _batchCompleted++;
        notifyListeners();
      }
    }

    const concurrency = 3;
    await Future.wait(
      List.generate(
        pending.length < concurrency ? pending.length : concurrency,
        (_) => worker(),
      ),
    );

    _isBatchRunning = false;
    _batchCancelled = false;
    notifyListeners();
  }

  void cancelBatchDownload() {
    if (_isBatchRunning) {
      _batchCancelled = true;
      notifyListeners();
    }
  }

  Future<void> removeDownload(String trackId) async {
    final removed = _entries.remove(trackId);
    if (removed != null) {
      await deleteDownloadedAudioFile(removed.storedLocation);
      await _persist();
      notifyListeners();
    }
  }

  Future<void> _persist() async {
    final persistable = _entries.values
        .where((e) => !e.storedLocation.startsWith('webdl:'))
        .map((e) => e.toJson())
        .toList(growable: false);
    await _prefs?.setString(_storageKey, jsonEncode(persistable));
  }
}
