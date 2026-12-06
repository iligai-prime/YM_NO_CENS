import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/album.dart';
import '../models/track.dart';
import '../services/player_controller.dart';
import '../services/yandex_music_api.dart';
import '../theme/apple_music_theme.dart';
import '../widgets/album_grid.dart';
import '../widgets/track_tile.dart';
import 'settings_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _queryController = TextEditingController();
  Timer? _debounce;
  int _segment = 0;
  bool _loading = false;
  String? _error;
  List<Track> _tracks = const [];
  List<Album> _albums = const [];

  @override
  void dispose() {
    _debounce?.cancel();
    _queryController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      _performSearch(value);
    });
  }

  Future<void> _performSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _tracks = const [];
        _albums = const [];
        _loading = false;
        _error = null;
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final api = context.read<YandexMusicApi>();
      final result = await api.searchAll(trimmed);
      if (!mounted) return;
      setState(() {
        _tracks = result.tracks;
        _albums = result.albums;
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

    return CustomScrollView(
      slivers: [
        SliverAppBar(
          pinned: true,
          backgroundColor: AppleMusicColors.background.withValues(alpha: 0.9),
          title: const Text(
            'Поиск',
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
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                color: AppleMusicColors.surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: TextField(
                controller: _queryController,
                onChanged: _onQueryChanged,
                onSubmitted: _performSearch,
                style: const TextStyle(
                  color: AppleMusicColors.textPrimary,
                  fontSize: 16,
                ),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  border: InputBorder.none,
                  prefixIcon: const Icon(
                    CupertinoIcons.search,
                    color: AppleMusicColors.textSecondary,
                    size: 20,
                  ),
                  suffixIcon: _queryController.text.isNotEmpty
                      ? IconButton(
                          onPressed: () {
                            _queryController.clear();
                            _performSearch('');
                          },
                          icon: const Icon(
                            CupertinoIcons.clear_circled_solid,
                            color: AppleMusicColors.textSecondary,
                            size: 18,
                          ),
                        )
                      : null,
                  hintText: 'Треки, артисты, альбомы',
                  hintStyle: const TextStyle(
                    color: AppleMusicColors.textSecondary,
                    fontSize: 15.5,
                  ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ),
        ),
        if (_queryController.text.trim().isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: CupertinoSlidingSegmentedControl<int>(
                groupValue: _segment,
                backgroundColor: AppleMusicColors.surface,
                thumbColor: AppleMusicColors.surfaceElevated,
                children: const {
                  0: Padding(
                    padding: EdgeInsets.symmetric(vertical: 7),
                    child: Text(
                      'Треки',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  1: Padding(
                    padding: EdgeInsets.symmetric(vertical: 7),
                    child: Text(
                      'Альбомы',
                      style: TextStyle(
                        fontSize: 13.5,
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
        if (_loading)
          const SliverFillRemaining(
            child: Center(child: CupertinoActivityIndicator(radius: 14)),
          )
        else if (_error != null)
          SliverFillRemaining(
            child: Center(
              child: Text(
                _error!,
                style: const TextStyle(color: AppleMusicColors.textSecondary),
              ),
            ),
          )
        else if (_queryController.text.trim().isEmpty)
          const SliverFillRemaining(
            child: Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  'Найди любой трек или альбом, чтобы послушать или подменить трек на оригинальную версию',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppleMusicColors.textSecondary,
                    fontSize: 15,
                    height: 1.4,
                  ),
                ),
              ),
            ),
          )
        else if (_segment == 0) ...[
          if (_tracks.isEmpty)
            const SliverFillRemaining(
              child: Center(
                child: Text(
                  'Треки не найдены',
                  style: TextStyle(color: AppleMusicColors.textSecondary),
                ),
              ),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final track = _tracks[index];
                  return TrackTile(
                    track: track,
                    onTap: () => player.playTracks(
                      _tracks,
                      initialIndex: index,
                    ),
                    showDivider: index != _tracks.length - 1,
                  );
                },
                childCount: _tracks.length,
              ),
            ),
        ] else ...[
          if (_albums.isEmpty)
            const SliverFillRemaining(
              child: Center(
                child: Text(
                  'Альбомы не найдены',
                  style: TextStyle(color: AppleMusicColors.textSecondary),
                ),
              ),
            )
          else
            AlbumGrid(albums: _albums),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 150)),
      ],
    );
  }
}
