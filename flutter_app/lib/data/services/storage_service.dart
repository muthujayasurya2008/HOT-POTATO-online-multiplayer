import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/config/app_config.dart';
import '../../domain/models/app_prefs.dart';

class StorageService {
  StorageService({FlutterSecureStorage? secureStorage})
      : _secure = secureStorage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _secure;

  static const String _tokenKey = 'hot_potato_auth_token';
  static const String _soundKey = 'pref_sound';
  static const String _musicKey = 'pref_music';
  static const String _animationKey = 'pref_animation';
  static const String _privacyKey = 'pref_privacy';
  static const String _serverUrlKey = 'pref_server_url';

  Future<String?> readToken() async {
    try {
      return await _secure.read(key: _tokenKey);
    } catch (_) {
      return null;
    }
  }

  Future<void> writeToken(String token) async {
    await _secure.write(key: _tokenKey, value: token);
  }

  Future<void> clearToken() async {
    await _secure.delete(key: _tokenKey);
  }

  Future<AppPrefs> loadPrefs() async {
    final sp = await SharedPreferences.getInstance();
    return AppPrefs(
      sound: sp.getBool(_soundKey) ?? true,
      music: sp.getBool(_musicKey) ?? false,
      animation: sp.getBool(_animationKey) ?? true,
      privacy: sp.getBool(_privacyKey) ?? true,
      serverUrl: AppConfig.normalizeServerUrl(
        sp.getString(_serverUrlKey) ?? AppConfig.defaultServerUrl,
      ),
    );
  }

  Future<void> savePrefs(AppPrefs prefs) async {
    final sp = await SharedPreferences.getInstance();
    await Future.wait([
      sp.setBool(_soundKey, prefs.sound),
      sp.setBool(_musicKey, prefs.music),
      sp.setBool(_animationKey, prefs.animation),
      sp.setBool(_privacyKey, prefs.privacy),
      sp.setString(_serverUrlKey, AppConfig.normalizeServerUrl(prefs.serverUrl)),
    ]);
  }
}
