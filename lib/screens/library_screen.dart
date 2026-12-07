import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/album.dart';
import '../models/playlist.dart';
import '../models/track.dart';
import '../services/auth_controller.dart';
import '../services/download_service.dart';
import '../services/player_controller.dart';
import '../services/yandex_music_api.dart';
import '../theme/apple_music_theme.dart';
import '../widgets/album_grid.dart';
import '../widgets/artwork_image.dart';
import '../widgets/track_tile.dart';
import 'playlist_detail_screen.dart';
import 'settings_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  int _segment = 0;
  bool _loading = true;
  String? _error;
  List<Track> _likedTracks = const [];
  List<Album> _likedAlbums = const [];
  List<UserPlaylist> _playlists = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadLibrary());
  }

  Future<void> _loadLibrary() async {
    final uid = context.read<AuthController>().account?.uid;
    if (uid == null) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final api = context.read<YandexMusicApi>();
      final results = await Future.wait<dynamic>([
        api.getLikedTracks(uid),
        api.getLikedAlbums(uid),
        api.getUserPlaylists(uid),
      ]);
      if (!mounted) return;
      setState(() {
        _likedTracks = results[0] as List<Track>;
        _likedAlbums = results[1] as List<Album>;
        _playlists = results[2] as List<UserPlaylist>;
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

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    final downloads = context.watch<DownloadService>();
    final offlineTracks = downloads.downloadedTracks;

    return RefreshIndicator(
      color: AppleMusicColors.accent,
      backgroundColor: AppleMusicColors.surfaceElevated,
      onRefresh: _loadLibrary,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverAppBar(
            pinned: true,
            backgroundColor: AppleMusicColors.background.withValues(alpha: 0.9),
            title: const Text(
              'Медиатека',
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
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: CupertinoSlidingSegmentedControl<int>(
                groupValue: _segment,
                backgroundColor: AppleMusicColors.surface,
                thumbColor: AppleMusicColors.surfaceElevated,
                children: const {
                  0: Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Любимые',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  1: Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Альбомы',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  2: Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Плейлисты',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  3: Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Офлайн',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                },
                onValueChanged: (value) {
                  if (value != null) setState(() => _segment = value);
                },
              ),
            ),
          ),
          if (_segment == 3) ...[
            if (offlineTracks.isEmpty)
              const SliverFillRemaining(
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 32),
                    child: Text(
                      'Нет скачанных треков.\nНажмите «Скачать» в меню трека или «Скачать все» в «Любимых».',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppleMusicColors.textSecondary),
                    ),
                  ),
                ),
              )
            else ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: _ActionPillButton(
                          icon: CupertinoIcons.play_fill,
                          label: 'Слушать',
                          onTap: () => player.playTracks(offlineTracks),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _ActionPillButton(
                          icon: CupertinoIcons.shuffle,
                          label: 'Перемешать',
                          onTap: () => player.playTracks(
                            offlineTracks,
                            shuffle: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverList.builder(
                itemCount: offlineTracks.length,
                itemBuilder: (context, index) {
                  final track = offlineTracks[index];
                  return TrackTile(
                    track: track,
                    onTap: () => player.playTracks(
                      offlineTracks,
                      initialIndex: index,
                    ),
                  );
                },
              ),
            ],
          ]
          else if (_loading)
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
                      onPressed: _loadLibrary,
                      child: const Text('Повторить'),
                    ),
                  ],
                ),
              ),
            )
          else if (_segment == 0) ...[
            if (_likedTracks.isEmpty)
              const SliverFillRemaining(
                child: Center(
                  child: Text(
                    'Пока нет лайкнутых треков',
                    style: TextStyle(color: AppleMusicColors.textSecondary),
                  ),
                ),
              )
            else ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _ActionPillButton(
                              icon: CupertinoIcons.play_fill,
                              label: 'Слушать',
                              onTap: () => player.playTracks(_likedTracks),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _ActionPillButton(
                              icon: CupertinoIcons.shuffle,
                              label: 'Перемешать',
                              onTap: () => player.playTracks(
                                _likedTracks,
                                shuffle: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (downloads.isBatchDownloading)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: AppleMusicColors.surface,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const CupertinoActivityIndicator(radius: 9),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Скачано ${downloads.batchCompleted} из ${downloads.batchTotal}',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppleMusicColors.textPrimary,
                                  ),
                                ),
                              ),
                              CupertinoButton(
                                padding: EdgeInsets.zero,
                                minimumSize: Size.zero,
                                onPressed: downloads.cancelBatchDownload,
                                child: const Text(
                                  'Отмена',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppleMusicColors.accent,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        SizedBox(
                          width: double.infinity,
                          child: _ActionPillButton(
                            icon: CupertinoIcons.arrow_down_circle,
                            label: 'Скачать все',
                            onTap: () => downloads.downloadAll(_likedTracks),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final track = _likedTracks[index];
                    return TrackTile(
                      track: track,
                      onTap: () => player.playTracks(
                        _likedTracks,
                        initialIndex: index,
                      ),
                      showDivider: index != _likedTracks.length - 1,
                    );
                  },
                  childCount: _likedTracks.length,
                ),
              ),
            ],
          ] else if (_segment == 1) ...[
            if (_likedAlbums.isEmpty)
              const SliverFillRemaining(
                child: Center(
                  child: Text(
                    'Нет сохранённых альбомов',
                    style: TextStyle(color: AppleMusicColors.textSecondary),
                  ),
                ),
              )
            else
              AlbumGrid(albums: _likedAlbums),
          ] else ...[
            if (_playlists.isEmpty)
              const SliverFillRemaining(
                child: Center(
                  child: Text(
                    'Плейлисты не найдены',
                    style: TextStyle(color: AppleMusicColors.textSecondary),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 14,
                    childAspectRatio: 0.78,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final playlist = _playlists[index];
                      return GestureDetector(
                        onTap: () {
                          Navigator.of(context).push(
                            CupertinoPageRoute<void>(
                              builder: (_) =>
                                  PlaylistDetailScreen(playlist: playlist),
                            ),
                          );
                        },
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: LayoutBuilder(
                                builder: (_, constraints) => ArtworkImage(
                                  url: playlist.coverUrl(size: 400),
                                  size: constraints.maxWidth,
                                  borderRadius: 14,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              playlist.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: AppleMusicColors.textPrimary,
                              ),
                            ),
                            Text(
                              '${playlist.trackCount} треков',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppleMusicColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                    childCount: _playlists.length,
                  ),
                ),
              ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 150)),
        ],
      ),
    );
  }
}

class _ActionPillButton extends StatelessWidget {
  const _ActionPillButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: FilledButton.icon(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: AppleMusicColors.surface,
          foregroundColor: AppleMusicColors.accent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        icon: Icon(icon, size: 18),
        label: Text(
          label,
          style: const TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
