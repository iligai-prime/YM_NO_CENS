import 'album.dart';
import 'track.dart';

/// Lightweight artist reference attached to a track or album.
class ArtistRef {
  const ArtistRef({
    required this.id,
    required this.name,
  });

  final String id;
  final String name;
}

/// Represents a music artist from Yandex Music API.
class Artist {
  const Artist({
    required this.id,
    required this.name,
    this.coverUri,
  });

  final String id;
  final String name;
  final String? coverUri;

  Artist copyWith({
    String? id,
    String? name,
    String? coverUri,
  }) {
    return Artist(
      id: id ?? this.id,
      name: name ?? this.name,
      coverUri: coverUri ?? this.coverUri,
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

  factory Artist.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'] ?? '';
    String? coverUri = (json['coverUri'] as String?) ?? (json['ogImage'] as String?);
    final cover = json['cover'];
    if ((coverUri == null || coverUri.isEmpty) && cover is Map<String, dynamic>) {
      coverUri = cover['uri'] as String?;
      if ((coverUri == null || coverUri.isEmpty) &&
          cover['itemsUri'] is List<dynamic>) {
        final items = cover['itemsUri'] as List<dynamic>;
        if (items.isNotEmpty && items.first is String) {
          coverUri = items.first as String;
        }
      }
    }

    return Artist(
      id: '$rawId',
      name: ((json['name'] as String?) ?? 'Исполнитель').trim(),
      coverUri: coverUri,
    );
  }
}

/// Full artist profile with tracks and discography.
class ArtistDetails {
  const ArtistDetails({
    required this.artist,
    required this.tracks,
    required this.albums,
  });

  final Artist artist;
  final List<Track> tracks;
  final List<Album> albums;
}
