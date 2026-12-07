import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

/// Integrates `just_audio` with iOS Lock Screen, Control Center, Dynamic Island,
/// and headphone controls via `audio_service` and `audio_session`.
class WaveAudioHandler extends BaseAudioHandler with SeekHandler {
  WaveAudioHandler() {
    _init();
  }

  final AudioPlayer _player = AudioPlayer();
  bool _completedDispatched = false;
  bool _playInterrupted = false;

  Future<void> Function()? onSkipToNext;
  Future<void> Function()? onSkipToPrevious;
  VoidCallback? onTrackCompleted;

  Stream<Duration> get positionStream => _player.positionStream;
  Stream<Duration?> get durationStream => _player.durationStream;
  Stream<bool> get playingStream => _player.playingStream;

  Duration get currentPosition => _player.position;
  Duration? get currentDuration => _player.duration;
  bool get isPlaying => _player.playing;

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
      } catch (_) {
        // Ignore session configuration issues on desktop platforms.
      }
    }

    _player.playbackEventStream.listen(_broadcastPlaybackState);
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

  Future<void> playUri(
    Uri uri,
    MediaItem item, {
    Duration? initialPosition,
  }) async {
    _completedDispatched = false;
    mediaItem.add(item);
    await _player.setAudioSource(
      AudioSource.uri(uri),
      initialPosition: initialPosition,
    );
    // Do not await _player.play(): on iOS/Android just_audio's play() Future
    // only completes when the track finishes or pauses.
    unawaited(_player.play());
  }

  Future<void> playFile(
    String filePath,
    MediaItem item, {
    Duration? initialPosition,
  }) async {
    _completedDispatched = false;
    mediaItem.add(item);
    await _player.setFilePath(
      filePath,
      initialPosition: initialPosition,
    );
    unawaited(_player.play());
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
        queueIndex: 0,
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
