import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import '../models/account_info.dart';
import '../models/album.dart';
import '../models/artist.dart';
import '../models/playlist.dart';
import '../models/track.dart';
import 'web_proxy_helper.dart';

class YandexApiException implements Exception {
  YandexApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() =>
      statusCode != null ? 'YandexApiException($statusCode): $message' : message;
}

/// Client for Yandex Music mobile REST API (`api.music.yandex.net`).
class YandexMusicApi {
  YandexMusicApi({http.Client? client}) : _client = client ?? http.Client();

  static const String _host = 'api.music.yandex.net';
  static const String _signSalt = 'XGRlBW9FXlekgbPrRHuSiA';

  final http.Client _client;
  String _token = '';
  final Map<String, ({Uri uri, DateTime fetchedAt})> _streamCache = {};

  void setToken(String token) {
    _token = token.trim();
  }

  Map<String, String> get _headers => kIsWeb
      ? {
          'X-YM-Token': _token,
        }
      : {
          'Authorization': 'OAuth $_token',
          'X-Yandex-Music-Client': 'YandexMusicAndroid/24023621',
          'Accept-Language': 'ru',
          'User-Agent': 'Yandex-Music-API',
        };

  Uri _uri(String path, [Map<String, String>? queryParameters]) {
    return maybeProxyUri(Uri.https(_host, path, queryParameters));
  }

