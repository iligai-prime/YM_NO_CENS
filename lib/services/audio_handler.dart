import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

/// Integrates `just_audio` with iOS Lock Screen, Control Center, Dynamic Island,
/// and headphone controls via `audio_service` and `audio_session`.
/// Uses a native `ConcatenatingAudioSource` (`AVQueuePlayer` on iOS) so next
/// tracks transition seamlessly even when the screen is locked.
class WaveAudioHandler extends BaseAudioHandler with SeekHandler {
  WaveAudioHandler() {
    _init();
  }

  final AudioPlayer _player = AudioPlayer();
  ConcatenatingAudioSource? _playlist;
  final List<MediaItem> _playlistItems = [];
  bool _suppressIndexEvents = false;
  bool _completedDispatched = false;
  bool _playInterrupted = false;

  Future<void> Function()? onSkipToNext;
  Future<void> Function()? onSkipToPrevious;
  VoidCallback? onTrackCompleted;
  void Function(int nativeIndex)? onNativeIndexChanged;

  Stream<Duration> get positionStream => _player.positionStream;
  Stream<Duration?> get durationStream => _player.durationStream;
  Stream<bool> get playingStream => _player.playingStream;

  Duration get currentPosition => _player.position;
  Duration? get currentDuration => _player.duration;
  bool get isPlaying => _player.playing;

  bool get hasNextInNativeQueue =>
      _playlist != null &&
      (_player.currentIndex ?? 0) + 1 < _playlist!.length;

  Future<void> _init() async {
    if (!kIsWeb) {
      try {
        final session = await AudioSession.instance;
        await session.configure(const AudioSessionConfiguration.music());

        session.becomingNoisyEventStream.listen((_) {
          pause();
        });

        session.interruptionEventStream.listen((event) {
          if (event.begin) {
            switch (event.type) {
              case AudioInterruptionType.duck:
                _player.setVolume(0.4);
                break;
              case AudioInterruptionType.pause:
              case AudioInterruptionType.unknown:
                _playInterrupted = _player.playing;
                pause();
                break;
            }
          } else {
            switch (event.type) {
              case AudioInterruptionType.duck:
                _player.setVolume(1.0);
                break;
              case AudioInterruptionType.pause:
                if (_playInterrupted) {
                  play();
                }
                _playInterrupted = false;
                break;
              case AudioInterruptionType.unknown:
                _playInterrupted = false;
                break;
            }
          }
        });
      } catch (_) {}
    }

    _player.playbackEventStream.listen(_broadcastPlaybackState);

    _player.currentIndexStream.listen((idx) {
      if (_suppressIndexEvents || idx == null) return;
      if (idx >= 0 && idx < _playlistItems.length) {
        mediaItem.add(_playlistItems[idx]);
        onNativeIndexChanged?.call(idx);
      }
    });

    _player.durationStream.listen((dur) {
      if (dur == null || dur <= Duration.zero) return;
      final current = mediaItem.value;
      if (current != null && current.duration != dur) {
        final updated = current.copyWith(duration: dur);
        mediaItem.add(updated);
        final idx = _player.currentIndex;
        if (idx != null && idx >= 0 && idx < _playlistItems.length) {
          _playlistItems[idx] = updated;
        }
      }
    });

    _player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed) {
        if (!_completedDispatched) {
          _completedDispatched = true;
          onTrackCompleted?.call();
        }
      } else {
        _completedDispatched = false;
      }
    });
  }

  Future<void> setQueueAndPlay(
    AudioSource source,
    MediaItem item, {
    Duration? initialPosition,
  }) async {
    _completedDispatched = false;
    _suppressIndexEvents = true;
    try {
      _playlistItems
        ..clear()
        ..add(item);
      _playlist = ConcatenatingAudioSource(children: [source]);
      mediaItem.add(item);
      await _player.setAudioSource(
        _playlist!,
        initialPosition: initialPosition,
      );
    } finally {
      _suppressIndexEvents = false;
    }
    unawaited(_player.play());
  }

  Future<bool> appendToQueue(AudioSource source, MediaItem item) async {
    final playlist = _playlist;
    if (playlist == null) return false;
    _playlistItems.add(item);
    await playlist.add(source);
    return true;
  }

  Future<void> truncateAfterCurrent() async {
    final playlist = _playlist;
    final currentIdx = _player.currentIndex;
    if (playlist == null || currentIdx == null) return;
    final nextIdx = currentIdx + 1;
    if (nextIdx < playlist.length) {
      _playlistItems.removeRange(nextIdx, _playlistItems.length);
      await playlist.removeRange(nextIdx, playlist.length);
    }
  }

  Future<void> seekToNextInNativeQueue() async {
    if (!hasNextInNativeQueue) return;
    _completedDispatched = false;
    await _player.seekToNext();
    if (!_player.playing) {
      unawaited(_player.play());
    }
  }

  Future<void> setRepeatOne(bool enabled) async {
    await _player.setLoopMode(enabled ? LoopMode.one : LoopMode.off);
  }

  void _broadcastPlaybackState(PlaybackEvent event) {
    final playing = _player.playing;
    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.skipToPrevious,
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: switch (_player.processingState) {
          ProcessingState.idle => AudioProcessingState.idle,
          ProcessingState.loading => AudioProcessingState.loading,
          ProcessingState.buffering => AudioProcessingState.buffering,
          ProcessingState.ready => AudioProcessingState.ready,
          ProcessingState.completed => AudioProcessingState.completed,
        },
        playing: playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueIndex: _player.currentIndex ?? 0,
      ),
    );
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) {
    _completedDispatched = false;
    return _player.seek(position);
  }

  @override
  Future<void> skipToNext() async {
    await onSkipToNext?.call();
  }

  @override
  Future<void> skipToPrevious() async {
    await onSkipToPrevious?.call();
  }

  @override
  Future<void> stop() async {
    await _player.stop();
    await super.stop();
  }
}
