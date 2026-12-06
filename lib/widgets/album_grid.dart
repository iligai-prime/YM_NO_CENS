import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';

import '../models/album.dart';
import '../screens/album_detail_screen.dart';
import '../services/override_service.dart';
import '../theme/apple_music_theme.dart';
import 'artwork_image.dart';

/// Shared 2-column Apple Music-styled album grid used in Library and Search.
class AlbumGrid extends StatelessWidget {
  const AlbumGrid({
    super.key,
    required this.albums,
  });

  final List<Album> albums;

  @override
  Widget build(BuildContext context) {
    final overrides = context.watch<OverrideService>();
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 16,
          crossAxisSpacing: 14,
          childAspectRatio: 0.74,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final album = overrides.applyAlbumMetadata(albums[index]);
            final subtitle = album.year != null
                ? '${album.artistNames} • ${album.year}'
                : album.artistNames;

            return GestureDetector(
              onTap: () {
                Navigator.of(context).push(
                  CupertinoPageRoute<void>(
                    builder: (_) => AlbumDetailScreen(
                      albumId: album.id,
                      initialAlbum: album,
                    ),
                  ),
                );
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (_, constraints) => ArtworkImage(
                        url: album.coverUrl(size: 400),
                        size: constraints.maxWidth,
                        borderRadius: 14,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    album.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppleMusicColors.textPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppleMusicColors.textSecondary,
                    ),
                  ),
                ],
              ),
            );
          },
          childCount: albums.length,
        ),
      ),
    );
  }
}
