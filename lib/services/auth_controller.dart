import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/account_info.dart';
import 'yandex_music_api.dart';

enum AuthStatus {
  loading,
  unauthenticated,
  authenticated,
}

/// Manages Yandex Music OAuth token persistence in iOS Keychain (or local prefs on PC Web)
/// and session state.
class AuthController extends ChangeNotifier {
  AuthController({required this.api});

  static const String _tokenKey = 'yandex_music_oauth_token';
  static const FlutterSecureStorage _storage = FlutterSecureStorage();
  static const IOSOptions _iosOptions = IOSOptions(
    accessibility: KeychainAccessibility.unlocked,
  );

  final YandexMusicApi api;

  AuthStatus _status = AuthStatus.loading;
  AccountInfo? _account;
  String? _errorMessage;
  bool _isBusy = false;

  AuthStatus get status => _status;
  AccountInfo? get account => _account;
  String? get errorMessage => _errorMessage;
  bool get isBusy => _isBusy;

  Future<void> init() async {
    _status = AuthStatus.loading;
    notifyListeners();

    try {
      final savedToken = await _readStoredToken();
      if (savedToken == null || savedToken.trim().isEmpty) {
        _status = AuthStatus.unauthenticated;
        notifyListeners();
        return;
      }

      api.setToken(savedToken);
      _account = await api.getAccountStatus();
      _status = AuthStatus.authenticated;
    } catch (e) {
      _errorMessage = _formatError(e);
      _status = AuthStatus.unauthenticated;
    }
    notifyListeners();
  }

  Future<bool> signInWithToken(String rawInput) async {
    final cleaned = _cleanToken(rawInput);
    if (cleaned.isEmpty) {
      _errorMessage = 'Вставьте OAuth-токен.';
      notifyListeners();
      return false;
    }

    _isBusy = true;
    _errorMessage = null;
    notifyListeners();

    try {
      api.setToken(cleaned);
      final accountInfo = await api.getAccountStatus();
      await _writeStoredToken(cleaned);
      _account = accountInfo;
      _status = AuthStatus.authenticated;
      _isBusy = false;
      notifyListeners();
      return true;
    } catch (e) {
      api.setToken('');
      _errorMessage = _formatError(e);
      _status = AuthStatus.unauthenticated;
      _isBusy = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> signOut() async {
    await _deleteStoredToken();
    api.setToken('');
    _account = null;
    _errorMessage = null;
    _status = AuthStatus.unauthenticated;
    notifyListeners();
  }

  Future<String?> _readStoredToken() async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_tokenKey);
    }
    return _storage.read(key: _tokenKey, iOptions: _iosOptions);
  }

  Future<void> _writeStoredToken(String token) async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_tokenKey, token);
      return;
    }
    await _storage.write(key: _tokenKey, value: token, iOptions: _iosOptions);
  }

  Future<void> _deleteStoredToken() async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_tokenKey);
      return;
    }
    await _storage.delete(key: _tokenKey, iOptions: _iosOptions);
  }

  String _cleanToken(String input) {
    var token = input.trim();
    if (token.toLowerCase().startsWith('oauth ')) {
      token = token.substring(6).trim();
    }
    if (token.toLowerCase().startsWith('bearer ')) {
      token = token.substring(7).trim();
    }
    return token;
  }

  String _formatError(Object error) {
    if (error is YandexApiException) return error.message;
    return 'Не удалось подключиться к Яндекс Музыке. Проверьте токен и сеть.';
  }
}
