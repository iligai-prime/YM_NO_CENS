import 'package:audio_service/audio_service.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'services/audio_handler.dart';
import 'services/auth_controller.dart';
import 'services/download_service.dart';
import 'services/override_service.dart';
import 'services/player_controller.dart';
import 'services/yandex_music_api.dart';
import 'theme/apple_music_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);

  final WaveAudioHandler audioHandler;
  if (kIsWeb) {
    audioHandler = WaveAudioHandler();
  } else {
    audioHandler = await AudioService.init(
      builder: WaveAudioHandler.new,
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.personal.wave.audio',
        androidNotificationChannelName: 'Wave Music',
        androidNotificationOngoing: true,
      ),
    );
  }

  final api = YandexMusicApi();
  final overrideService = OverrideService();
  await overrideService.init();

  final downloadService = DownloadService(
    api: api,
    overrideService: overrideService,
  );
  await downloadService.init();

  final authController = AuthController(api: api);
  final playerController = PlayerController(
    api: api,
    overrideService: overrideService,
    downloadService: downloadService,
    audioHandler: audioHandler,
  );

  authController.addListener(() {
    final account = authController.account;
    if (authController.status == AuthStatus.authenticated && account != null) {
      playerController.onAuthenticated(account.uid);
    }
  });

  await authController.init();

  runApp(
    MultiProvider(
      providers: [
        Provider<YandexMusicApi>.value(value: api),
        ChangeNotifierProvider<OverrideService>.value(value: overrideService),
        ChangeNotifierProvider<DownloadService>.value(value: downloadService),
        ChangeNotifierProvider<AuthController>.value(value: authController),
        ChangeNotifierProvider<PlayerController>.value(value: playerController),
      ],
      child: const WaveMusicApp(),
    ),
  );
}

class WaveMusicApp extends StatelessWidget {
  const WaveMusicApp({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();

    return MaterialApp(
      title: 'Wave Music',
      debugShowCheckedModeBanner: false,
      theme: buildAppleMusicTheme(),
      builder: (context, child) {
        return LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth <= 520) {
              return child ?? const SizedBox.shrink();
            }
            return ColoredBox(
              color: const Color(0xFF0B0B0F),
              child: Center(
                child: Container(
                  width: 430,
                  height: constraints.maxHeight.clamp(600, 932),
                  margin: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: AppleMusicColors.background,
                    borderRadius: BorderRadius.circular(36),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.12),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.75),
                        blurRadius: 48,
                        offset: const Offset(0, 20),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: child ?? const SizedBox.shrink(),
                ),
              ),
            );
          },
        );
      },
      home: switch (auth.status) {
        AuthStatus.loading => const Scaffold(
            backgroundColor: AppleMusicColors.background,
            body: Center(child: CupertinoActivityIndicator(radius: 16)),
          ),
        AuthStatus.unauthenticated => const LoginScreen(),
        AuthStatus.authenticated => const HomeShell(),
      },
    );
  }
}
