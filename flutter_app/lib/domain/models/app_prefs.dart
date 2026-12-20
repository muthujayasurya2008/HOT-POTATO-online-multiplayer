import '../../core/config/app_config.dart';

class AppPrefs {
  const AppPrefs({
    this.sound = true,
    this.music = false,
    this.animation = true,
    this.privacy = true,
    this.serverUrl = AppConfig.defaultServerUrl,
  });

  final bool sound;
  final bool music;
  final bool animation;
  final bool privacy;
  final String serverUrl;

  AppPrefs copyWith({
    bool? sound,
    bool? music,
    bool? animation,
    bool? privacy,
    String? serverUrl,
  }) {
    return AppPrefs(
      sound: sound ?? this.sound,
      music: music ?? this.music,
      animation: animation ?? this.animation,
      privacy: privacy ?? this.privacy,
      serverUrl: serverUrl ?? this.serverUrl,
    );
  }
}
