import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/album.dart';
import '../models/artist.dart';
import '../models/track.dart';
import '../models/track_override.dart';
import '../services/override_service.dart';
import '../services/player_controller.dart';
import '../services/yandex_music_api.dart';
import '../theme/apple_music_theme.dart';
import '../widgets/album_grid.dart';
import '../widgets/artwork_image.dart';
import '../widgets/track_tile.dart';

class ArtistDetailScreen extends StatefulWidget {
  const ArtistDetailScreen({
    super.key,
    required this.artistId,
    this.initialName,
    this.initialCoverUrl,
  });

  final String artistId;
  final String? initialName;
  final String? initialCoverUrl;

  @override
  State<ArtistDetailScreen> createState() => _ArtistDetailScreenState();
}

class _ArtistDetailScreenState extends State<ArtistDetailScreen> {
  int _segment = 0;
  bool _loading = true;
  String? _error;
  Artist? _artist;
  List<Track> _tracks = const [];
  List<Album> _albums = const [];

  @override
  void initState() {
    super.initState();
    _loadArtist();
  }

  Future<void> _loadArtist() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final api = context.read<YandexMusicApi>();
      final overrides = context.read<OverrideService>();

      final details = await api.getArtistDetails(widget.artistId);
      final tracks = List<Track>.from(details.tracks);
      final albums = List<Album>.from(details.albums);

      final insertions = overrides.getArtistInsertions(widget.artistId);
      if (insertions != null) {
        await _injectTrackInsertions(api, tracks, insertions.tracks);
        await _injectAlbumInsertions(api, albums, insertions.albums);
      }

      if (!mounted) return;
      setState(() {
        _artist = details.artist;
        _tracks = tracks;
        _albums = albums;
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

  Future<void> _injectTrackInsertions(
    YandexMusicApi api,
    List<Track> tracks,
    List<ArtistInsertionEntry> entries,
  ) async {
    if (entries.isEmpty) return;
    final presentIds = tracks.map((t) => t.id).toSet();
    final idsToFetch = entries
        .map((e) => e.releaseId.split(':').first)
        .where((id) => !presentIds.contains(id))
        .toList();
    if (idsToFetch.isEmpty) return;

    try {
      final fetched = await api.getTracksByIds(idsToFetch);
      final fetchedById = {for (final t in fetched) t.id: t};
      for (final entry in entries) {
        final baseId = entry.releaseId.split(':').first;
        if (presentIds.contains(baseId)) continue;
        final track = fetchedById[baseId];
        if (track != null) {
          _insertAtFckIndex(tracks, track, entry.index);
          presentIds.add(baseId);
        }
      }
    } catch (_) {}
  }

  Future<void> _injectAlbumInsertions(
    YandexMusicApi api,
    List<Album> albums,
    List<ArtistInsertionEntry> entries,
  ) async {
    if (entries.isEmpty) return;
    final presentIds = albums.map((a) => a.id).toSet();
    final idsToFetch = entries
        .map((e) => e.releaseId)
        .where((id) => !presentIds.contains(id))
        .toList();
    if (idsToFetch.isEmpty) return;

    try {
      final fetched = await api.getAlbumsByIds(idsToFetch);
      final fetchedById = {for (final a in fetched) a.id: a};
      for (final entry in entries) {
        if (presentIds.contains(entry.releaseId)) continue;
        final album = fetchedById[entry.releaseId];
        if (album != null) {
          _insertAtFckIndex(albums, album, entry.index);
          presentIds.add(entry.releaseId);
        }
      }
    } catch (_) {}
  }

  void _insertAtFckIndex<T>(List<T> list, T item, int? rawIndex) {
    if (rawIndex == null) {
      list.insert(0, item);
      return;
    }
    if (rawIndex < 0) {
      final target = (list.length + 1 + rawIndex).clamp(0, list.length);
      list.insert(target, item);
    } else {
      final target = rawIndex.clamp(0, list.length);
      list.insert(target, item);
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    final overrides = context.watch<OverrideService>();

    final displayArtist =
        _artist != null ? overrides.applyArtistMetadata(_artist!) : null;
    final name = displayArtist?.name ?? widget.initialName ?? 'Исполнитель';
    final coverUrl =
        displayArtist?.coverUrl(size: 600) ?? widget.initialCoverUrl;

    return Scaffold(
      backgroundColor: AppleMusicColors.background,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            backgroundColor: AppleMusicColors.background.withValues(alpha: 0.9),
            title: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: Column(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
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
                      size: 176,
                      borderRadius: 88,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    name,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      color: AppleMusicColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 46,
                          child: FilledButton.icon(
                            onPressed: _tracks.isEmpty
                                ? null
                                : () => player.playTracks(_tracks),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppleMusicColors.surface,
                              foregroundColor: AppleMusicColors.accent,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: const Icon(CupertinoIcons.play_fill, size: 18),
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
                            onPressed: _tracks.isEmpty
                                ? null
                                : () => player.playTracks(
                                      _tracks,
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
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: CupertinoSlidingSegmentedControl<int>(
                      groupValue: _segment,
                      backgroundColor: AppleMusicColors.surface,
                      thumbColor: AppleMusicColors.surfaceElevated,
                      children: {
                        0: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Text(
                            'Треки (${_tracks.length})',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        1: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Text(
                            'Альбомы (${_albums.length})',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      },
                      onValueChanged: (v) {
                        if (v != null) setState(() => _segment = v);
                      },
                    ),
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
                child: Text(
                  _error!,
                  style: const TextStyle(color: AppleMusicColors.textSecondary),
                ),
              ),
            )
          else if (_segment == 0)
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
            )
          else
            AlbumGrid(albums: _albums),
          const SliverToBoxAdapter(child: SizedBox(height: 100)),
        ],
      ),
    );
  }
}
