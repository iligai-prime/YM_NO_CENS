import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/track.dart';
import '../services/override_service.dart';
import '../services/player_controller.dart';
import '../services/yandex_music_api.dart';
import '../theme/apple_music_theme.dart';
import '../widgets/track_tile.dart';

/// Lets the user browse, search, and play all 1,500+ tracks inside the loaded
/// FckCensorData catalog directly from Settings.
class CatalogBrowserScreen extends StatefulWidget {
  const CatalogBrowserScreen({super.key});

  @override
  State<CatalogBrowserScreen> createState() => _CatalogBrowserScreenState();
}

class _CatalogBrowserScreenState extends State<CatalogBrowserScreen> {
  final TextEditingController _filterController = TextEditingController();
  bool _loading = true;
  String? _error;
  List<Track> _allCatalogTracks = const [];
  String _filter = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadCatalogTracks());
  }

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  Future<void> _loadCatalogTracks() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final api = context.read<YandexMusicApi>();
      final overrides = context.read<OverrideService>();
      final ids = overrides.allCatalogTrackIds;

      final fetched = await api.getTracksByIds(ids);
      final byId = {for (final t in fetched) t.id: t};

      final complete = <Track>[];
      for (final id in ids) {
        final found = byId[id];
        if (found != null) {
          complete.add(overrides.applyTrackMetadata(found));
        } else {
          final placeholder = overrides.applyTrackMetadata(
            Track(
              id: id,
              title: 'Трек $id',
              artists: const [],
              durationMs: 0,
            ),
          );
          if (placeholder.title != 'Трек $id') {
            complete.add(placeholder);
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _allCatalogTracks = complete;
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
    final q = _filter.trim().toLowerCase();
    final filtered = q.isEmpty
        ? _allCatalogTracks
        : _allCatalogTracks.where((t) {
            return t.displayTitle.toLowerCase().contains(q) ||
                t.artistNames.toLowerCase().contains(q) ||
                t.id.contains(q);
          }).toList(growable: false);

    return Scaffold(
      backgroundColor: AppleMusicColors.background,
      appBar: AppBar(
        title: Text(
          'База FckCensorData (${_allCatalogTracks.length})',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
            child: Container(
              height: 42,
              decoration: BoxDecoration(
                color: AppleMusicColors.surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: TextField(
                controller: _filterController,
                onChanged: (v) => setState(() => _filter = v),
                style: const TextStyle(
                  color: AppleMusicColors.textPrimary,
                  fontSize: 15,
                ),
                decoration: InputDecoration(
                  border: InputBorder.none,
                  prefixIcon: const Icon(
                    CupertinoIcons.search,
                    color: AppleMusicColors.textSecondary,
                    size: 19,
                  ),
                  suffixIcon: _filter.isNotEmpty
                      ? IconButton(
                          onPressed: () {
                            _filterController.clear();
                            setState(() => _filter = '');
                          },
                          icon: const Icon(
                            CupertinoIcons.clear_circled_solid,
                            color: AppleMusicColors.textSecondary,
                            size: 18,
                          ),
                        )
                      : null,
                  hintText: 'Фильтр по названию, артисту или ID',
                  hintStyle: const TextStyle(
                    color: AppleMusicColors.textSecondary,
                    fontSize: 14.5,
                  ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 9),
                ),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CupertinoActivityIndicator(radius: 14),
                        SizedBox(height: 12),
                        Text(
                          'Загружаем все треки из базы замен...',
                          style: TextStyle(
                            color: AppleMusicColors.textSecondary,
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                    ),
                  )
                : _error != null
                    ? Center(
                        child: Text(
                          _error!,
                          style: const TextStyle(
                            color: AppleMusicColors.textSecondary,
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final track = filtered[index];
                          return TrackTile(
                            track: track,
                            onTap: () => player.playTracks(
                              filtered,
                              initialIndex: index,
                            ),
                            showDivider: index != filtered.length - 1,
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
