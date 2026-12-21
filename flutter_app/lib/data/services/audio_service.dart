import 'package:flutter/services.dart';

/// Plays game audio cues via Android's native SoundPool:
/// - Last 5 seconds countdown beep (`countdown_beep.wav` / `countdown_beep_final.wav`)
/// - Match-end bomb blast explosion (`bomb_blast.wav`)
/// - Dedicated successful bomb transfer confirmation beep (`bomb_transfer_success.wav`)
class AudioService {
  const AudioService();

  /// Dedicated event identifier for synchronized successful bomb transfers.
  static const String transferSuccessEvent = 'BOMB_TRANSFER_SUCCESS';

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

  Future<void> playTransferSuccess({required bool soundEnabled}) async {
    if (!soundEnabled) return;
    try {
      await _channel.invokeMethod<bool>('playTransferSuccess');
    } on MissingPluginException {
      await SystemSound.play(SystemSoundType.click);
    } catch (_) {
      await SystemSound.play(SystemSoundType.click);
    }
  }
}
