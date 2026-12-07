import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';

import '../models/track.dart';
import 'audio_handler.dart';
import 'local_file_store.dart';
import 'override_service.dart';
import 'yandex_music_api.dart';

/// Central playback state controller bridging Yandex Music API,
/// Track Version Overrides, and the iOS background AudioHandler.
class PlayerController extends ChangeNotifier {
  PlayerController({
    required this.api,
    required this.overrideService,
    required this.audioHandler,
  }) {
    audioHandler.onSkipToNext = skipToNext;
    audioHandler.onSkipToPrevious = skipToPrevious;
    audioHandler.onTrackCompleted = _handleTrackCompleted;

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
  final WaveAudioHandler audioHandler;

  late final StreamSubscription<Duration> _posSub;
  late final StreamSubscription<Duration?> _durSub;
  late final StreamSubscription<bool> _playSub;

  int? _uid;
  List<Track> _queue = const [];
  int _currentIndex = -1;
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
    } catch (_) {
      // Keep previous likes on transient network error.
    }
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

  /// Switches the active track instantaneously between the user's override
  /// (older/original version) and the standard Yandex Music stream.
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
      // Revert optimistic update on failure.
      if (wasLiked) {
        _likedTrackIds.add(track.id);
      } else {
        _likedTrackIds.remove(track.id);
      }
      notifyListeners();
    }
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

  Future<void> _loadCurrentTrack({
    Duration? initialPosition,
    bool resetForceFlag = true,
  }) async {
    final track = currentTrack;
    if (track == null) return;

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
      final resolved = await overrideService.resolveOverrideForTrack(
        track,
        forceOriginalYandex: _forceYandexForCurrent,
      );

      _isCurrentTrackOverridden = resolved.isOverridden;
      _currentSourceLabel = resolved.sourceLabel;

      final displayTrack = _forceYandexForCurrent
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

      if (resolved.filePath != null) {
        await audioHandler.playFile(
          resolved.filePath!,
          mediaItem,
          initialPosition: initialPosition,
        );
      } else if (resolved.uri != null) {
        final prepared = await prepareRemoteAudioForPlayback(
          trackId: track.id,
          uri: resolved.uri!,
        );
        if (prepared.filePath != null) {
          await audioHandler.playFile(
            prepared.filePath!,
            mediaItem,
            initialPosition: initialPosition,
          );
        } else if (prepared.webUri != null) {
          await audioHandler.playUri(
            prepared.webUri!,
            mediaItem,
            initialPosition: initialPosition,
          );
        }
      } else {
        final targetTrackId = resolved.altYandexTrackId ?? track.id;
        final streamUri = await api.getDirectStreamUrl(targetTrackId);
        await audioHandler.playUri(
          streamUri,
          mediaItem,
          initialPosition: initialPosition,
        );
      }

      if (_isMyWaveMode && _currentWaveBatchId != null) {
        unawaited(api.sendWaveFeedback(
          batchId: _currentWaveBatchId!,
          type: 'trackStarted',
          trackId: track.fullId,
        ));
      }
    } catch (e) {
      _errorMessage = 'Не удалось воспроизвести "${track.title}": $e';
    } finally {
      _isLoadingTrack = false;
      notifyListeners();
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
        }
      }
    } catch (_) {
      // Ignore silent background prefetch errors.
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
