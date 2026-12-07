import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/auth_controller.dart';
import '../services/override_service.dart';
import '../services/player_controller.dart';
import '../theme/apple_music_theme.dart';
import 'catalog_browser_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _catalogUrlController;

  @override
  void initState() {
    super.initState();
    final overrides = context.read<OverrideService>();
    _catalogUrlController =
        TextEditingController(text: overrides.remoteCatalogUrl);
  }

  @override
  void dispose() {
    _catalogUrlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final overrides = context.watch<OverrideService>();
    final player = context.read<PlayerController>();
    final account = auth.account;
    final manualList = overrides.allManualOverrides;

    return Scaffold(
      backgroundColor: AppleMusicColors.background,
      appBar: AppBar(
        title: const Text(
          'Настройки',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
        children: [
          _SectionCard(
            title: 'АККАУНТ',
            children: [
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppleMusicColors.accent,
                  child: Icon(CupertinoIcons.person_fill, color: Colors.white),
                ),
                title: Text(
                  account?.displayName ?? 'Аккаунт',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppleMusicColors.textPrimary,
                  ),
                ),
                subtitle: Text(
                  '${account?.login ?? ''} • ${account?.hasPlus == true ? "Плюс активен" : "Без Плюса"}',
                  style: const TextStyle(
                    color: AppleMusicColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                title: const Text(
                  'Выйти из аккаунта',
                  style: TextStyle(
                    color: AppleMusicColors.accent,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                onTap: () async {
                  await auth.signOut();
                  if (context.mounted) {
                    Navigator.of(context).popUntil((route) => route.isFirst);
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 20),
          _SectionCard(
            title: 'СТАРЫЕ ВЕРСИИ / ПОДМЕНА ТРЕКОВ',
            children: [
              SwitchListTile.adaptive(
                activeTrackColor: AppleMusicColors.overrideAccent,
                title: const Text(
                  'Использовать подмены версий',
                  style: TextStyle(
                    color: AppleMusicColors.textPrimary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                subtitle: const Text(
                  'Воспроизводит выбранные локальные файлы или ссылки вместо перезалитых версий',
                  style: TextStyle(
                    color: AppleMusicColors.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
                value: overrides.masterEnabled,
                onChanged: (val) async {
                  await overrides.toggleMasterEnabled(val);
                  await player.reloadCurrentTrack();
                },
              ),
              const Divider(height: 1),
              SwitchListTile.adaptive(
                activeTrackColor: AppleMusicColors.overrideAccent,
                title: const Text(
                  'Внешний каталог (URL / JSON)',
                  style: TextStyle(
                    color: AppleMusicColors.textPrimary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                subtitle: const Text(
                  'JSON-словарь {"trackId": "https://..."} или шаблон https://.../tracks/{trackId}.mp3',
                  style: TextStyle(
                    color: AppleMusicColors.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
                value: overrides.remoteCatalogEnabled,
                onChanged: (val) async {
                  await overrides.updateRemoteCatalog(
                    enabled: val,
                    url: _catalogUrlController.text,
                  );
                },
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _catalogUrlController,
                      style: const TextStyle(
                        color: AppleMusicColors.textPrimary,
                        fontSize: 14,
                      ),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: AppleMusicColors.surfaceElevated,
                        hintText: 'https://.../overrides.json',
                        hintStyle: const TextStyle(
                          color: AppleMusicColors.textSecondary,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton(
                            onPressed: overrides.isRefreshingCatalog
                                ? null
                                : () async {
                                    await overrides.updateRemoteCatalog(
                                      enabled: overrides.remoteCatalogEnabled,
                                      url: _catalogUrlController.text,
                                    );
                                  },
                            style: FilledButton.styleFrom(
                              backgroundColor: AppleMusicColors.surfaceElevated,
                              foregroundColor: AppleMusicColors.textPrimary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: overrides.isRefreshingCatalog
                                ? const CupertinoActivityIndicator()
                                : const Text('Обновить'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: overrides.isRefreshingCatalog
                              ? null
                              : () async {
                                  _catalogUrlController.text =
                                      OverrideService.defaultCatalogUrl;
                                  await overrides.resetCatalogToDefault();
                                },
                          style: FilledButton.styleFrom(
                            backgroundColor: AppleMusicColors.surfaceElevated,
                            foregroundColor: AppleMusicColors.overrideAccent,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text('FckCensorData'),
                        ),
                      ],
                    ),
                    if (overrides.catalogStatusError != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        overrides.catalogStatusError!,
                        style: const TextStyle(
                          color: AppleMusicColors.accent,
                          fontSize: 12.5,
                        ),
                      ),
                    ] else if (overrides.remoteCatalogEnabled &&
                        (overrides.catalogEntryCount > 0 ||
                            overrides.catalogMetaTrackCount > 0 ||
                            overrides.catalogAlbumCount > 0)) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Аудио: ${overrides.catalogEntryCount} • Метаданные: ${overrides.catalogMetaTrackCount} • Альбомы: ${overrides.catalogAlbumCount}',
                        style: const TextStyle(
                          color: AppleMusicColors.overrideAccent,
                          fontSize: 12.5,
                        ),
                      ),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            CupertinoPageRoute<void>(
                              builder: (_) => const CatalogBrowserScreen(),
                            ),
                          );
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: AppleMusicColors.overrideAccent
                              .withValues(alpha: 0.16),
                          foregroundColor: AppleMusicColors.overrideAccent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(CupertinoIcons.music_note_list, size: 18),
                        label: Text(
                          'Открыть всю базу замен (${overrides.allCatalogTrackIds.length})',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _SectionCard(
            title: 'МОИ ПОДМЕНЫ (${manualList.length})',
            children: [
              if (manualList.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Пока нет подменённых треков.\nНажми «•••» на любом треке, чтобы привязать локальный файл или ссылку на старую версию.',
                    style: TextStyle(
                      color: AppleMusicColors.textSecondary,
                      fontSize: 13.5,
                      height: 1.4,
                    ),
                  ),
                )
              else
                ...List.generate(manualList.length, (index) {
                  final item = manualList[index];
                  return Column(
                    children: [
                      ListTile(
                        title: Text(
                          item.trackTitle ?? 'Track ${item.trackId}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppleMusicColors.textPrimary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        subtitle: Text(
                          '${item.trackArtist ?? "ID ${item.trackId}"} • ${item.label}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppleMusicColors.textSecondary,
                            fontSize: 12.5,
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CupertinoSwitch(
                              activeTrackColor: AppleMusicColors.overrideAccent,
                              value: item.enabled,
                              onChanged: (val) =>
                                  overrides.toggleOverrideEnabled(
                                item.trackId,
                                val,
                              ),
                            ),
                            IconButton(
                              onPressed: () =>
                                  overrides.removeOverride(item.trackId),
                              icon: const Icon(
                                CupertinoIcons.trash,
                                color: AppleMusicColors.accent,
                                size: 20,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (index != manualList.length - 1)
                        const Divider(height: 1),
                    ],
                  );
                }),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 12, bottom: 8),
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.5,
              color: AppleMusicColors.textSecondary,
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: AppleMusicColors.surface,
            borderRadius: BorderRadius.circular(16),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(children: children),
        ),
      ],
    );
  }
}
