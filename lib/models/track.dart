import 'artist.dart';

/// Represents a music track from Yandex Music API.
class Track {
  const Track({
    required this.id,
    this.realId,
    this.substitutedId,
    this.albumId,
    required this.title,
    this.version,
    required this.artists,
    this.artistRefs = const [],
    this.albumTitle,
    this.coverUri,
    required this.durationMs,
    this.explicit = false,
    this.available = true,
  });

  final String id;
  final String? realId;
  final String? substitutedId;
  final String? albumId;
  final String title;
  final String? version;
  final List<String> artists;
  final List<ArtistRef> artistRefs;
  final String? albumTitle;
  final String? coverUri;
  final int durationMs;
  final bool explicit;
  final bool available;

  String get fullId =>
      albumId != null && albumId!.isNotEmpty ? '$id:$albumId' : id;

  /// All candidate Yandex track IDs (`id`, `realId`, `substituted.id`) in priority order.
  List<String> get candidateIds {
    final result = <String>[];
    if (id.isNotEmpty) result.add(id);
    if (realId != null && realId!.isNotEmpty && !result.contains(realId)) {
      result.add(realId!);
    }
    if (substitutedId != null &&
        substitutedId!.isNotEmpty &&
        !result.contains(substitutedId)) {
      result.add(substitutedId!);
    }
    return result;
  }

  String get artistNames =>
      artists.isNotEmpty ? artists.join(', ') : 'Неизвестный исполнитель';

  String get displayTitle {
    final v = version?.trim();
    if (v == null || v.isEmpty) return title;
    return '$title ($v)';
  }

  Duration get duration => Duration(milliseconds: durationMs);

  Track copyWith({
    String? id,
    String? realId,
    String? substitutedId,
    String? albumId,
    String? title,
    String? version,
    List<String>? artists,
    List<ArtistRef>? artistRefs,
    String? albumTitle,
    String? coverUri,
    int? durationMs,
    bool? explicit,
    bool? available,
  }) {
    return Track(
      id: id ?? this.id,
      realId: realId ?? this.realId,
      substitutedId: substitutedId ?? this.substitutedId,
      albumId: albumId ?? this.albumId,
      title: title ?? this.title,
      version: version ?? this.version,
      artists: artists ?? this.artists,
      artistRefs: artistRefs ?? this.artistRefs,
      albumTitle: albumTitle ?? this.albumTitle,
      coverUri: coverUri ?? this.coverUri,
      durationMs: durationMs ?? this.durationMs,
      explicit: explicit ?? this.explicit,
      available: available ?? this.available,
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

  factory Track.fromJson(
    Map<String, dynamic> json, {
    String? fallbackAlbumId,
    String? fallbackAlbumTitle,
    String? fallbackCoverUri,
  }) {
    final rawId = json['id'] ?? json['realId'] ?? '';
    final id = '$rawId';
    final realId = json['realId'] != null ? '${json['realId']}' : null;

    final substituted = json['substituted'];
    final substitutedId =
        (substituted is Map<String, dynamic> && substituted['id'] != null)
            ? '${substituted['id']}'
            : null;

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

    final rawAlbums = json['albums'] as List<dynamic>? ?? const [];
    final firstAlbum =
        rawAlbums.isNotEmpty && rawAlbums.first is Map<String, dynamic>
            ? rawAlbums.first as Map<String, dynamic>
            : null;

    final albumId = firstAlbum != null && firstAlbum['id'] != null
        ? '${firstAlbum['id']}'
        : fallbackAlbumId;
    final albumTitle =
        (firstAlbum?['title'] as String?)?.trim() ?? fallbackAlbumTitle;

    final coverUri = (json['coverUri'] as String?) ??
        (json['ogImage'] as String?) ??
        (firstAlbum?['coverUri'] as String?) ??
        fallbackCoverUri;

    final durationRaw = json['durationMs'];
    final durationMs =
        durationRaw is int ? durationRaw : int.tryParse('$durationRaw') ?? 0;

    final contentWarning = json['contentWarning'] as String?;
    final explicit =
        contentWarning == 'explicit' || (json['explicit'] as bool? ?? false);
    final available = (json['available'] as bool?) ?? true;

    return Track(
      id: id,
      realId: realId,
      substitutedId: substitutedId,
      albumId: albumId,
      title: ((json['title'] as String?) ?? 'Без названия').trim(),
      version: (json['version'] as String?)?.trim(),
      artists: artists,
      artistRefs: artistRefs,
      albumTitle: albumTitle,
      coverUri: coverUri,
      durationMs: durationMs,
      explicit: explicit,
      available: available,
    );
  }
}
