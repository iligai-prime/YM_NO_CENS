/// Represents a user playlist in Yandex Music.
class UserPlaylist {
  const UserPlaylist({
    required this.kind,
    required this.ownerUid,
    required this.title,
    required this.trackCount,
    this.coverUri,
    this.description,
  });

  final int kind;
  final int ownerUid;
  final String title;
  final int trackCount;
  final String? coverUri;
  final String? description;

  String? coverUrl({int size = 400}) {
    final uri = coverUri?.trim();
    if (uri == null || uri.isEmpty) return null;
    final replaced = uri.replaceAll('%%', '${size}x$size');
    if (replaced.startsWith('http://') || replaced.startsWith('https://')) {
      return replaced;
    }
    return 'https://$replaced';
  }

  factory UserPlaylist.fromJson(Map<String, dynamic> json) {
    final kindRaw = json['kind'];
    final kind = kindRaw is int ? kindRaw : int.tryParse('$kindRaw') ?? 0;

    final owner = json['owner'] as Map<String, dynamic>? ?? const {};
    final ownerUidRaw = owner['uid'] ?? json['uid'];
    final ownerUid =
        ownerUidRaw is int ? ownerUidRaw : int.tryParse('$ownerUidRaw') ?? 0;

    final trackCountRaw = json['trackCount'];
    final trackCount = trackCountRaw is int
        ? trackCountRaw
        : int.tryParse('$trackCountRaw') ?? 0;

    String? coverUri = json['ogImage'] as String?;
    final cover = json['cover'] as Map<String, dynamic>?;
    if ((coverUri == null || coverUri.isEmpty) && cover != null) {
      coverUri = cover['uri'] as String?;
      if (coverUri == null || coverUri.isEmpty) {
        final items = cover['itemsUri'] as List<dynamic>?;
        if (items != null && items.isNotEmpty && items.first is String) {
          coverUri = items.first as String;
        }
      }
    }

    return UserPlaylist(
      kind: kind,
      ownerUid: ownerUid,
      title: ((json['title'] as String?) ?? 'Плейлист').trim(),
      trackCount: trackCount,
      coverUri: coverUri,
      description: (json['description'] as String?)?.trim(),
    );
  }
}