  dynamic _decodeEnvelope(http.Response response) {
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw YandexApiException(
        'Недействительный или истёкший токен.',
        statusCode: response.statusCode,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw YandexApiException(
        'Ошибка сервера Яндекс Музыки (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is Map<String, dynamic>) {
      if (decoded.containsKey('error')) {
        final err = decoded['error'];
        final msg = err is Map<String, dynamic>
            ? (err['message'] as String? ?? '$err')
            : '$err';
        throw YandexApiException(msg, statusCode: response.statusCode);
      }
      if (decoded.containsKey('result')) {
        return decoded['result'];
      }
    }
    return decoded;
  }

  Future<dynamic> _get(String path, [Map<String, String>? query]) async {
    final response = await _client
        .get(_uri(path, query), headers: _headers)
        .timeout(const Duration(seconds: 15));
    return _decodeEnvelope(response);
  }

  Future<dynamic> _postForm(
    String path, {
    Map<String, String>? query,
    Map<String, String>? body,
  }) async {
    final response = await _client
        .post(
          _uri(path, query),
          headers: {
            ..._headers,
            'Content-Type': 'application/x-www-form-urlencoded',
          },
          body: body,
        )
        .timeout(const Duration(seconds: 15));
    return _decodeEnvelope(response);
  }

  Future<AccountInfo> getAccountStatus() async {
    final result = await _get('/account/status');
    if (result is! Map<String, dynamic>) {
      throw YandexApiException('Некорректный ответ /account/status.');
    }
    return AccountInfo.fromStatusJson(result);
  }

  Future<({String batchId, List<Track> tracks})> getMyWaveTracks({
    String? queueTrackId,
  }) async {
    final query = <String, String>{'settings2': 'true'};
    if (queueTrackId != null && queueTrackId.isNotEmpty) {
      query['queue'] = queueTrackId;
    }
    final result = await _get('/rotor/station/user:onyourwave/tracks', query);
    if (result is! Map<String, dynamic>) {
      throw YandexApiException('Не удалось загрузить Мою волну.');
    }

    final batchId = (result['batchId'] as String?) ?? '';
    final sequence = result['sequence'] as List<dynamic>? ?? const [];
    final tracks = <Track>[];
    for (final item in sequence) {
      if (item is Map<String, dynamic>) {
        final trackJson = item['track'];
        if (trackJson is Map<String, dynamic>) {
          tracks.add(Track.fromJson(trackJson));
        }
      }
    }
    return (batchId: batchId, tracks: tracks);
  }

  Future<void> sendWaveFeedback({
    required String batchId,
    required String type,
    String? trackId,
    double? totalPlayedSeconds,
  }) async {
    if (batchId.isEmpty) return;
    try {
      final payload = <String, dynamic>{
        'type': type,
        'timestamp': DateTime.now().toUtc().toIso8601String(),
      };
      if (trackId != null && trackId.isNotEmpty) {
        payload['trackId'] = trackId;
      }
      if (totalPlayedSeconds != null) {
        payload['totalPlayedSeconds'] = totalPlayedSeconds;
      }

      await _client
          .post(
            _uri('/rotor/station/user:onyourwave/feedback', {
              'batch-id': batchId,
            }),
            headers: {
              ..._headers,
              'Content-Type': 'application/json',
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      // Telemetry failures should never interrupt playback.
    }
  }

  Future<Set<String>> getLikedTrackIds(int uid) async {
    final result = await _get('/users/$uid/likes/tracks');
    if (result is! Map<String, dynamic>) return {};
    final library = result['library'] as Map<String, dynamic>? ?? const {};
    final rawTracks = library['tracks'] as List<dynamic>? ?? const [];
    final ids = <String>{};
    for (final item in rawTracks) {
      if (item is Map<String, dynamic> && item['id'] != null) {
        ids.add('${item['id']}');
      }
    }
    return ids;
  }

  /// Loads ALL liked tracks of the user without any artificial cap.
  Future<List<Track>> getLikedTracks(int uid) async {
    final result = await _get('/users/$uid/likes/tracks');
    if (result is! Map<String, dynamic>) return [];
    final library = result['library'] as Map<String, dynamic>? ?? const {};
    final rawTracks = library['tracks'] as List<dynamic>? ?? const [];

    final orderedIds = <String>[];
    for (final item in rawTracks) {
      if (item is Map<String, dynamic> && item['id'] != null) {
        final id = '${item['id']}';
        final albumId = item['albumId'];
        orderedIds.add(albumId != null ? '$id:$albumId' : id);
      }
    }
    return getTracksByIds(orderedIds);
  }

  /// Batch-fetches track metadata for a list of track IDs (`id` or `id:albumId`)
  /// in concurrent chunks of 100, preserving the requested order.
  Future<List<Track>> getTracksByIds(List<String> trackIds) async {
    final validIds = trackIds
        .map((id) => id.trim())
        .where((id) => RegExp(r'^\d+(:\d+)?$').hasMatch(id))
        .toList(growable: false);
    if (validIds.isEmpty) return [];

    final chunks = <List<String>>[];
    const chunkSize = 100;
    for (var i = 0; i < validIds.length; i += chunkSize) {
      chunks.add(
        validIds.sublist(
          i,
          i + chunkSize > validIds.length ? validIds.length : i + chunkSize,
        ),
      );
    }

    final tracksById = <String, Track>{};
    const concurrency = 4;
    for (var i = 0; i < chunks.length; i += concurrency) {
      final slice = chunks.sublist(
        i,
        i + concurrency > chunks.length ? chunks.length : i + concurrency,
      );
      final responses = await Future.wait(
        slice.map((chunk) async {
          try {
            return await _postForm(
              '/tracks',
              body: {'track-ids': chunk.join(',')},
            );
          } catch (_) {
            return null;
          }
        }),
      );
      for (final metaResult in responses) {
        if (metaResult is List<dynamic>) {
          for (final raw in metaResult) {
            if (raw is Map<String, dynamic>) {
              final track = Track.fromJson(raw);
              tracksById[track.id] = track;
            }
          }
        }
      }
    }

    final ordered = <Track>[];
    for (final fullId in trackIds) {
      final baseId = fullId.split(':').first;
      final track = tracksById[baseId];
      if (track != null) {
        ordered.add(track);
      }
    }
    return ordered;
  }

  Future<void> likeTrack(int uid, Track track) async {
    await _postForm(
      '/users/$uid/likes/tracks/add-multiple',
      body: {'track-ids': track.fullId},
    );
  }

  Future<void> unlikeTrack(int uid, Track track) async {
    await _postForm(
      '/users/$uid/likes/tracks/remove',
      body: {'track-ids': track.fullId},
    );
  }

  Future<List<UserPlaylist>> getUserPlaylists(int uid) async {
    final result = await _get('/users/$uid/playlists/list');
    if (result is! List<dynamic>) return [];
    return result
        .whereType<Map<String, dynamic>>()
        .map(UserPlaylist.fromJson)
        .toList(growable: false);
  }

  Future<List<Track>> getPlaylistTracks(int uid, int kind) async {
    final result = await _get('/users/$uid/playlists/$kind');
    if (result is! Map<String, dynamic>) return [];
    final rawTracks = result['tracks'] as List<dynamic>? ?? const [];
    final tracks = <Track>[];
    for (final item in rawTracks) {
      if (item is Map<String, dynamic>) {
        final trackJson = item['track'];
        if (trackJson is Map<String, dynamic>) {
          tracks.add(Track.fromJson(trackJson));
        } else if (item.containsKey('title')) {
          tracks.add(Track.fromJson(item));
        }
      }
    }
    return tracks;
  }

  Future<void> addTracksToPlaylist(
    int uid,
    int kind,
    List<Track> tracks,
  ) async {
    if (tracks.isEmpty) return;
    final playlistData = await _get('/users/$uid/playlists/$kind');
    final revision = playlistData is Map<String, dynamic>
        ? (playlistData['revision'] as int?) ?? 1
        : 1;

    final diff = jsonEncode([
      {
        'op': 'insert',
        'at': 0,
        'tracks': tracks
            .map(
              (t) => {
                'id': t.id,
                if (t.albumId != null && t.albumId!.isNotEmpty)
                  'albumId': t.albumId,
              },
            )
            .toList(growable: false),
      },
    ]);

    await _postForm(
      '/users/$uid/playlists/$kind/change-relative',
      body: {
        'diff': diff,
        'revision': '$revision',
      },
    );
  }

  Future<UserPlaylist> createPlaylist(
    int uid,
    String title, {
    String visibility = 'private',
  }) async {
    final result = await _postForm(
      '/users/$uid/playlists/create',
      body: {
        'title': title.trim(),
        'visibility': visibility,
      },
    );
    if (result is! Map<String, dynamic>) {
      throw YandexApiException('Не удалось создать плейлист.');
    }
    return UserPlaylist.fromJson(result);
  }

  Future<List<Track>> searchTracks(String query, {int page = 0}) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];
    final result = await _get('/search', {
      'text': trimmed,
      'type': 'track',
      'page': '$page',
      'nocorrect': 'false',
    });
    if (result is! Map<String, dynamic>) return [];
    final tracksBlock = result['tracks'] as Map<String, dynamic>? ?? const {};
    final results = tracksBlock['results'] as List<dynamic>? ?? const [];
    return results
        .whereType<Map<String, dynamic>>()
        .map(Track.fromJson)
        .toList(growable: false);
  }

  Future<({List<Track> tracks, List<Album> albums, List<Artist> artists})>
      searchAll(
    String query, {
    int page = 0,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return (
        tracks: const <Track>[],
        albums: const <Album>[],
        artists: const <Artist>[],
      );
    }
    final result = await _get('/search', {
      'text': trimmed,
      'type': 'all',
      'page': '$page',
      'nocorrect': 'false',
    });
    if (result is! Map<String, dynamic>) {
      return (
        tracks: const <Track>[],
        albums: const <Album>[],
        artists: const <Artist>[],
      );
    }

    final tracksBlock = result['tracks'] as Map<String, dynamic>? ?? const {};
    final trackResults = tracksBlock['results'] as List<dynamic>? ?? const [];
    final tracks = trackResults
        .whereType<Map<String, dynamic>>()
        .map(Track.fromJson)
        .toList(growable: false);

    final albumsBlock = result['albums'] as Map<String, dynamic>? ?? const {};
    final albumResults = albumsBlock['results'] as List<dynamic>? ?? const [];
    final albums = albumResults
        .whereType<Map<String, dynamic>>()
        .map(Album.fromJson)
        .toList(growable: false);

    final artistsBlock = result['artists'] as Map<String, dynamic>? ?? const {};
    final artistResults = artistsBlock['results'] as List<dynamic>? ?? const [];
    final artists = artistResults
        .whereType<Map<String, dynamic>>()
        .map(Artist.fromJson)
        .toList(growable: false);

    return (tracks: tracks, albums: albums, artists: artists);
  }

  Future<Set<String>> getLikedAlbumIds(int uid) async {
    final result = await _get('/users/$uid/likes/albums');
    if (result is! List<dynamic>) return {};
    final ids = <String>{};
    for (final item in result) {
      if (item is Map<String, dynamic>) {
        final rawId =
            item['id'] ?? (item['album'] as Map<String, dynamic>?)?['id'];
        if (rawId != null) {
          ids.add('$rawId');
        }
      }
    }
    return ids;
  }

  Future<List<Album>> getLikedAlbums(int uid) async {
    final result = await _get('/users/$uid/likes/albums', {'rich': 'true'});
    if (result is! List<dynamic>) return [];

    final albums = <Album>[];
    final idsToFetch = <String>[];

    for (final item in result) {
      if (item is Map<String, dynamic>) {
        final nested = item['album'];
        if (nested is Map<String, dynamic> && nested['title'] != null) {
          albums.add(Album.fromJson(nested));
        } else if (item['title'] != null) {
          albums.add(Album.fromJson(item));
        } else if (item['id'] != null) {
          idsToFetch.add('${item['id']}');
        }
      }
    }

    if (idsToFetch.isEmpty) return albums;
    final fetched = await getAlbumsByIds(idsToFetch);
    return [...albums, ...fetched];
  }

  Future<List<Album>> getAlbumsByIds(List<String> albumIds) async {
    if (albumIds.isEmpty) return [];
    final albumsById = <String, Album>{};
    const chunkSize = 50;
    for (var i = 0; i < albumIds.length; i += chunkSize) {
      final chunk = albumIds.sublist(
        i,
        i + chunkSize > albumIds.length ? albumIds.length : i + chunkSize,
      );
      final metaResult = await _postForm(
        '/albums',
        body: {'album-ids': chunk.join(',')},
      );
      if (metaResult is List<dynamic>) {
        for (final raw in metaResult) {
          if (raw is Map<String, dynamic>) {
            final alb = Album.fromJson(raw);
            albumsById[alb.id] = alb;
          }
        }
      }
    }
    return albumIds
        .map((id) => albumsById[id])
        .whereType<Album>()
        .toList(growable: false);
  }

  Future<ArtistDetails> getArtistDetails(String artistId) async {
    final responses = await Future.wait<dynamic>([
      _get('/artists/$artistId/brief-info'),
      _get('/artists/$artistId/tracks', {
        'page': '0',
        'page-size': '300',
      }).catchError((_) => null),
    ]);

    final brief = responses[0];
    if (brief is! Map<String, dynamic>) {
      throw YandexApiException('Не удалось загрузить страницу исполнителя.');
    }

    final artistJson = brief['artist'] as Map<String, dynamic>? ?? brief;
    final artist = Artist.fromJson(artistJson);

    final tracksResponse = responses[1];
    List<Track> tracks = const [];
    if (tracksResponse is Map<String, dynamic> &&
        tracksResponse['tracks'] is List<dynamic>) {
      tracks = (tracksResponse['tracks'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(Track.fromJson)
          .toList();
    }
    if (tracks.isEmpty && brief['popularTracks'] is List<dynamic>) {
      tracks = (brief['popularTracks'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(Track.fromJson)
          .toList();
    }

    final seenAlbumIds = <String>{};
    final albums = <Album>[];
    for (final key in const ['albums', 'alsoAlbums']) {
      final rawList = brief[key];
      if (rawList is List<dynamic>) {
        for (final raw in rawList) {
          if (raw is Map<String, dynamic>) {
            final album = Album.fromJson(raw);
            if (seenAlbumIds.add(album.id)) {
              albums.add(album);
            }
          }
        }
      }
    }

    return ArtistDetails(
      artist: artist,
      tracks: tracks,
      albums: albums,
    );
  }

  Future<void> likeAlbum(int uid, String albumId) async {
    await _postForm(
      '/users/$uid/likes/albums/add-multiple',
      body: {'album-ids': albumId},
    );
  }

  Future<void> unlikeAlbum(int uid, String albumId) async {
    await _postForm(
      '/users/$uid/likes/albums/remove',
      body: {'album-ids': albumId},
    );
  }

  Future<AlbumDetails> getAlbumWithTracks(String albumId) async {
    final result = await _get('/albums/$albumId/with-tracks');
    if (result is! Map<String, dynamic>) {
      throw YandexApiException('Не удалось загрузить альбом.');
    }

    final album = Album.fromJson(result);
    final rawVolumes = result['volumes'] as List<dynamic>? ?? const [];
    final volumes = <List<Track>>[];

    for (final disc in rawVolumes) {
      if (disc is List<dynamic>) {
        final discTracks = <Track>[];
        for (final rawTrack in disc) {
          if (rawTrack is Map<String, dynamic>) {
            discTracks.add(
              Track.fromJson(
                rawTrack,
                fallbackAlbumId: album.id,
                fallbackAlbumTitle: album.title,
                fallbackCoverUri: album.coverUri,
              ),
            );
          }
        }
        if (discTracks.isNotEmpty) {
          volumes.add(discTracks);
        }
      }
    }

    return AlbumDetails(album: album, volumes: volumes);
  }

  Future<Uri> getDirectStreamUrl(String trackId) async {
    final cached = _streamCache[trackId];
    if (cached != null &&
        DateTime.now().difference(cached.fetchedAt) <
            const Duration(minutes: 4)) {
      return cached.uri;
    }

    final infoResult = await _get('/tracks/$trackId/download-info');
    if (infoResult is! List<dynamic> || infoResult.isEmpty) {
      throw YandexApiException('Трек недоступен для воспроизведения.');
    }

    final candidates = infoResult
        .whereType<Map<String, dynamic>>()
        .where((entry) => entry['downloadInfoUrl'] != null)
        .toList();

    if (candidates.isEmpty) {
      throw YandexApiException('Не найдены ссылки на аудиопоток.');
    }

    final fullVersions =
        candidates.where((e) => e['preview'] != true).toList();
    final pool = fullVersions.isNotEmpty ? fullVersions : candidates;

    final iosCompatible = pool.where((e) {
      final codec = '${e['codec'] ?? ''}'.toLowerCase();
      return codec == 'mp3' || codec == 'aac';
    }).toList();
    final selectable = iosCompatible.isNotEmpty ? iosCompatible : pool;

    selectable.sort((a, b) {
      final bitrateA = (a['bitrateInKbps'] as num?)?.toInt() ?? 0;
      final bitrateB = (b['bitrateInKbps'] as num?)?.toInt() ?? 0;
      return bitrateB.compareTo(bitrateA);
    });

    final chosen = selectable.first;
    final downloadInfoUrl = chosen['downloadInfoUrl'] as String;
    final codec = '${chosen['codec'] ?? 'mp3'}'.toLowerCase();

    final xmlResponse = await _client
        .get(maybeProxyUri(Uri.parse(downloadInfoUrl)), headers: _headers)
        .timeout(const Duration(seconds: 15));

    if (xmlResponse.statusCode < 200 || xmlResponse.statusCode >= 300) {
      throw YandexApiException(
        'Ошибка получения параметров потока (${xmlResponse.statusCode}).',
        statusCode: xmlResponse.statusCode,
      );
    }

    final xmlText = utf8.decode(xmlResponse.bodyBytes);
    final doc = XmlDocument.parse(xmlText);
    final host = _xmlTag(doc, 'host');
    final path = _xmlTag(doc, 'path');
    final ts = _xmlTag(doc, 'ts');
    final s = _xmlTag(doc, 's');

    if (host.isEmpty || path.isEmpty || ts.isEmpty || s.isEmpty) {
      throw YandexApiException('Неполный XML потока.');
    }

    final cleanPath = path.startsWith('/') ? path.substring(1) : path;
    final sign = md5.convert(utf8.encode('$_signSalt$cleanPath$s')).toString();
    final uri = Uri.parse('https://$host/get-$codec/$sign/$ts$path');
    _streamCache[trackId] = (uri: uri, fetchedAt: DateTime.now());
    return uri;
  }

  Future<String?> getTrackLyrics(String trackId) async {
    try {
      final result = await _get('/tracks/$trackId/supplement');
      if (result is! Map<String, dynamic>) return null;
      final lyrics = result['lyrics'] as Map<String, dynamic>?;
      final text = (lyrics?['fullLyrics'] as String?)?.trim();
      return (text != null && text.isNotEmpty) ? text : null;
    } catch (_) {
      return null;
    }
  }

  String _xmlTag(XmlDocument doc, String tagName) {
    final elements = doc.findAllElements(tagName);
    if (elements.isEmpty) return '';
    return elements.first.innerText.trim();
  }
}
