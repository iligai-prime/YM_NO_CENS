import 'package:flutter_test/flutter_test.dart';
import 'package:wave_player/models/track.dart';
import 'package:wave_player/models/track_override.dart';

void main() {
  test('Track.fromJson formats cover URL, displayTitle, and fullId', () {
    final track = Track.fromJson({
      'id': 123456,
      'title': 'Original Song',
      'version': '2018 Mix',
      'durationMs': 185000,
      'contentWarning': 'explicit',
      'coverUri': 'avatars.yandex.net/get-music-content/1/2/%%',
      'artists': [
        {'name': 'Artist One'},
        {'name': 'Artist Two'},
      ],
      'albums': [
        {'id': 9876, 'title': 'Debut Album'},
      ],
    });

    expect(track.id, '123456');
    expect(track.fullId, '123456:9876');
    expect(track.displayTitle, 'Original Song (2018 Mix)');
    expect(track.artistNames, 'Artist One, Artist Two');
    expect(track.explicit, isTrue);
    expect(
      track.coverUrl(size: 400),
      'https://avatars.yandex.net/get-music-content/1/2/400x400',
    );
  });

  test('TrackOverride JSON round-trip preserves all fields', () {
    const original = TrackOverride(
      trackId: '555666',
      type: OverrideSourceType.remoteUrl,
      value: 'https://example.com/old.mp3',
      label: 'Old Version',
      enabled: true,
      trackTitle: 'Track Name',
      trackArtist: 'Artist',
    );

    final restored = TrackOverride.fromJson(original.toJson());
    expect(restored.trackId, original.trackId);
    expect(restored.type, OverrideSourceType.remoteUrl);
    expect(restored.value, original.value);
    expect(restored.label, original.label);
    expect(restored.enabled, isTrue);
    expect(restored.trackTitle, 'Track Name');
    expect(restored.trackArtist, 'Artist');
  });
}
