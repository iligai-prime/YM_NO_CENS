import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../models/track.dart';
import 'audio_handler.dart';
import 'download_service.dart';
import 'local_file_store.dart';
import 'override_service.dart';
import 'yandex_music_api.dart';

/// Central playback state controller bridging Yandex Music API,
/// Offline Downloads, FkCensorData Overrides, and native iOS `AVQueuePlayer`.
class PlayerController extends ChangeNotifier {
  PlayerController({
    required this.api,
    required this.overrideService,
    required this.downloadService,
    required this.audioHandler,
  }) {
    audioHandler.onSkipToNext = skipToNext;
    audioHandler.onSkipToPrevious = skipToPrevious;
    audioHandler.onTrackCompleted = _handleTrackCompleted;
    audioHandler.onNativeIndexChanged = _handleNativeIndexChanged;

    _posSub = audioHandler.positionStream.listen((pos) {
      _position = pos;
      notifyListeners();
    });
    _durSub = audioHandler.durationStream.listen((dur) {
      _duration = dur ?? Duration.zero;
      notifyListeners();
    });
    _playSub = audioHandler.playingStream.listen((playing) {
      _isPlaying = playing;
      if (playing && _isLoadingTrack) {
        _isLoadingTrack = false;
      }
      notifyListeners();
    });
  }

  final YandexMusicApi api;
  final OverrideService overrideService;
  final DownloadService downloadService;
  final WaveAudioHandler audioHandler;

  late final StreamSubscription<Duration> _posSub;
  late final StreamSubscription<Duration?> _durSub;
  late final StreamSubscription<bool> _playSub;

  int? _uid;
  List<Track> _queue = const [];
  int _currentIndex = -1;
  int _nativeBaseQueueIndex = 0;
  int _loadGeneration = 0;
  final Set<int> _enqueuedQueueIndices = {};

  bool _isMyWaveMode = false;
  String? _currentWaveBatchId;
  bool _isFetchingWaveTail = false;

  bool _isLoadingTrack = false;
  String? _errorMessage;

  bool _isCurrentTrackOverridden = false;
  String _currentSourceLabel = 'Яндекс Музыка';
  bool _forceYandexForCurrent = false;

  Set<String> _likedTrackIds = {};
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _isPlaying = false;
  bool _isRepeatingOne = false;

  List<Track> get queue => _queue;
  int get currentIndex => _currentIndex;
  Track? get currentTrack => (_currentIndex >= 0 && _currentIndex < _queue.length)
      ? _queue[_currentIndex]
      : null;

  bool get isMyWaveMode => _isMyWaveMode;
  bool get isLoadingTrack => _isLoadingTrack;
  String? get errorMessage => _errorMessage;

  bool get isCurrentTrackOverridden => _isCurrentTrackOverridden;
  String get currentSourceLabel => _currentSourceLabel;
  bool get forceYandexForCurrent => _forceYandexForCurrent;

  Set<String> get likedTrackIds => _likedTrackIds;
  Duration get position => _position;
  Duration get duration => _duration.inMilliseconds > 0
      ? _duration
      : (currentTrack?.duration ?? Duration.zero);
  bool get isPlaying => _isPlaying;
  bool get isRepeatingOne => _isRepeatingOne;

  bool isLiked(String trackId) => _likedTrackIds.contains(trackId);

  Future<void> onAuthenticated(int uid) async {
    _uid = uid;
    await refreshLikes();
  }

