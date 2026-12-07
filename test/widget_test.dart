import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:wave_player/models/album.dart';
import 'package:wave_player/models/track.dart';
import 'package:wave_player/models/track_override.dart';
import 'package:wave_player/services/override_service.dart';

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

  test('OverrideService parses FckCensorData list_v2.json and applies metadata',
      () async {
    final service = OverrideService();
    const sampleJson = '''
    {
      "sources": [
        {
          "tracks": {
            "142977153": {
              "title": "natura",
              "artists": [{"id": 23300354, "name": "тёмный принц"}],
              "coverUri": "t2.genius.com/unsafe/%%/image.png",
              "__fckCensor": {"insertionIndex": 2}
            }
          },
          "albums": {
            "24720439": {
              "coverUri": "avatars.yandex.net/get-music-content/1/2/%%",
              "volumes": [[{"id": 110945082}, {"id": 142464338}]]
            }
          },
          "tracksStorages": [
            {
              "urlTemplate": "raw.githubusercontent.com/Hazzz895/FckCensorData/refs/heads/main/tracks/%%",
              "trackIds": [
                {"id": 142977153, "durationMs": 145063},
                63607797
              ],
              "tracks": {
                "149360077": 149665384
              }
            }
          ]
        }
      ]
    }
    ''';

    service.parseCatalogPayload(jsonDecode(sampleJson));

    expect(service.catalogEntryCount, 3);
    expect(service.catalogMetaTrackCount, 1);
    expect(service.catalogAlbumCount, 1);
    expect(service.hasAnyAvailableOverride('142977153'), isTrue);
    expect(service.hasAnyAvailableOverride('149360077'), isTrue);

    final rawTrack = Track(
      id: '142977153',
      title: 'Censored Title',
      artists: const ['Unknown'],
      durationMs: 100000,
    );
    final updatedTrack = service.applyTrackMetadata(rawTrack);
    expect(updatedTrack.title, 'natura');
    expect(updatedTrack.artistNames, 'тёмный принц');
    expect(updatedTrack.durationMs, 145063);
    expect(
      updatedTrack.coverUrl(size: 400),
      'https://t2.genius.com/unsafe/400x400/image.png',
    );

    final resolved = await service.resolveOverride('149360077');
    expect(resolved.isOverridden, isTrue);
    expect(
      resolved.uri.toString(),
      'https://raw.githubusercontent.com/Hazzz895/FckCensorData/refs/heads/main/tracks/149665384',
    );

    final volumes = service.getAlbumRestoredVolumes('24720439');
    expect(volumes, isNotNull);
    expect(volumes!.first, ['110945082', '142464338']);

    // Multi-ID matching via realId / substitutedId:
    const substitutedTrack = Track(
      id: '999999999',
      realId: '63607797',
      title: 'Album Copy',
      artists: ['Artist'],
      durationMs: 120000,
    );
    expect(service.hasAnyAvailableOverrideForTrack(substitutedTrack), isTrue);
    final resolvedSub = await service.resolveOverrideForTrack(substitutedTrack);
    expect(resolvedSub.isOverridden, isTrue);
    expect(resolvedSub.uri.toString(), endsWith('/tracks/63607797'));

    // Automatic artist insertions & catalog metadata search:
    final insertions = service.getArtistInsertions('23300354');
    expect(insertions, isNotNull);
    expect(insertions!.tracks.first.releaseId, '142977153');
    expect(insertions.tracks.first.index, 2);
    expect(service.searchCatalogMetadataTrackIds('natura'), ['142977153']);

    // LRC lyrics parsing (FkCensorData format):
    const sampleLrc = '''
[ar: Чиж & Co]
[ti: Эрогенная зона]
[00:12.34] Первая строка
[00:15.00] Вторая строка
''';
    expect(
      OverrideService.lrcToPlainText(sampleLrc),
      'Первая строка\nВторая строка',
    );
  });
}
