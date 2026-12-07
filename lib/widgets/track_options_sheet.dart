import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/playlist.dart';
import '../models/track.dart';
import '../screens/album_detail_screen.dart';
import '../screens/artist_detail_screen.dart';
import '../services/auth_controller.dart';
import '../services/download_service.dart';
import '../services/override_service.dart';
import '../services/player_controller.dart';
import '../services/yandex_music_api.dart';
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
    final downloads = context.watch<DownloadService>();
    final existing = overrides.getManualOverride(track.id);
    final existingMeta = overrides.getManualTrackMeta(track.id);
    final isLiked = player.isLiked(track.id);
    final isCurrentTrack = player.currentTrack?.id == track.id;
    final isDownloaded = downloads.isDownloaded(track.id);
    final isDownloading = downloads.isDownloading(track.id);

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: Container(
          color: AppleMusicColors.surface.withValues(alpha: 0.94),
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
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
                                Clipboard.setData(
                                  ClipboardData(text: track.id),
                                );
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
                  const SizedBox(height: 14),
                  const Divider(height: 1),
                  _SheetActionTile(
                    icon: isLiked
                        ? CupertinoIcons.heart_fill
                        : CupertinoIcons.heart,
                    iconColor: isLiked
                        ? AppleMusicColors.accent
                        : AppleMusicColors.textPrimary,
                    title:
                        isLiked ? 'Убрать из «Мне нравится»' : 'Мне нравится',
                    onTap: () {
                      player.toggleLike(track);
                      Navigator.pop(context);
                    },
                  ),
                  _SheetActionTile(
                    icon: CupertinoIcons.text_insert,
                    iconColor: AppleMusicColors.textPrimary,
                    title: 'Играть следующим',
                    subtitle: 'Поставить сразу после текущего трека',
                    onTap: () {
                      final messenger = ScaffoldMessenger.maybeOf(context);
                      Navigator.pop(context);
                      player.playNext(track);
                      messenger?.showSnackBar(
                        SnackBar(
                          content: Text('«${track.displayTitle}» заиграет следующим'),
                          backgroundColor: AppleMusicColors.surfaceElevated,
                        ),
                      );
                    },
                  ),
                  _SheetActionTile(
                    icon: CupertinoIcons.text_append,
                    iconColor: AppleMusicColors.textPrimary,
                    title: 'Добавить в очередь',
                    subtitle: 'В конец текущей очереди воспроизведения',
                    onTap: () {
                      final messenger = ScaffoldMessenger.maybeOf(context);
                      Navigator.pop(context);
                      player.addToQueue(track);
                      messenger?.showSnackBar(
                        SnackBar(
                          content: Text('«${track.displayTitle}» добавлен в очередь'),
                          backgroundColor: AppleMusicColors.surfaceElevated,
                        ),
                      );
                    },
                  ),
                  _SheetActionTile(
                    icon: isDownloaded
                        ? CupertinoIcons.checkmark_circle_fill
                        : CupertinoIcons.arrow_down_circle,
                    iconColor: isDownloaded
                        ? const Color(0xFF30D158)
                        : AppleMusicColors.textPrimary,
                    title: isDownloading
                        ? 'Скачивается...'
                        : (isDownloaded
                              ? 'Удалить из скачанных'
                              : 'Скачать трек'),
                    subtitle: isDownloading
                        ? 'Сохранение для офлайна'
                        : (isDownloaded
                              ? 'Трек сохранён офлайн'
                              : 'Сохранить для прослушивания офлайн'),
                    onTap: () {
                      if (isDownloading) {
                        Navigator.pop(context);
                        return;
                      }
                      if (isDownloaded) {
                        downloads.removeDownload(track.id);
                        Navigator.pop(context);
                        return;
                      }
                      final messenger = ScaffoldMessenger.maybeOf(context);
                      Navigator.pop(context);
                      downloads.downloadTrack(track).catchError((Object e) {
                        messenger?.showSnackBar(
                          SnackBar(
                            content: Text('Не удалось скачать: $e'),
                            backgroundColor: AppleMusicColors.surfaceElevated,
                          ),
                        );
                        return false;
                      });
                    },
                  ),
                  _SheetActionTile(
                    icon: CupertinoIcons.text_badge_plus,
                    iconColor: AppleMusicColors.textPrimary,
                    title: 'Добавить в плейлист',
                    subtitle: 'Выбрать плейлист или создать новый',
                    onTap: () {
                      final navigator = Navigator.of(context);
                      final api = context.read<YandexMusicApi>();
                      final auth = context.read<AuthController>();
                      final messenger = ScaffoldMessenger.maybeOf(context);
                      navigator.pop();
                      _showPlaylistPicker(
                        navigator.context,
                        track: track,
                        api: api,
                        auth: auth,
                        messenger: messenger,
                      );
                    },
                  ),
                  if (track.artistRefs.isNotEmpty)
                    _SheetActionTile(
                      icon: CupertinoIcons.person_crop_circle,
                      iconColor: AppleMusicColors.textPrimary,
                      title: 'Перейти к исполнителю',
                      subtitle: track.artistRefs.first.name,
                      onTap: () {
                        final firstArtist = track.artistRefs.first;
                        final navigator = Navigator.of(context);
                        navigator.pop();
                        navigator.push(
                          CupertinoPageRoute<void>(
                            builder: (_) => ArtistDetailScreen(
                              artistId: firstArtist.id,
                              initialName: firstArtist.name,
                            ),
                          ),
                        );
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
                  const Divider(height: 1),
                  _SheetActionTile(
                    icon: CupertinoIcons.folder_badge_plus,
                    iconColor: AppleMusicColors.overrideAccent,
                    title: 'Подменить аудиофайлом',
                    subtitle: 'MP3, M4A, FLAC, WAV или AAC с устройства',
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
                    subtitle: 'Своя ссылка на аудио без цензуры',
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
                    title: 'Подменить на другой Track ID',
                    subtitle: 'Из Яндекс Музыки или базы FckCensorData',
                    onTap: () async {
                      final altId = await _promptInputDialog(
                        context,
                        title: 'Альтернативный Track ID',
                        hint: 'Например: 29508026',
                        initialValue: existing?.value ?? '',
                        keyboardType: TextInputType.number,
                      );
                      if (altId != null && altId.trim().isNotEmpty) {
                        await overrides.setAlternateTrackIdOverride(
                          track,
                          altId,
                        );
                        if (isCurrentTrack) {
                          await player.reloadCurrentTrack();
                        }
                        if (context.mounted) Navigator.pop(context);
                      }
                    },
                  ),
                  _SheetActionTile(
                    icon: CupertinoIcons.pencil_outline,
                    iconColor: AppleMusicColors.textPrimary,
                    title: 'Подменить название / артиста / обложку',
                    subtitle: existingMeta != null
                        ? 'Метаданные изменены вручную'
                        : 'Спуф информации трека как в FckCensor',
                    onTap: () async {
                      await _promptMetadataSpoofDialog(
                        context,
                        overrides: overrides,
                        track: track,
                        existingMeta: existingMeta,
                      );
                      if (context.mounted) Navigator.pop(context);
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
                          ? 'Временно отключить аудиоподмену'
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
                      title: 'Удалить аудиоподмену',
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

  Future<void> _promptMetadataSpoofDialog(
    BuildContext context, {
    required OverrideService overrides,
    required Track track,
    required dynamic existingMeta,
  }) async {
    final titleCtrl =
        TextEditingController(text: existingMeta?.title as String? ?? '');
    final artistCtrl = TextEditingController(
      text: (existingMeta?.artists as List<String>?)?.join(', ') ?? '',
    );
    final coverCtrl =
        TextEditingController(text: existingMeta?.coverUri as String? ?? '');

    final saved = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: const Text('Спуф метаданных трека'),
        content: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(
            children: [
              CupertinoTextField(
                controller: titleCtrl,
                placeholder: 'Название (${track.title})',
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
              const SizedBox(height: 8),
              CupertinoTextField(
                controller: artistCtrl,
                placeholder: 'Исполнители (${track.artistNames})',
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
              const SizedBox(height: 8),
              CupertinoTextField(
                controller: coverCtrl,
                placeholder: 'URL обложки (необязательно)',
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
            ],
          ),
        ),
        actions: [
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () async {
              await overrides.setManualTrackMetadata(track.id);
              if (dialogContext.mounted) Navigator.pop(dialogContext, false);
            },
            child: const Text('Сбросить'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );

    if (saved == true) {
      await overrides.setManualTrackMetadata(
        track.id,
        title: titleCtrl.text,
        artistName: artistCtrl.text,
        coverUri: coverCtrl.text,
      );
    }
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

Future<void> _showPlaylistPicker(
  BuildContext context, {
  required Track track,
  required YandexMusicApi api,
  required AuthController auth,
  required ScaffoldMessengerState? messenger,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => _PlaylistPickerSheet(
      track: track,
      api: api,
      auth: auth,
      messenger: messenger,
    ),
  );
}

class _PlaylistPickerSheet extends StatefulWidget {
  const _PlaylistPickerSheet({
    required this.track,
    required this.api,
    required this.auth,
    required this.messenger,
  });

  final Track track;
  final YandexMusicApi api;
  final AuthController auth;
  final ScaffoldMessengerState? messenger;

  @override
  State<_PlaylistPickerSheet> createState() => _PlaylistPickerSheetState();
}

class _PlaylistPickerSheetState extends State<_PlaylistPickerSheet> {
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  List<UserPlaylist> _playlists = const [];

  @override
  void initState() {
    super.initState();
    _loadPlaylists();
  }

  Future<void> _loadPlaylists() async {
    final uid = widget.auth.account?.uid;
    if (uid == null) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Войдите в аккаунт Яндекс Музыки';
      });
      return;
    }
    try {
      final list = await widget.api.getUserPlaylists(uid);
      if (!mounted) return;
      setState(() {
        _playlists = list;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _addToPlaylist(UserPlaylist playlist) async {
    final uid = widget.auth.account?.uid;
    if (uid == null || _submitting) return;
    setState(() => _submitting = true);
    try {
      await widget.api.addTracksToPlaylist(
        uid,
        playlist.kind,
        [widget.track],
      );
      if (!mounted) return;
      Navigator.pop(context);
      widget.messenger?.showSnackBar(
        SnackBar(
          content: Text('Добавлено в «${playlist.title}»'),
          backgroundColor: AppleMusicColors.surfaceElevated,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = 'Не удалось добавить: $error';
      });
    }
  }

  Future<void> _createAndAdd() async {
    final uid = widget.auth.account?.uid;
    if (uid == null || _submitting) return;
    final ctrl = TextEditingController();
    final createdTitle = await showCupertinoDialog<String>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: const Text('Новый плейлист'),
        content: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: CupertinoTextField(
            controller: ctrl,
            autofocus: true,
            placeholder: 'Название плейлиста',
            style: const TextStyle(color: AppleMusicColors.textPrimary),
          ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Отмена'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () {
              final text = ctrl.text.trim();
              if (text.isNotEmpty) {
                Navigator.pop(dialogContext, text);
              }
            },
            child: const Text('Создать'),
          ),
        ],
      ),
    );
    if (createdTitle == null || createdTitle.isEmpty || !mounted) return;

    setState(() => _submitting = true);
    try {
      final playlist = await widget.api.createPlaylist(uid, createdTitle);
      await widget.api.addTracksToPlaylist(
        uid,
        playlist.kind,
        [widget.track],
      );
      if (!mounted) return;
      Navigator.pop(context);
      widget.messenger?.showSnackBar(
        SnackBar(
          content: Text('Добавлено в «${playlist.title}»'),
          backgroundColor: AppleMusicColors.surfaceElevated,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = 'Не удалось создать плейлист: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.72;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: Container(
          constraints: BoxConstraints(maxHeight: maxHeight),
          decoration: BoxDecoration(
            color: AppleMusicColors.surfaceElevated.withValues(alpha: 0.94),
            border: const Border(
              top: BorderSide(color: AppleMusicColors.separator),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Добавить в плейлист',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AppleMusicColors.textPrimary,
                          ),
                        ),
                      ),
                      if (_submitting)
                        const CupertinoActivityIndicator(radius: 10),
                    ],
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  leading: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppleMusicColors.accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      CupertinoIcons.plus,
                      color: AppleMusicColors.accent,
                    ),
                  ),
                  title: const Text(
                    'Новый плейлист',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: AppleMusicColors.accent,
                    ),
                  ),
                  onTap: _submitting ? null : _createAndAdd,
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 8,
                    ),
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        color: AppleMusicColors.accent,
                        fontSize: 13,
                      ),
                    ),
                  ),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: CupertinoActivityIndicator(radius: 14),
                  )
                else if (_playlists.isEmpty && _error == null)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Плейлистов пока нет',
                      style: TextStyle(color: AppleMusicColors.textSecondary),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: _playlists.length,
                      itemBuilder: (context, index) {
                        final playlist = _playlists[index];
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 2,
                          ),
                          leading: ArtworkImage(
                            url: playlist.coverUrl(size: 100),
                            size: 44,
                            borderRadius: 8,
                          ),
                          title: Text(
                            playlist.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w500,
                              color: AppleMusicColors.textPrimary,
                            ),
                          ),
                          subtitle: Text(
                            '${playlist.trackCount} треков',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppleMusicColors.textSecondary,
                            ),
                          ),
                          onTap: _submitting
                              ? null
                              : () => _addToPlaylist(playlist),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
