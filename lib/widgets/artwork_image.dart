import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';

import '../services/web_proxy_helper.dart';
import '../theme/apple_music_theme.dart';

/// Rounded Apple Music-style album/track artwork with graceful dark fallback.
class ArtworkImage extends StatelessWidget {
  const ArtworkImage({
    super.key,
    required this.url,
    this.size = 48,
    this.borderRadius = 8,
    this.iconSize,
  });

  final String? url;
  final double size;
  final double borderRadius;
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final placeholder = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppleMusicColors.surfaceElevated,
        borderRadius: radius,
      ),
      child: Icon(
        CupertinoIcons.music_note,
        color: AppleMusicColors.textSecondary,
        size: iconSize ?? (size * 0.45),
      ),
    );

    final resolvedUrl = maybeProxyImageUrl(url);
    if (resolvedUrl == null || resolvedUrl.isEmpty) {
      return placeholder;
    }

    if (kIsWeb) {
      return ClipRRect(
        borderRadius: radius,
        child: Image.network(
          resolvedUrl,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => placeholder,
        ),
      );
    }

    return ClipRRect(
      borderRadius: radius,
      child: CachedNetworkImage(
        imageUrl: resolvedUrl,
        width: size,
        height: size,
        fit: BoxFit.cover,
        placeholder: (_, __) => placeholder,
        errorWidget: (_, __, ___) => placeholder,
      ),
    );
  }
}
