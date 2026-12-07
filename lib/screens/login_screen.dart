import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../services/auth_controller.dart';
import '../theme/apple_music_theme.dart';
import 'yandex_oauth_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _tokenController = TextEditingController();
  bool _obscureToken = true;

  @override
  void dispose() {
    _tokenController.dispose();
    super.dispose();
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (text != null && text.isNotEmpty) {
      _tokenController.text = text;
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final auth = context.read<AuthController>();
    await auth.signInWithToken(_tokenController.text);
  }

  Future<void> _signInViaYandexWebView() async {
    FocusScope.of(context).unfocus();
    final auth = context.read<AuthController>();
    final token = await Navigator.of(context).push<String>(
      CupertinoPageRoute<String>(
        fullscreenDialog: true,
        builder: (_) => const YandexOAuthScreen(),
      ),
    );
    if (!mounted || token == null || token.trim().isEmpty) return;
    _tokenController.text = token;
    await auth.signInWithToken(token);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();

    return Scaffold(
      backgroundColor: AppleMusicColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFFFF4D67), Color(0xFFFA243C)],
                        ),
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: [
                          BoxShadow(
                            color: AppleMusicColors.accent.withValues(
                              alpha: 0.38,
                            ),
                            blurRadius: 28,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: const Icon(
                        CupertinoIcons.music_note_2,
                        color: Colors.white,
                        size: 42,
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  const Text(
                    'Wave Music',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.6,
                      color: AppleMusicColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Чистый плеер для твоей Яндекс Музыки.\nБез сторис, подкастов и баннеров — только музыка и твои версии треков.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.4,
                      color: AppleMusicColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 32),
                  if (!kIsWeb) ...[
                    SizedBox(
                      height: 52,
                      child: FilledButton.icon(
                        onPressed:
                            auth.isBusy ? null : _signInViaYandexWebView,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppleMusicColors.accent,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(CupertinoIcons.globe, size: 20),
                        label: const Text(
                          'Войти через Яндекс',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: Divider(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            'или по токену',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppleMusicColors.textSecondary,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Divider(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                  ],
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppleMusicColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.08),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _tokenController,
                            obscureText: _obscureToken,
                            autocorrect: false,
                            enableSuggestions: false,
                            style: const TextStyle(
                              color: AppleMusicColors.textPrimary,
                              fontSize: 15,
                            ),
                            decoration: const InputDecoration(
                              border: InputBorder.none,
                              hintText: 'Вставь OAuth-токен (y0_...)',
                              hintStyle: TextStyle(
                                color: AppleMusicColors.textSecondary,
                              ),
                            ),
                            onSubmitted: (_) => _submit(),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Вставить',
                          onPressed: _pasteFromClipboard,
                          icon: const Icon(
                            CupertinoIcons.doc_on_clipboard,
                            color: AppleMusicColors.accent,
                            size: 20,
                          ),
                        ),
                        IconButton(
                          tooltip: _obscureToken ? 'Показать' : 'Скрыть',
                          onPressed: () =>
                              setState(() => _obscureToken = !_obscureToken),
                          icon: Icon(
                            _obscureToken
                                ? CupertinoIcons.eye
                                : CupertinoIcons.eye_slash,
                            color: AppleMusicColors.textSecondary,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (auth.errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      auth.errorMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppleMusicColors.accent,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed: auth.isBusy ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppleMusicColors.accent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: auth.isBusy
                          ? const CupertinoActivityIndicator(
                              color: Colors.white,
                            )
                          : const Text(
                              'Войти',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Токен хранится локально в защищённом iOS Keychain только на этом устройстве и отправляется напрямую на api.music.yandex.net.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: AppleMusicColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
