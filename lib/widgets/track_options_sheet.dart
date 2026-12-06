import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/track.dart';
import '../screens/album_detail_screen.dart';
import '../services/override_service.dart';
import '../services/player_controller.dart';
import '../theme/apple_music_theme.dart';
import 'artwork_image.dart';

Future<void> showTrackOptionsSheet(
  BuildContext context,
  Track track, {
  bool showGoToAlbum = true,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => TrackOptionsSheet(
      track: track,
      showGoToAlbum: showGoToAlbum,
    ),
  );
}

class TrackOptionsSheet extends StatelessWidget {
  const TrackOptionsSheet({
    super.key,
    required this.track,
    this.showGoToAlbum = true,
  });

  final Track track;
  final bool showGoToAlbum;

  @override
  Widget build(BuildContext context) {
    final overrides = context.watch<OverrideService>();
    final player = context.watch<PlayerController>();
    final existing = overrides.getManualOverride(track.id);
    final isLiked = player.isLiked(track.id);
    final isCurrentTrack = player.currentTrack?.id == track.id;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: Container(
          color: AppleMusicColors.surface.withValues(alpha: 0.92),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    ArtworkImage(
                      url: track.coverUrl(size: 200),
                      size: 54,
                      borderRadius: 10,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            track.displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: AppleMusicColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            track.artistNames,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              color: AppleMusicColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          GestureDetector(
                            onTap: () {
                              Clipboard.setData(ClipboardData(text: track.id));
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Track ID ${track.id} скопирован',
                                  ),
                                ),
                              );
                            },
                            child: Text(
                              'ID: ${track.id} • нажми, чтобы скопировать',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppleMusicColors.accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(height: 1),
                _SheetActionTile(
                  icon: isLiked
                      ? CupertinoIcons.heart_fill
                      : CupertinoIcons.heart,
                  iconColor: isLiked
                      ? AppleMusicColors.accent
                      : AppleMusicColors.textPrimary,
                  title: isLiked ? 'Убрать из «Мне нравится»' : 'Мне нравится',
                  onTap: () {
                    player.toggleLike(track);
                    Navigator.pop(context);
                  },
                ),
                if (showGoToAlbum &&
                    track.albumId != null &&
                    track.albumId!.isNotEmpty)
                  _SheetActionTile(
                    icon: CupertinoIcons.music_albums,
                    iconColor: AppleMusicColors.textPrimary,
                    title: 'Перейти к альбому',
                    subtitle: (track.albumTitle != null &&
                            track.albumTitle!.isNotEmpty)
                        ? track.albumTitle
                        : null,
                    onTap: () {
                      final navigator = Navigator.of(context);
                      navigator.pop();
                      navigator.push(
                        CupertinoPageRoute<void>(
                          builder: (_) => AlbumDetailScreen(
                            albumId: track.albumId!,
                            initialTitle: track.albumTitle,
                            initialArtist: track.artistNames,
                            initialCoverUrl: track.coverUrl(size: 600),
                          ),
                        ),
                      );
                    },
                  ),
                _SheetActionTile(
                  icon: CupertinoIcons.folder_badge_plus,
                  iconColor: AppleMusicColors.overrideAccent,
                  title: 'Подменить файлом с iPhone',
                  subtitle: 'MP3, M4A, FLAC, WAV или AAC из «Файлов»',
                  onTap: () async {
                    final picked =
                        await overrides.pickLocalFileForTrack(track);
                    if (!context.mounted) return;
                    if (picked != null && isCurrentTrack) {
                      await player.reloadCurrentTrack();
                    }
                    if (!context.mounted) return;
                    Navigator.pop(context);
                    if (picked != null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Подмена установлена: ${picked.label}',
                          ),
                        ),
                      );
                    }
                  },
                ),
                _SheetActionTile(
                  icon: CupertinoIcons.link,
                  iconColor: AppleMusicColors.textPrimary,
                  title: 'Подменить по прямой ссылке (URL)',
                  subtitle: 'Своя ссылка на старую версию аудиофайла',
                  onTap: () async {
                    final url = await _promptInputDialog(
                      context,
                      title: 'Прямая ссылка на аудио',
                      hint: 'https://example.com/original-track.mp3',
                      initialValue: existing?.value ?? '',
                    );
                    if (url != null && url.trim().isNotEmpty) {
                      await overrides.setRemoteUrlOverride(track, url);
                      if (isCurrentTrack) {
                        await player.reloadCurrentTrack();
                      }
                      if (context.mounted) Navigator.pop(context);
                    }
                  },
                ),
                _SheetActionTile(
                  icon: CupertinoIcons.arrow_swap,
                  iconColor: AppleMusicColors.textPrimary,
                  title: 'Подменить на другой Track ID Яндекса',
                  subtitle: 'Если старый оригинал остался под другим ID',
                  onTap: () async {
                    final altId = await _promptInputDialog(
                      context,
                      title: 'Альтернативный Track ID',
                      hint: 'Например: 12345678',
                      initialValue: existing?.value ?? '',
                      keyboardType: TextInputType.number,
                    );
                    if (altId != null && altId.trim().isNotEmpty) {
                      await overrides.setAlternateTrackIdOverride(track, altId);
                      if (isCurrentTrack) {
                        await player.reloadCurrentTrack();
                      }
                      if (context.mounted) Navigator.pop(context);
                    }
                  },
                ),
                if (existing != null) ...[
                  const Divider(height: 1),
                  _SheetActionTile(
                    icon: existing.enabled
                        ? CupertinoIcons.pause_circle
                        : CupertinoIcons.checkmark_circle,
                    iconColor: AppleMusicColors.overrideAccent,
                    title: existing.enabled
                        ? 'Временно отключить подмену'
                        : 'Включить подмену (${existing.label})',
                    onTap: () async {
                      await overrides.toggleOverrideEnabled(
                        track.id,
                        !existing.enabled,
                      );
                      if (isCurrentTrack) {
                        await player.reloadCurrentTrack();
                      }
                      if (context.mounted) Navigator.pop(context);
                    },
                  ),
                  _SheetActionTile(
                    icon: CupertinoIcons.trash,
                    iconColor: AppleMusicColors.accent,
                    title: 'Удалить подмену',
                    onTap: () async {
                      await overrides.removeOverride(track.id);
                      if (isCurrentTrack) {
                        await player.reloadCurrentTrack();
                      }
                      if (context.mounted) Navigator.pop(context);
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<String?> _promptInputDialog(
    BuildContext context, {
    required String title,
    required String hint,
    String initialValue = '',
    TextInputType keyboardType = TextInputType.url,
  }) {
    final controller = TextEditingController(text: initialValue);
    return showCupertinoDialog<String>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: Text(title),
        content: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: CupertinoTextField(
            controller: controller,
            placeholder: hint,
            keyboardType: keyboardType,
            style: const TextStyle(color: Colors.white),
            placeholderStyle: const TextStyle(
              color: AppleMusicColors.textSecondary,
            ),
            decoration: BoxDecoration(
              color: AppleMusicColors.surfaceElevated,
              borderRadius: BorderRadius.circular(8),
            ),
            padding: const EdgeInsets.all(10),
          ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Отмена'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
  }
}

class _SheetActionTile extends StatelessWidget {
  const _SheetActionTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Icon(icon, color: iconColor, size: 22),
      title: Text(
        title,
        style: const TextStyle(
          fontSize: 15.5,
          fontWeight: FontWeight.w500,
          color: AppleMusicColors.textPrimary,
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle!,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppleMusicColors.textSecondary,
              ),
            )
          : null,
      onTap: onTap,
    );
  }
}
