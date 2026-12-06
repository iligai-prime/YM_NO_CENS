import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/player_controller.dart';
import '../theme/apple_music_theme.dart';
import '../widgets/track_tile.dart';
import 'settings_screen.dart';

class MyWaveScreen extends StatelessWidget {
  const MyWaveScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final isWaveActive = player.isMyWaveMode && player.currentTrack != null;

    return CustomScrollView(
      slivers: [
        SliverAppBar(
          pinned: true,
          backgroundColor: AppleMusicColors.background.withValues(alpha: 0.9),
          title: const Text(
            'Моя волна',
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.6,
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'Настройки',
              onPressed: () {
                Navigator.of(context).push(
                  CupertinoPageRoute<void>(
                    builder: (_) => const SettingsScreen(),
                  ),
                );
              },
              icon: const Icon(
                CupertinoIcons.gear_alt_fill,
                color: AppleMusicColors.accent,
              ),
            ),
          ],
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: GestureDetector(
              onTap: () {
                if (isWaveActive) {
                  player.togglePlayPause();
                } else {
                  player.startMyWave();
                }
              },
              child: Container(
                height: 196,
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFFFA243C),
                      Color(0xFFA0153E),
                      Color(0xFF1F1124),
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppleMusicColors.accent.withValues(alpha: 0.3),
                      blurRadius: 28,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.3),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text(
                            'ПЕРСОНАЛЬНЫЙ ПОТОК',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        if (isWaveActive)
                          GestureDetector(
                            onTap: player.startMyWave,
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.3),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                CupertinoIcons.refresh,
                                color: Colors.white,
                                size: 18,
                              ),
                            ),
                          ),
                      ],
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Моя волна',
                                style: TextStyle(
                                  fontSize: 28,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                isWaveActive
                                    ? (player.currentTrack?.displayTitle ??
                                        'Играет')
                                    : 'Бесконечная музыка под твой вкус',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.white.withValues(alpha: 0.85),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Container(
                          width: 54,
                          height: 54,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: player.isLoadingTrack && player.isMyWaveMode
                              ? const CupertinoActivityIndicator(
                                  color: Colors.black,
                                )
                              : Icon(
                                  isWaveActive && player.isPlaying
                                      ? CupertinoIcons.pause_fill
                                      : CupertinoIcons.play_fill,
                                  color: Colors.black,
                                  size: 26,
                                ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (player.errorMessage != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text(
                player.errorMessage!,
                style: const TextStyle(
                  color: AppleMusicColors.accent,
                  fontSize: 13.5,
                ),
              ),
            ),
          ),
        if (player.queue.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                player.isMyWaveMode ? 'Далее в волне' : 'Текущая очередь',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppleMusicColors.textPrimary,
                ),
              ),
            ),
          ),
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final track = player.queue[index];
                return TrackTile(
                  track: track,
                  onTap: () => player.jumpToQueueIndex(index),
                  showDivider: index != player.queue.length - 1,
                );
              },
              childCount: player.queue.length,
            ),
          ),
        ] else
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(24, 36, 24, 0),
              child: Column(
                children: [
                  Icon(
                    CupertinoIcons.music_note_list,
                    size: 46,
                    color: AppleMusicColors.textSecondary,
                  ),
                  SizedBox(height: 12),
                  Text(
                    'Нажми на карточку «Моя волна»,\nчтобы запустить поток',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.4,
                      color: AppleMusicColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 150)),
      ],
    );
  }
}