  Future<void> refreshLikes() async {
    final uid = _uid;
    if (uid == null) return;
    try {
      _likedTrackIds = await api.getLikedTrackIds(uid);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> startMyWave() async {
    _isLoadingTrack = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final batch = await api.getMyWaveTracks();
      if (batch.tracks.isEmpty) {
        throw YandexApiException('Моя волна вернула пустой список.');
      }

      _queue = List<Track>.from(batch.tracks);
      _currentIndex = 0;
      _isMyWaveMode = true;
      _currentWaveBatchId = batch.batchId;

      unawaited(api.sendWaveFeedback(
        batchId: batch.batchId,
        type: 'radioStarted',
      ));

      await _loadCurrentTrack();
    } catch (e) {
      _errorMessage = e.toString();
      _isLoadingTrack = false;
      notifyListeners();
    }
  }

  Future<void> playTracks(
    List<Track> tracks, {
    int initialIndex = 0,
    bool shuffle = false,
  }) async {
    if (tracks.isEmpty) return;

    final list = List<Track>.from(tracks);
    if (shuffle) {
      list.shuffle();
      initialIndex = 0;
    }

    _queue = list;
    _currentIndex = initialIndex.clamp(0, list.length - 1);
    _isMyWaveMode = false;
    _currentWaveBatchId = null;
    await _loadCurrentTrack();
  }

  Future<void> jumpToQueueIndex(int index) async {
    if (index < 0 || index >= _queue.length) return;
    _currentIndex = index;
    await _loadCurrentTrack();
  }

  /// Inserts [track] right after the currently playing track.
  Future<void> playNext(Track track) async {
    if (_queue.isEmpty) {
      await playTracks([track]);
      return;
    }
    final insertIndex = (_currentIndex + 1).clamp(0, _queue.length);
    _queue.insert(insertIndex, track);
    notifyListeners();
    await audioHandler.truncateAfterCurrent();
    unawaited(_prefetchNextTracks(_loadGeneration));
  }

  /// Appends [track] to the end of the current playback queue.
  Future<void> addToQueue(Track track) async {
    if (_queue.isEmpty) {
      await playTracks([track]);
      return;
    }
    final wasLast = _currentIndex == _queue.length - 1;
    _queue.add(track);
    notifyListeners();
    if (wasLast) {
      unawaited(_prefetchNextTracks(_loadGeneration));
    }
  }

  Future<void> togglePlayPause() async {
    if (currentTrack == null) return;
    if (_isPlaying) {
      await audioHandler.pause();
    } else {
      await audioHandler.play();
    }
  }

  Future<void> seek(Duration pos) async {
    await audioHandler.seek(pos);
  }

  Future<void> toggleRepeatOne() async {
    _isRepeatingOne = !_isRepeatingOne;
    await audioHandler.setRepeatOne(_isRepeatingOne);
    notifyListeners();
  }

  Future<void> skipToNext() async {
    if (_queue.isEmpty) return;

    final prevTrack = currentTrack;
    if (_isMyWaveMode && _currentWaveBatchId != null && prevTrack != null) {
      unawaited(api.sendWaveFeedback(
        batchId: _currentWaveBatchId!,
        type: 'skip',
        trackId: prevTrack.fullId,
        totalPlayedSeconds: _position.inMilliseconds / 1000.0,
      ));
    }

    if (audioHandler.hasNextInNativeQueue && !_forceYandexForCurrent) {
      await audioHandler.seekToNextInNativeQueue();
      return;
    }

    if (_currentIndex + 1 < _queue.length) {
      _currentIndex++;
      await _loadCurrentTrack();
      _maybePrefetchWave();
    } else if (_isMyWaveMode) {
      await _fetchMoreWaveTracks(advanceAfter: true);
    } else {
      _currentIndex = 0;
      await _loadCurrentTrack();
    }
  }

  Future<void> skipToPrevious() async {
    if (_queue.isEmpty) return;

    if (_position.inSeconds > 3) {
      await seek(Duration.zero);
      return;
    }

    if (_currentIndex > 0) {
      _currentIndex--;
      await _loadCurrentTrack();
    } else {
      await seek(Duration.zero);
    }
  }

  Future<void> toggleSourceForCurrentTrack() async {
    if (currentTrack == null) return;
    final resumePosition = _position;
    _forceYandexForCurrent = !_forceYandexForCurrent;
    await _loadCurrentTrack(
      initialPosition: resumePosition,
      resetForceFlag: false,
    );
  }

  Future<void> reloadCurrentTrack() async {
    if (currentTrack == null) return;
    final resumePosition = _position;
    await _loadCurrentTrack(
      initialPosition: resumePosition,
      resetForceFlag: true,
    );
  }

  Future<void> toggleLike(Track track) async {
    final uid = _uid;
    if (uid == null) return;

    final wasLiked = isLiked(track.id);
    if (wasLiked) {
      _likedTrackIds.remove(track.id);
    } else {
      _likedTrackIds.add(track.id);
    }
    notifyListeners();

    try {
      if (wasLiked) {
        await api.unlikeTrack(uid, track);
      } else {
        await api.likeTrack(uid, track);
      }
      if (_isMyWaveMode && _currentWaveBatchId != null && !wasLiked) {
        unawaited(api.sendWaveFeedback(
          batchId: _currentWaveBatchId!,
          type: 'like',
          trackId: track.fullId,
        ));
      }
    } catch (_) {
      if (wasLiked) {
        _likedTrackIds.add(track.id);
      } else {
        _likedTrackIds.remove(track.id);
      }
      notifyListeners();
    }
  }

  /// Fired when iOS native `AVQueuePlayer` automatically advances to the next
  /// pre-enqueued track (including on the Lock Screen!).
  void _handleNativeIndexChanged(int nativeIdx) {
    final targetQueueIndex = _nativeBaseQueueIndex + nativeIdx;
    if (targetQueueIndex < 0 ||
        targetQueueIndex >= _queue.length ||
        targetQueueIndex == _currentIndex) {
      return;
    }

    final finishedTrack = currentTrack;
    if (_isMyWaveMode && _currentWaveBatchId != null && finishedTrack != null) {
      unawaited(api.sendWaveFeedback(
        batchId: _currentWaveBatchId!,
        type: 'trackFinished',
        trackId: finishedTrack.fullId,
        totalPlayedSeconds: duration.inMilliseconds / 1000.0,
      ));
    }

    _currentIndex = targetQueueIndex;
    _forceYandexForCurrent = false;
    _position = Duration.zero;
    _isLoadingTrack = false;

    final newTrack = currentTrack!;
    _isCurrentTrackOverridden =
        overrideService.hasAnyAvailableOverrideForTrack(newTrack);
    _currentSourceLabel = _isCurrentTrackOverridden
        ? 'Без цензуры (FkCensorData)'
        : 'Яндекс Музыка';
    notifyListeners();

    if (_isMyWaveMode && _currentWaveBatchId != null) {
      unawaited(api.sendWaveFeedback(
        batchId: _currentWaveBatchId!,
        type: 'trackStarted',
        trackId: newTrack.fullId,
      ));
    }

    _maybePrefetchWave();
    unawaited(_prefetchNextTracks(_loadGeneration));
  }

  void _handleTrackCompleted() {
    if (_isRepeatingOne) return;

    final finishedTrack = currentTrack;
    if (_isMyWaveMode && _currentWaveBatchId != null && finishedTrack != null) {
      unawaited(api.sendWaveFeedback(
        batchId: _currentWaveBatchId!,
        type: 'trackFinished',
        trackId: finishedTrack.fullId,
        totalPlayedSeconds: duration.inMilliseconds / 1000.0,
      ));
    }

    if (_currentIndex + 1 < _queue.length) {
      _currentIndex++;
      unawaited(_loadCurrentTrack());
      _maybePrefetchWave();
    } else if (_isMyWaveMode) {
      unawaited(_fetchMoreWaveTracks(advanceAfter: true));
    }
  }

  Future<
      ({
        AudioSource source,
        MediaItem item,
        bool isOverridden,
        String sourceLabel,
      })> _resolveAudioSourceForTrack(
    Track track, {
    bool forceOriginalYandex = false,
  }) async {
    final displayTrack = forceOriginalYandex
        ? track
        : overrideService.applyTrackMetadata(track);

    final coverUrlStr = displayTrack.coverUrl(size: 600);
    final mediaItem = MediaItem(
      id: track.id,
      title: displayTrack.displayTitle,
      artist: displayTrack.artistNames,
      album: displayTrack.albumTitle ?? '',
      duration: displayTrack.duration,
      artUri: coverUrlStr != null ? Uri.tryParse(coverUrlStr) : null,
    );

    if (!forceOriginalYandex) {
      final offline = await downloadService.resolveOfflineAudio(track.id);
      if (offline.filePath != null) {
        return (
          source: AudioSource.file(offline.filePath!),
          item: mediaItem,
          isOverridden:
              overrideService.hasAnyAvailableOverrideForTrack(track),
          sourceLabel: 'Скачано (Офлайн)',
        );
      }
      if (offline.webUri != null) {
        return (
          source: AudioSource.uri(offline.webUri!),
          item: mediaItem,
          isOverridden:
              overrideService.hasAnyAvailableOverrideForTrack(track),
          sourceLabel: 'Скачано (Офлайн)',
        );
      }
    }

    final resolved = await overrideService.resolveOverrideForTrack(
      track,
      forceOriginalYandex: forceOriginalYandex,
    );

    if (resolved.filePath != null) {
      return (
        source: AudioSource.file(resolved.filePath!),
        item: mediaItem,
        isOverridden: resolved.isOverridden,
        sourceLabel: resolved.sourceLabel,
      );
    }

    if (resolved.uri != null) {
      final prepared = await prepareRemoteAudioForPlayback(
        trackId: track.id,
        uri: resolved.uri!,
      );
      if (prepared.filePath != null) {
        return (
          source: AudioSource.file(prepared.filePath!),
          item: mediaItem,
          isOverridden: resolved.isOverridden,
          sourceLabel: resolved.sourceLabel,
        );
      }
      return (
        source: AudioSource.uri(prepared.webUri!),
        item: mediaItem,
        isOverridden: resolved.isOverridden,
        sourceLabel: resolved.sourceLabel,
      );
    }

    final targetTrackId = resolved.altYandexTrackId ?? track.id;
    final streamUri = await api.getDirectStreamUrl(targetTrackId);
    return (
      source: AudioSource.uri(streamUri),
      item: mediaItem,
      isOverridden: resolved.isOverridden,
      sourceLabel: resolved.sourceLabel,
    );
  }

  Future<void> _loadCurrentTrack({
    Duration? initialPosition,
    bool resetForceFlag = true,
  }) async {
    final track = currentTrack;
    if (track == null) return;

    final gen = ++_loadGeneration;
    if (resetForceFlag) {
      _forceYandexForCurrent = false;
    }

    _isLoadingTrack = true;
    _errorMessage = null;
    if (initialPosition == null) {
      _position = Duration.zero;
    }
    notifyListeners();

    try {
      final resolved = await _resolveAudioSourceForTrack(
        track,
        forceOriginalYandex: _forceYandexForCurrent,
      );
      if (gen != _loadGeneration) return;

      _isCurrentTrackOverridden = resolved.isOverridden;
      _currentSourceLabel = resolved.sourceLabel;

      _nativeBaseQueueIndex = _currentIndex;
      _enqueuedQueueIndices
        ..clear()
        ..add(_currentIndex);

      await audioHandler.setQueueAndPlay(
        resolved.source,
        resolved.item,
        initialPosition: initialPosition,
      );
      if (gen != _loadGeneration) return;

      if (_isMyWaveMode && _currentWaveBatchId != null) {
        unawaited(api.sendWaveFeedback(
          batchId: _currentWaveBatchId!,
          type: 'trackStarted',
          trackId: track.fullId,
        ));
      }

      unawaited(_prefetchNextTracks(gen));
    } catch (e) {
      if (gen == _loadGeneration) {
        _errorMessage = 'Не удалось воспроизвести "${track.title}": $e';
      }
    } finally {
      if (gen == _loadGeneration) {
        _isLoadingTrack = false;
        notifyListeners();
      }
    }
  }

  /// Pre-resolves the next 2 tracks and appends the immediate next track to
  /// iOS `AVQueuePlayer` so Lock Screen transitions & skips are instantaneous.
  Future<void> _prefetchNextTracks(int gen) async {
    for (final offset in const [1, 2]) {
      if (gen != _loadGeneration) return;
      final nextIdx = _currentIndex + offset;
      if (nextIdx >= _queue.length) {
        _maybePrefetchWave();
        break;
      }
      if (_enqueuedQueueIndices.contains(nextIdx)) continue;

      try {
        final resolved = await _resolveAudioSourceForTrack(_queue[nextIdx]);
        if (gen != _loadGeneration) return;
        if (nextIdx == _currentIndex + 1 ||
            (_enqueuedQueueIndices.contains(nextIdx - 1) && offset == 2)) {
          await audioHandler.appendToQueue(resolved.source, resolved.item);
          _enqueuedQueueIndices.add(nextIdx);
        }
      } catch (_) {
        // Ignore silent prefetch errors.
      }
    }
  }

  void _maybePrefetchWave() {
    if (_isMyWaveMode && _currentIndex >= _queue.length - 2) {
      unawaited(_fetchMoreWaveTracks(advanceAfter: false));
    }
  }

  Future<void> _fetchMoreWaveTracks({required bool advanceAfter}) async {
    if (_isFetchingWaveTail) return;
    _isFetchingWaveTail = true;
    try {
      final tailId = _queue.isNotEmpty ? _queue.last.fullId : null;
      final batch = await api.getMyWaveTracks(queueTrackId: tailId);
      if (batch.tracks.isNotEmpty) {
        _queue = [..._queue, ...batch.tracks];
        _currentWaveBatchId = batch.batchId;
        notifyListeners();
        if (advanceAfter && _currentIndex + 1 < _queue.length) {
          _currentIndex++;
          await _loadCurrentTrack();
        } else {
          unawaited(_prefetchNextTracks(_loadGeneration));
        }
      }
    } catch (_) {
    } finally {
      _isFetchingWaveTail = false;
    }
  }

  @override
  void dispose() {
    _posSub.cancel();
    _durSub.cancel();
    _playSub.cancel();
    super.dispose();
  }
}
