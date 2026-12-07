import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../theme/apple_music_theme.dart';

class YandexOAuthScreen extends StatefulWidget {
  const YandexOAuthScreen({super.key});

  static final Uri oauthUri = Uri.parse(
    'https://oauth.yandex.ru/authorize?response_type=token&client_id=23cabbbdc6cd418abb4b39c32c41195d',
  );

  static String? extractAccessToken(String? url) {
    if (url == null || url.isEmpty) return null;
    final match = RegExp(r'[#&]access_token=([^&]+)').firstMatch(url);
    if (match == null) return null;
    final token = Uri.decodeComponent(match.group(1)!).trim();
    return token.isEmpty ? null : token;
  }

  @override
  State<YandexOAuthScreen> createState() => _YandexOAuthScreenState();
}

class _YandexOAuthScreenState extends State<YandexOAuthScreen> {
  WebViewController? _controller;
  bool _isLoading = true;
  bool _tokenDispatched = false;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      _controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(AppleMusicColors.background)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageStarted: (_) {
              if (mounted) setState(() => _isLoading = true);
            },
            onPageFinished: (_) {
              if (mounted) setState(() => _isLoading = false);
            },
            onNavigationRequest: (request) {
              if (_tryConsumeToken(request.url)) {
                return NavigationDecision.prevent;
              }
              return NavigationDecision.navigate;
            },
            onUrlChange: (change) {
              _tryConsumeToken(change.url);
            },
          ),
        )
        ..loadRequest(YandexOAuthScreen.oauthUri);
    }
  }

  bool _tryConsumeToken(String? url) {
    if (_tokenDispatched) return true;
    final token = YandexOAuthScreen.extractAccessToken(url);
    if (token == null) return false;
    _tokenDispatched = true;
    if (mounted) {
      Navigator.of(context).pop(token);
    }
    return true;
  }

  Future<void> _clearCookiesAndReload() async {
    final controller = _controller;
    if (controller == null) return;
    setState(() => _isLoading = true);
    await WebViewCookieManager().clearCookies();
    await controller.loadRequest(YandexOAuthScreen.oauthUri);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppleMusicColors.background,
      appBar: AppBar(
        backgroundColor: AppleMusicColors.surface,
        elevation: 0,
        leading: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(
            'Отмена',
            style: TextStyle(color: AppleMusicColors.accent, fontSize: 16),
          ),
        ),
        leadingWidth: 84,
        title: const Text(
          'Вход в Яндекс',
          style: TextStyle(
            color: AppleMusicColors.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
        actions: [
          if (!kIsWeb)
            IconButton(
              tooltip: 'Очистить куки',
              onPressed: _clearCookiesAndReload,
              icon: const Icon(
                CupertinoIcons.trash,
                color: AppleMusicColors.accent,
                size: 20,
              ),
            ),
        ],
        bottom: _isLoading
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(
                  minHeight: 2,
                  color: AppleMusicColors.accent,
                  backgroundColor: Colors.transparent,
                ),
              )
            : null,
      ),
      body: _controller != null
          ? WebViewWidget(controller: _controller!)
          : const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Встроенный вход через Яндекс доступен в iOS-приложении.\nВ веб-версии вставьте токен вручную.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppleMusicColors.textSecondary,
                    fontSize: 15,
                  ),
                ),
              ),
            ),
    );
  }
}
