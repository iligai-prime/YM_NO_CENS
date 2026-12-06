import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../screens/now_playing_screen.dart';
import '../services/override_service.dart';
import '../services/player_controller.dart';
import '../theme/apple_music_theme.dart';
import 'artwork_image.dart';

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final overrides = context.watch<OverrideService>();
    final rawTrack = player.currentTrack;
    if (rawTrack == null) return const SizedBox.shrink();
    final track = player.forceYandexForCurrent
        ? rawTrack
        : overrides.applyTrackMetadata(rawTrack);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: GestureDetector(
        onTap: () {
          Navigator.of(context, rootNavigator: true).push(
            PageRouteBuilder<void>(
              opaque: false,
              pageBuilder: (_, __, ___) => const NowPlayingScreen(),
              transitionsBuilder: (_, animation, __, child) {
                final curved = CurvedAnimation(
                  parent: animation,
                  curve: Curves.easeOutCubic,
                );
                return SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 1),
                    end: Offset.zero,
                  ).animate(curved),
                  child: child,
                );
              },
            ),
          );
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Container(
              height: 62,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: AppleMusicColors.surfaceElevated.withValues(alpha: 0.78),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.08),
                  width: 0.7,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.45),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                children: [
                  ArtworkImage(
                    url: track.coverUrl(size: 200),
                    size: 44,
                    borderRadius: 9,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                track.displayTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppleMusicColors.textPrimary,
                                ),
                              ),
                            ),
                            if (player.isCurrentTrackOverridden) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: AppleMusicColors.overrideAccent
                                      .withValues(alpha: 0.22),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'ALT',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppleMusicColors.overrideAccent,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 1),
                        Text(
                          track.artistNames,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppleMusicColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (player.isLoadingTrack)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: CupertinoActivityIndicator(),
                    )
                  else ...[
                    IconButton(
                      onPressed: player.togglePlayPause,
                      icon: Icon(
                        player.isPlaying
                            ? CupertinoIcons.pause_fill
                            : CupertinoIcons.play_fill,
                        color: AppleMusicColors.textPrimary,
                        size: 24,
                      ),
                    ),
                    IconButton(
                      onPressed: player.skipToNext,
                      icon: const Icon(
                        CupertinoIcons.forward_fill,
                        color: AppleMusicColors.textPrimary,
                        size: 22,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
