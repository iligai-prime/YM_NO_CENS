import 'package:audio_service/audio_service.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'services/audio_handler.dart';
import 'services/auth_controller.dart';
import 'services/override_service.dart';
import 'services/player_controller.dart';
import 'services/yandex_music_api.dart';
import 'theme/apple_music_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final audioHandler = await AudioService.init(
    builder: WaveAudioHandler.new,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.personal.wave.audio',
      androidNotificationChannelName: 'Wave Music',
      androidNotificationOngoing: true,
    ),
  );

  final api = YandexMusicApi();
  final overrideService = OverrideService();
  await overrideService.init();

  final authController = AuthController(api: api);
  final playerController = PlayerController(
    api: api,
    overrideService: overrideService,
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
