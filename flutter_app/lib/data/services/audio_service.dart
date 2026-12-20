import 'package:flutter/services.dart';

/// Plays strictly PUBLIC game audio cues via Android's native SoundPool:
/// - Last 5 seconds countdown beep (`5, 4, 3, 2, 1`)
/// - Match-end bomb blast explosion (`00:00`)
///
/// SECURITY RULE: NEVER invoke vibration, haptics, notifications, or sound
/// when a player secretly holds or receives the bomb in Invisible Bomb mode.
class AudioService {
  const AudioService();

  static const MethodChannel _channel =
      MethodChannel('com.hotpotato.game/ble_proximity');

  Future<void> playCountdownBeep({
    required bool soundEnabled,
    bool isFinalSecond = false,
  }) async {
    if (!soundEnabled) return;
    try {
      await _channel.invokeMethod<bool>('playBeep', {'final': isFinalSecond});
    } on MissingPluginException {
      await SystemSound.play(SystemSoundType.click);
    } catch (_) {
      await SystemSound.play(SystemSoundType.click);
    }
  }

  Future<void> playBombBlast({required bool soundEnabled}) async {
    if (!soundEnabled) return;
    try {
      await _channel.invokeMethod<bool>('playBlast');
    } on MissingPluginException {
      await SystemSound.play(SystemSoundType.alert);
    } catch (_) {
      await SystemSound.play(SystemSoundType.alert);
    }
  }
}
