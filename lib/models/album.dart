import 'track.dart';

/// Represents an album from Yandex Music API.
class Album {
  const Album({
    required this.id,
    required this.title,
    required this.artists,
    this.year,
    this.genre,
    this.coverUri,
    this.trackCount = 0,
    this.version,
  });

  final String id;
  final String title;
  final List<String> artists;
  final int? year;
  final String? genre;
  final String? coverUri;
  final int trackCount;
  final String? version;

  String get artistNames =>
      artists.isNotEmpty ? artists.join(', ') : 'Неизвестный исполнитель';

  String get displayTitle {
    final v = version?.trim();
    if (v == null || v.isEmpty) return title;
    return '$title ($v)';
  }

  String? coverUrl({int size = 400}) {
    final uri = coverUri?.trim();
    if (uri == null || uri.isEmpty) return null;
    final replaced = uri.replaceAll('%%', '${size}x$size');
    if (replaced.startsWith('http://') || replaced.startsWith('https://')) {
      return replaced;
    }
    return 'https://$replaced';
  }

  factory Album.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'] ?? '';
    final id = '$rawId';

    final rawArtists = json['artists'] as List<dynamic>? ?? const [];
    final artists = rawArtists
        .whereType<Map<String, dynamic>>()
        .map((a) => (a['name'] as String?)?.trim() ?? '')
        .where((name) => name.isNotEmpty)
        .toList(growable: false);

    final yearRaw = json['year'];
    final year = yearRaw is int ? yearRaw : int.tryParse('$yearRaw');

    final countRaw = json['trackCount'];
    final trackCount =
        countRaw is int ? countRaw : int.tryParse('$countRaw') ?? 0;

    final coverUri =
        (json['coverUri'] as String?) ?? (json['ogImage'] as String?);

    return Album(
      id: id,
      title: ((json['title'] as String?) ?? 'Без названия').trim(),
      artists: artists,
      year: year,
      genre: (json['genre'] as String?)?.trim(),
      coverUri: coverUri,
      trackCount: trackCount,
      version: (json['version'] as String?)?.trim(),
    );
  }
}

/// Full album details with disc/volume track lists returned by `/albums/{id}/with-tracks`.
class AlbumDetails {
  const AlbumDetails({
    required this.album,
    required this.volumes,
  });

  final Album album;
  final List<List<Track>> volumes;

  List<Track> get allTracks =>
      volumes.expand((disc) => disc).toList(growable: false);
}
