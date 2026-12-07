import 'artist.dart';

/// Source type for a user-configured track version override.
enum OverrideSourceType {
  localFile,
  remoteUrl,
  alternateTrackId,
}

/// Maps a Yandex Music track ID to an alternate audio source
/// (e.g. an original/older unedited version of a re-uploaded track).
class TrackOverride {
  const TrackOverride({
    required this.trackId,
    required this.type,
    required this.value,
    required this.label,
    this.enabled = true,
    this.trackTitle,
    this.trackArtist,
  });

  final String trackId;
  final OverrideSourceType type;
  final String value;
  final String label;
  final bool enabled;
  final String? trackTitle;
  final String? trackArtist;

  TrackOverride copyWith({
    String? trackId,
    OverrideSourceType? type,
    String? value,
    String? label,
    bool? enabled,
    String? trackTitle,
    String? trackArtist,
  }) {
    return TrackOverride(
      trackId: trackId ?? this.trackId,
      type: type ?? this.type,
      value: value ?? this.value,
      label: label ?? this.label,
      enabled: enabled ?? this.enabled,
      trackTitle: trackTitle ?? this.trackTitle,
      trackArtist: trackArtist ?? this.trackArtist,
    );
  }

  Map<String, dynamic> toJson() => {
        'trackId': trackId,
        'type': type.name,
        'value': value,
        'label': label,
        'enabled': enabled,
        'trackTitle': trackTitle,
        'trackArtist': trackArtist,
      };

  factory TrackOverride.fromJson(Map<String, dynamic> json) {
    final typeName =
        json['type'] as String? ?? OverrideSourceType.remoteUrl.name;
    final type = OverrideSourceType.values.firstWhere(
      (e) => e.name == typeName,
      orElse: () => OverrideSourceType.remoteUrl,
    );

    return TrackOverride(
      trackId: '${json['trackId'] ?? ''}',
      type: type,
      value: (json['value'] as String?) ?? '',
      label: (json['label'] as String?) ?? 'Своя версия',
      enabled: (json['enabled'] as bool?) ?? true,
      trackTitle: json['trackTitle'] as String?,
      trackArtist: json['trackArtist'] as String?,
    );
  }
}

/// Catalog or manual metadata override for a track (uncensored title, artists, cover, duration).
class TrackMetadataOverride {
  const TrackMetadataOverride({
    this.title,
    this.version,
    this.artists,
    this.artistRefs,
    this.coverUri,
    this.durationMs,
    this.lyricsUrl,
  });

  final String? title;
  final String? version;
  final List<String>? artists;
  final List<ArtistRef>? artistRefs;
  final String? coverUri;
  final int? durationMs;
  final String? lyricsUrl;

  TrackMetadataOverride mergeWith(TrackMetadataOverride other) {
    return TrackMetadataOverride(
      title: title ?? other.title,
      version: version ?? other.version,
      artists:
          (artists != null && artists!.isNotEmpty) ? artists : other.artists,
      artistRefs: (artistRefs != null && artistRefs!.isNotEmpty)
          ? artistRefs
          : other.artistRefs,
      coverUri: coverUri ?? other.coverUri,
      durationMs: durationMs ?? other.durationMs,
      lyricsUrl: lyricsUrl ?? other.lyricsUrl,
    );
  }

  Map<String, dynamic> toJson() => {
        'title': title,
        'version': version,
        'artists': artists,
        'coverUri': coverUri,
        'durationMs': durationMs,
        'lyricsUrl': lyricsUrl,
      };

  factory TrackMetadataOverride.fromJson(Map<String, dynamic> json) {
    final rawArtists = json['artists'] as List<dynamic>?;
    return TrackMetadataOverride(
      title: json['title'] as String?,
      version: json['version'] as String?,
      artists: rawArtists?.whereType<String>().toList(growable: false),
      coverUri: json['coverUri'] as String?,
      durationMs: json['durationMs'] as int?,
      lyricsUrl: json['lyricsUrl'] as String?,
    );
  }
}

/// Catalog metadata & restored tracklist override for an album.
class AlbumMetadataOverride {
  const AlbumMetadataOverride({
    this.title,
    this.artists,
    this.artistRefs,
    this.coverUri,
    this.volumes,
  });

  final String? title;
  final List<String>? artists;
  final List<ArtistRef>? artistRefs;
  final String? coverUri;
  final List<List<String>>? volumes;
}

/// Catalog metadata override for an artist.
class ArtistMetadataOverride {
  const ArtistMetadataOverride({
    this.name,
    this.coverUri,
  });

  final String? name;
  final String? coverUri;
}

/// Entry specifying a hidden/restored track or album inserted into an artist page.
class ArtistInsertionEntry {
  const ArtistInsertionEntry({
    required this.releaseId,
    this.index,
  });

  final String releaseId;
  final int? index;
}

/// Tracks and albums to inject into an artist's profile (`artistsInsertions`).
class ArtistInsertions {
  const ArtistInsertions({
    this.tracks = const [],
    this.albums = const [],
  });

  final List<ArtistInsertionEntry> tracks;
  final List<ArtistInsertionEntry> albums;
}
