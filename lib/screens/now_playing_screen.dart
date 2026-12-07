import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/track.dart';
import '../services/override_service.dart';
import '../services/player_controller.dart';
import '../services/web_proxy_helper.dart';
import '../services/yandex_music_api.dart';
import '../theme/apple_music_theme.dart';
import '../widgets/artwork_image.dart';
import '../widgets/track_options_sheet.dart';
import '../widgets/track_tile.dart';

class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({super.key});

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> {
  double? _draggingSeconds;
  double _dragOffsetY = 0;
  bool _isDraggingSheet = false;

  String _formatDuration(Duration d) {
    final totalSeconds = d.inSeconds.clamp(0, 86400);
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final overrides = context.watch<OverrideService>();
    final rawTrack = player.currentTrack;

    if (rawTrack == null) {
      return const Scaffold(
        backgroundColor: AppleMusicColors.background,
        body: Center(child: CupertinoActivityIndicator()),
      );
    }

    final track = player.forceYandexForCurrent
        ? rawTrack
        : overrides.applyTrackMetadata(rawTrack);

    final coverUrl = track.coverUrl(size: 800);
    final totalMs = player.duration.inMilliseconds.clamp(1, 36000000);
    final totalSec = totalMs / 1000.0;
    final currentSec =
        (_draggingSeconds ?? (player.position.inMilliseconds / 1000.0))
            .clamp(0.0, totalSec);
    final remaining = Duration(
      milliseconds: ((totalSec - currentSec) * 1000).round().clamp(0, totalMs),
    );
    final isLiked = player.isLiked(rawTrack.id);
    final canToggleSource = player.isCurrentTrackOverridden ||
        player.forceYandexForCurrent ||
        overrides.hasAnyAvailableOverrideForTrack(rawTrack);

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragStart: (_) {
        setState(() => _isDraggingSheet = true);
      },
      onVerticalDragUpdate: (details) {
        if (details.delta.dy > 0 || _dragOffsetY > 0) {
          setState(() {
            _dragOffsetY = (_dragOffsetY + details.delta.dy).clamp(0.0, 600.0);
          });
        }
      },
      onVerticalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (_dragOffsetY > 110 || velocity > 550) {
          Navigator.of(context).pop();
        } else {
          setState(() {
            _isDraggingSheet = false;
            _dragOffsetY = 0;
          });
        }
      },
      onVerticalDragCancel: () {
        setState(() {
          _isDraggingSheet = false;
          _dragOffsetY = 0;
        });
      },
      child: AnimatedContainer(
        duration: _isDraggingSheet
            ? Duration.zero
            : const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, _dragOffsetY, 0),
        child: ClipRRect(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(_dragOffsetY > 0 ? 28 : 0),
          ),
          child: Scaffold(
            backgroundColor: AppleMusicColors.background,
            body: Stack(
        fit: StackFit.expand,
        children: [
          if (coverUrl != null)
            ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 65, sigmaY: 65),
              child: kIsWeb
                  ? Image.network(
                      maybeProxyImageUrl(coverUrl)!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    )
                  : CachedNetworkImage(
                      imageUrl: coverUrl,
                      fit: BoxFit.cover,
                    ),
            ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.45),
                  Colors.black.withValues(alpha: 0.72),
                  Colors.black.withValues(alpha: 0.92),
                ],
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 42,
                      height: 5,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  const Spacer(),
                  AnimatedScale(
                    scale: player.isPlaying ? 1.0 : 0.86,
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.55),
                            blurRadius: 38,
                            offset: const Offset(0, 18),
                          ),
                        ],
                      ),
                      child: ArtworkImage(
                        url: coverUrl,
                        size: (MediaQuery.of(context).size.width - 56)
                            .clamp(220, 340),
                        borderRadius: 20,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (canToggleSource)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: GestureDetector(
                          onTap: player.toggleSourceForCurrentTrack,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: player.isCurrentTrackOverridden
                                  ? AppleMusicColors.overrideAccent
                                      .withValues(alpha: 0.22)
                                  : Colors.white.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: player.isCurrentTrackOverridden
                                    ? AppleMusicColors.overrideAccent
                                        .withValues(alpha: 0.6)
                                    : Colors.white.withValues(alpha: 0.2),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  CupertinoIcons.arrow_2_circlepath,
                                  size: 14,
                                  color: player.isCurrentTrackOverridden
                                      ? AppleMusicColors.overrideAccent
                                      : Colors.white,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  player.isCurrentTrackOverridden
                                      ? '${player.currentSourceLabel} • переключить на Яндекс'
                                      : 'Яндекс Музыка • вернуть свою версию',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: player.isCurrentTrackOverridden
                                        ? AppleMusicColors.overrideAccent
                                        : Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              track.displayTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              track.artistNames,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 17,
                                color: Colors.white.withValues(alpha: 0.72),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => player.toggleLike(track),
                        icon: Icon(
                          isLiked
                              ? CupertinoIcons.heart_fill
                              : CupertinoIcons.heart,
                          color: isLiked
                              ? AppleMusicColors.accent
                              : Colors.white.withValues(alpha: 0.85),
                          size: 24,
                        ),
                      ),
                      IconButton(
                        onPressed: () => showTrackOptionsSheet(context, track),
                        icon: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            CupertinoIcons.ellipsis,
                            color: Colors.white,
                            size: 16,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 4,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 6,
                      ),
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 14,
                      ),
                      activeTrackColor: Colors.white,
                      inactiveTrackColor: Colors.white.withValues(alpha: 0.25),
                      thumbColor: Colors.white,
                    ),
                    child: Slider(
                      value: currentSec,
                      min: 0,
                      max: totalSec,
                      onChanged: (v) => setState(() => _draggingSeconds = v),
                      onChangeEnd: (v) async {
                        setState(() => _draggingSeconds = null);
                        await player.seek(
                          Duration(milliseconds: (v * 1000).round()),
                        );
                      },
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _formatDuration(
                          Duration(milliseconds: (currentSec * 1000).round()),
                        ),
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.65),
                        ),
                      ),
                      Text(
                        '-${_formatDuration(remaining)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.65),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      IconButton(
                        onPressed: player.skipToPrevious,
                        icon: const Icon(
                          CupertinoIcons.backward_fill,
                          color: Colors.white,
                          size: 36,
                        ),
                      ),
                      SizedBox(
                        width: 72,
                        height: 72,
                        child: IconButton(
                          onPressed: player.togglePlayPause,
                          icon: player.isLoadingTrack
                              ? const CupertinoActivityIndicator(
                                  radius: 16,
                                  color: Colors.white,
                                )
                              : Icon(
                                  player.isPlaying
                                      ? CupertinoIcons.pause_fill
                                      : CupertinoIcons.play_fill,
                                  color: Colors.white,
                                  size: 48,
                                ),
                        ),
                      ),
                      IconButton(
                        onPressed: player.skipToNext,
                        icon: const Icon(
                          CupertinoIcons.forward_fill,
                          color: Colors.white,
                          size: 36,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      IconButton(
                        tooltip: 'Текст песни',
                        onPressed: () => _showLyricsSheet(context, track),
                        icon: Icon(
                          CupertinoIcons.quote_bubble,
                          color: Colors.white.withValues(alpha: 0.78),
                          size: 22,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Повтор трека',
                        onPressed: player.toggleRepeatOne,
                        icon: Icon(
                          CupertinoIcons.repeat_1,
                          color: player.isRepeatingOne
                              ? AppleMusicColors.accent
                              : Colors.white.withValues(alpha: 0.78),
                          size: 22,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Подменить версию',
                        onPressed: () => showTrackOptionsSheet(context, track),
                        icon: Icon(
                          CupertinoIcons.arrow_swap,
                          color: player.isCurrentTrackOverridden
                              ? AppleMusicColors.overrideAccent
                              : Colors.white.withValues(alpha: 0.78),
                          size: 22,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Очередь',
                        onPressed: () => _showQueueSheet(context),
                        icon: Icon(
                          CupertinoIcons.list_bullet,
                          color: Colors.white.withValues(alpha: 0.78),
                          size: 22,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                ],
              ),
            ),
          ),
        ],
      ),
          ),
        ),
      ),
    );
  }

  Future<({String? text, bool fromCatalog})> _loadLyrics(
    YandexMusicApi api,
    OverrideService overrides,
    Track track, {
    required bool forceYandex,
  }) async {
    if (!forceYandex) {
      final catalogLyrics = await overrides.getCatalogLyrics(track);
      if (catalogLyrics != null && catalogLyrics.isNotEmpty) {
        return (text: catalogLyrics, fromCatalog: true);
      }
    }
    final apiLyrics = await api.getTrackLyrics(track.id);
    return (text: apiLyrics, fromCatalog: false);
  }

  Future<void> _showLyricsSheet(BuildContext context, Track track) async {
    final api = context.read<YandexMusicApi>();
    final overrides = context.read<OverrideService>();
    final player = context.read<PlayerController>();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppleMusicColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        maxChildSize: 0.9,
        builder: (_, scrollController) =>
            FutureBuilder<({String? text, bool fromCatalog})>(
          future: _loadLyrics(
            api,
            overrides,
            player.currentTrack ?? track,
            forceYandex: player.forceYandexForCurrent,
          ),
          builder: (_, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CupertinoActivityIndicator());
            }
            final result = snapshot.data;
            final lyrics = result?.text;
            final fromCatalog = result?.fromCatalog ?? false;
            return ListView(
              controller: scrollController,
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  track.displayTitle,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  fromCatalog
                      ? '${track.artistNames} • Без цензуры (FkCensorData)'
                      : track.artistNames,
                  style: TextStyle(
                    fontSize: 14,
                    color: fromCatalog
                        ? AppleMusicColors.overrideAccent
                        : AppleMusicColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  lyrics ?? 'Текст песни отсутствует.',
                  style: const TextStyle(
                    fontSize: 17,
                    height: 1.55,
                    color: Colors.white,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _showQueueSheet(BuildContext context) async {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppleMusicColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        maxChildSize: 0.9,
        builder: (_, scrollController) {
          final player = sheetContext.watch<PlayerController>();
          return Column(
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Text(
                  'Очередь воспроизведения',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.builder(
                  controller: scrollController,
                  itemCount: player.queue.length,
                  itemBuilder: (_, index) {
                    final item = player.queue[index];
                    return TrackTile(
                      track: item,
                      onTap: () {
                        player.jumpToQueueIndex(index);
                        Navigator.pop(sheetContext);
                      },
                      showDivider: index != player.queue.length - 1,
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
