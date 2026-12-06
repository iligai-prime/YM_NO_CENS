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
    final typeName = json['type'] as String? ?? OverrideSourceType.remoteUrl.name;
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

/// Catalog metadata override for a track (uncensored title, artists, cover, duration).
class TrackMetadataOverride {
  const TrackMetadataOverride({
    this.title,
    this.version,
    this.artists,
    this.coverUri,
    this.durationMs,
  });

  final String? title;
  final String? version;
  final List<String>? artists;
  final String? coverUri;
  final int? durationMs;

  TrackMetadataOverride mergeWith(TrackMetadataOverride other) {
    return TrackMetadataOverride(
      title: title ?? other.title,
      version: version ?? other.version,
      artists: (artists != null && artists!.isNotEmpty) ? artists : other.artists,
      coverUri: coverUri ?? other.coverUri,
      durationMs: durationMs ?? other.durationMs,
    );
  }
}

/// Catalog metadata & restored tracklist override for an album.
class AlbumMetadataOverride {
  const AlbumMetadataOverride({
    this.title,
    this.artists,
    this.coverUri,
    this.volumes,
  });

  final String? title;
  final List<String>? artists;
  final String? coverUri;
  final List<List<String>>? volumes;
}
