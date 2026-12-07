import 'artist.dart';
import 'track.dart';

/// Represents an album from Yandex Music API.
class Album {
  const Album({
    required this.id,
    required this.title,
    required this.artists,
    this.artistRefs = const [],
    this.year,
    this.genre,
    this.coverUri,
    this.trackCount = 0,
    this.version,
  });

  final String id;
  final String title;
  final List<String> artists;
  final List<ArtistRef> artistRefs;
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

  Album copyWith({
    String? id,
    String? title,
    List<String>? artists,
    List<ArtistRef>? artistRefs,
    int? year,
    String? genre,
    String? coverUri,
    int? trackCount,
    String? version,
  }) {
    return Album(
      id: id ?? this.id,
      title: title ?? this.title,
      artists: artists ?? this.artists,
      artistRefs: artistRefs ?? this.artistRefs,
      year: year ?? this.year,
      genre: genre ?? this.genre,
      coverUri: coverUri ?? this.coverUri,
      trackCount: trackCount ?? this.trackCount,
      version: version ?? this.version,
    );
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
    final artists = <String>[];
    final artistRefs = <ArtistRef>[];
    for (final item in rawArtists) {
      if (item is Map<String, dynamic>) {
        final name = (item['name'] as String?)?.trim() ?? '';
        if (name.isEmpty) continue;
        artists.add(name);
        if (item['id'] != null) {
          artistRefs.add(ArtistRef(id: '${item['id']}', name: name));
        }
      }
    }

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
      artistRefs: artistRefs,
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
