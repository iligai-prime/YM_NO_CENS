import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/track.dart';
import '../services/download_service.dart';
import '../services/override_service.dart';
import '../services/player_controller.dart';
import '../theme/apple_music_theme.dart';
import 'artwork_image.dart';
import 'track_options_sheet.dart';

class TrackTile extends StatelessWidget {
  const TrackTile({
    super.key,
    required this.track,
    required this.onTap,
    this.showDivider = true,
    this.showGoToAlbum = true,
  });

  final Track track;
  final VoidCallback onTap;
  final bool showDivider;
  final bool showGoToAlbum;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final overrides = context.watch<OverrideService>();
    final downloads = context.watch<DownloadService>();
    final displayTrack = overrides.applyTrackMetadata(track);
    final isCurrent = player.currentTrack?.id == track.id;
    final hasOverride = overrides.hasAnyAvailableOverrideForTrack(track);
    final isDownloaded = downloads.isDownloaded(track.id);
    final isDownloading = downloads.isDownloading(track.id);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          onLongPress: () => showTrackOptionsSheet(
            context,
            displayTrack,
            showGoToAlbum: showGoToAlbum,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    ArtworkImage(
                      url: displayTrack.coverUrl(size: 200),
                      size: 50,
                      borderRadius: 8,
                    ),
                    if (isCurrent)
                      Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.52),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          player.isPlaying
                              ? CupertinoIcons.waveform
                              : CupertinoIcons.play_fill,
                          color: AppleMusicColors.accent,
                          size: 22,
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              displayTrack.displayTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                                color: isCurrent
                                    ? AppleMusicColors.accent
                                    : AppleMusicColors.textPrimary,
                              ),
                            ),
                          ),
                          if (displayTrack.explicit) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: AppleMusicColors.textSecondary
                                    .withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(3),
                              ),
                              child: const Text(
                                'E',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: AppleMusicColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                          if (hasOverride) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: AppleMusicColors.overrideAccent
                                    .withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                'ALT',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: AppleMusicColors.overrideAccent,
                                ),
                              ),
                            ),
                          ],
                          if (isDownloading) ...[
                            const SizedBox(width: 6),
                            const CupertinoActivityIndicator(radius: 6),
                          ] else if (isDownloaded) ...[
                            const SizedBox(width: 6),
                            const Icon(
                              CupertinoIcons.arrow_down_circle_fill,
                              size: 13.5,
                              color: AppleMusicColors.overrideAccent,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        displayTrack.artistNames,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AppleMusicColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => showTrackOptionsSheet(
                    context,
                    displayTrack,
                    showGoToAlbum: showGoToAlbum,
                  ),
                  icon: const Icon(
                    CupertinoIcons.ellipsis,
                    color: AppleMusicColors.textSecondary,
                    size: 20,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (showDivider)
          const Padding(
            padding: EdgeInsets.only(left: 78, right: 16),
            child: Divider(height: 0.5, thickness: 0.5),
          ),
      ],
    );
  }
}
