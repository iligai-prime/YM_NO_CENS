import 'package:flutter_test/flutter_test.dart';
import 'package:wave_player/models/album.dart';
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

  test('Album.fromJson and Track.fromJson fallback metadata work cleanly', () {
    final album = Album.fromJson({
      'id': 4242,
      'title': 'Midnight Tape',
      'version': 'Deluxe',
      'year': 2021,
      'genre': 'hiphop',
      'trackCount': 10,
      'coverUri': 'avatars.yandex.net/get-music-content/9/8/%%',
      'artists': [
        {'name': 'MC Test'},
      ],
    });

    expect(album.id, '4242');
    expect(album.displayTitle, 'Midnight Tape (Deluxe)');
    expect(album.artistNames, 'MC Test');
    expect(album.year, 2021);
    expect(
      album.coverUrl(size: 600),
      'https://avatars.yandex.net/get-music-content/9/8/600x600',
    );

    final track = Track.fromJson(
      {
        'id': 999,
        'title': 'Track Without Album Field',
        'durationMs': 120000,
      },
      fallbackAlbumId: album.id,
      fallbackAlbumTitle: album.title,
      fallbackCoverUri: album.coverUri,
    );

    expect(track.albumId, '4242');
    expect(track.albumTitle, 'Midnight Tape');
    expect(track.fullId, '999:4242');
    expect(
      track.coverUrl(size: 200),
      'https://avatars.yandex.net/get-music-content/9/8/200x200',
    );
  });
}
