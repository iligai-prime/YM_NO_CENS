import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/album.dart';
import '../models/track.dart';
import '../services/auth_controller.dart';
import '../services/override_service.dart';
import '../services/player_controller.dart';
import '../services/yandex_music_api.dart';
import '../theme/apple_music_theme.dart';
import '../widgets/artwork_image.dart';
import '../widgets/track_options_sheet.dart';

class AlbumDetailScreen extends StatefulWidget {
  const AlbumDetailScreen({
    super.key,
    required this.albumId,
    this.initialAlbum,
    this.initialTitle,
    this.initialArtist,
    this.initialCoverUrl,
  });

  final String albumId;
  final Album? initialAlbum;
  final String? initialTitle;
  final String? initialArtist;
  final String? initialCoverUrl;

  @override
  State<AlbumDetailScreen> createState() => _AlbumDetailScreenState();
}

class _AlbumDetailScreenState extends State<AlbumDetailScreen> {
  bool _loading = true;
  String? _error;
  AlbumDetails? _details;
  bool _isSaved = false;
  bool _togglingLike = false;

  @override
  void initState() {
    super.initState();
    _loadAlbum();
  }

  Future<void> _loadAlbum() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final api = context.read<YandexMusicApi>();
      final uid = context.read<AuthController>().account?.uid;

      final detailsFuture = api.getAlbumWithTracks(widget.albumId);
      final likedIdsFuture =
          uid != null ? api.getLikedAlbumIds(uid) : Future.value(<String>{});

      final details = await detailsFuture;
      final likedIds = await likedIdsFuture;

      if (!mounted) return;
      setState(() {
        _details = details;
        _isSaved = likedIds.contains(widget.albumId);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _toggleSaveAlbum() async {
    final uid = context.read<AuthController>().account?.uid;
    if (uid == null || _togglingLike) return;

    final api = context.read<YandexMusicApi>();
    final prev = _isSaved;
    setState(() {
      _isSaved = !prev;
      _togglingLike = true;
    });

    try {
      if (prev) {
        await api.unlikeAlbum(uid, widget.albumId);
      } else {
        await api.likeAlbum(uid, widget.albumId);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isSaved = prev);
      }
    } finally {
      if (mounted) {
        setState(() => _togglingLike = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final overrides = context.watch<OverrideService>();

    final album = _details?.album ?? widget.initialAlbum;
    final title =
        album?.displayTitle ?? widget.initialTitle ?? 'Альбом';
    final artist = album?.artistNames ?? widget.initialArtist ?? '';
    final coverUrl =
        album?.coverUrl(size: 600) ?? widget.initialCoverUrl;
    final allTracks = _details?.allTracks ?? const <Track>[];

    final metaParts = <String>[
      if (album?.year != null) '${album!.year}',
      if (album?.genre != null && album!.genre!.isNotEmpty) album.genre!,
      if (allTracks.isNotEmpty)
        '${allTracks.length} треков'
      else if (album != null && album.trackCount > 0)
        '${album.trackCount} треков',
    ];

    return Scaffold(
      backgroundColor: AppleMusicColors.background,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            backgroundColor: AppleMusicColors.background.withValues(alpha: 0.9),
            title: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              IconButton(
                tooltip: _isSaved ? 'Убрать из альбомов' : 'Добавить в альбомы',
                onPressed: _toggleSaveAlbum,
                icon: Icon(
                  _isSaved
                      ? CupertinoIcons.heart_fill
                      : CupertinoIcons.heart,
                  color: _isSaved
                      ? AppleMusicColors.accent
                      : AppleMusicColors.textPrimary,
                ),
              ),
            ],
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: Column(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.6),
                          blurRadius: 28,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: ArtworkImage(
                      url: coverUrl,
                      size: 215,
                      borderRadius: 18,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: AppleMusicColors.textPrimary,
                    ),
                  ),
                  if (artist.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      artist,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w500,
                        color: AppleMusicColors.accent,
                      ),
                    ),
                  ],
                  if (metaParts.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      metaParts.join(' • '),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: AppleMusicColors.textSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 46,
                          child: FilledButton.icon(
                            onPressed: allTracks.isEmpty
                                ? null
                                : () => player.playTracks(allTracks),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppleMusicColors.surface,
                              foregroundColor: AppleMusicColors.accent,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: const Icon(
                              CupertinoIcons.play_fill,
                              size: 18,
                            ),
                            label: const Text(
                              'Слушать',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SizedBox(
                          height: 46,
                          child: FilledButton.icon(
                            onPressed: allTracks.isEmpty
                                ? null
                                : () => player.playTracks(
                                      allTracks,
                                      shuffle: true,
                                    ),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppleMusicColors.surface,
                              foregroundColor: AppleMusicColors.accent,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: const Icon(CupertinoIcons.shuffle, size: 18),
                            label: const Text(
                              'Перемешать',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (_loading)
            const SliverFillRemaining(
              child: Center(child: CupertinoActivityIndicator(radius: 14)),
            )
          else if (_error != null)
            SliverFillRemaining(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppleMusicColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    CupertinoButton(
                      onPressed: _loadAlbum,
                      child: const Text('Повторить'),
                    ),
                  ],
                ),
              ),
            )
          else
            SliverList(
              delegate: SliverChildListDelegate(
                _buildTrackRows(
                  context: context,
                  details: _details!,
                  allTracks: allTracks,
                  player: player,
                  overrides: overrides,
                  albumArtist: artist,
                ),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 80)),
        ],
      ),
    );
  }

  List<Widget> _buildTrackRows({
    required BuildContext context,
    required AlbumDetails details,
    required List<Track> allTracks,
    required PlayerController player,
    required OverrideService overrides,
    required String albumArtist,
  }) {
    final widgets = <Widget>[];
    final multiDisc = details.volumes.length > 1;
    var globalIndex = 0;

    for (var discIdx = 0; discIdx < details.volumes.length; discIdx++) {
      final discTracks = details.volumes[discIdx];
      if (multiDisc) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Text(
              'Диск ${discIdx + 1}',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppleMusicColors.textSecondary,
              ),
            ),
          ),
        );
      }

      for (var trackIdx = 0; trackIdx < discTracks.length; trackIdx++) {
        final track = discTracks[trackIdx];
        final playIndex = globalIndex;
        globalIndex++;

        final isCurrent = player.currentTrack?.id == track.id;
        final hasOverride = overrides.hasAnyAvailableOverride(track.id);
        final showArtist = track.artistNames != albumArtist;

        widgets.add(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: () => player.playTracks(
                  allTracks,
                  initialIndex: playIndex,
                ),
                onLongPress: () => showTrackOptionsSheet(
                  context,
                  track,
                  showGoToAlbum: false,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 11,
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 28,
                        child: isCurrent
                            ? Icon(
                                player.isPlaying
                                    ? CupertinoIcons.waveform
                                    : CupertinoIcons.play_fill,
                                color: AppleMusicColors.accent,
                                size: 17,
                              )
                            : Text(
                                '${trackIdx + 1}',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 15,
                                  color: AppleMusicColors.textSecondary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    track.displayTitle,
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
                                if (track.explicit) ...[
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
                              ],
                            ),
                            if (showArtist) ...[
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
                            ],
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => showTrackOptionsSheet(
                          context,
                          track,
                          showGoToAlbum: false,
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
              if (trackIdx != discTracks.length - 1)
                const Padding(
                  padding: EdgeInsets.only(left: 54, right: 16),
                  child: Divider(height: 0.5, thickness: 0.5),
                ),
            ],
          ),
        );
      }
    }
    return widgets;
  }
}
