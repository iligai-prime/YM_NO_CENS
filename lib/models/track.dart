/// Represents a music track from Yandex Music API.
class Track {
  const Track({
    required this.id,
    this.albumId,
    required this.title,
    this.version,
    required this.artists,
    this.albumTitle,
    this.coverUri,
    required this.durationMs,
    this.explicit = false,
    this.available = true,
  });

  final String id;
  final String? albumId;
  final String title;
  final String? version;
  final List<String> artists;
  final String? albumTitle;
  final String? coverUri;
  final int durationMs;
  final bool explicit;
  final bool available;

  String get fullId => albumId != null && albumId!.isNotEmpty ? '$id:$albumId' : id;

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
    String? albumId,
    String? title,
    String? version,
    List<String>? artists,
    String? albumTitle,
    String? coverUri,
    int? durationMs,
    bool? explicit,
    bool? available,
  }) {
    return Track(
      id: id ?? this.id,
      albumId: albumId ?? this.albumId,
      title: title ?? this.title,
      version: version ?? this.version,
      artists: artists ?? this.artists,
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

    final rawArtists = json['artists'] as List<dynamic>? ?? const [];
    final artists = rawArtists
        .whereType<Map<String, dynamic>>()
        .map((a) => (a['name'] as String?)?.trim() ?? '')
        .where((name) => name.isNotEmpty)
        .toList(growable: false);

    final rawAlbums = json['albums'] as List<dynamic>? ?? const [];
    final firstAlbum = rawAlbums.isNotEmpty && rawAlbums.first is Map<String, dynamic>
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
    final explicit = contentWarning == 'explicit';
    final available = (json['available'] as bool?) ?? true;

    return Track(
      id: id,
      albumId: albumId,
      title: ((json['title'] as String?) ?? 'Без названия').trim(),
      version: (json['version'] as String?)?.trim(),
      artists: artists,
      albumTitle: albumTitle,
      coverUri: coverUri,
      durationMs: durationMs,
      explicit: explicit,
      available: available,
    );
  }
}
