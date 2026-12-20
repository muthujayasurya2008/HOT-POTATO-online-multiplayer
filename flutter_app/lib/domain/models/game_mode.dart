import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

enum GameModeId { classic, doubleBomb, invisible }

extension GameModeIdWire on GameModeId {
  String get wire {
    switch (this) {
      case GameModeId.classic:
        return 'classic';
      case GameModeId.doubleBomb:
        return 'double';
      case GameModeId.invisible:
        return 'invisible';
    }
  }

  static GameModeId fromWire(String? raw) {
    switch (raw) {
      case 'double':
        return GameModeId.doubleBomb;
      case 'invisible':
        return GameModeId.invisible;
      default:
        return GameModeId.classic;
    }
  }
}

class GameModeInfo {
  const GameModeInfo({
    required this.id,
    required this.name,
    required this.hook,
    required this.detail,
    required this.iconName,
    required this.color,
    required this.rgbColor,
    required this.minPlayers,
  });

  final GameModeId id;
  final String name;
  final String hook;
  final String detail;
  final String iconName;
  final Color color;
  final Color rgbColor;
  final int minPlayers;

  static const GameModeInfo classic = GameModeInfo(
    id: GameModeId.classic,
    name: 'Classic Bomb',
    hook: 'One bomb. No secrets.',
    detail: 'Everyone can see the holder. Whoever has the bomb when time runs out loses.',
    iconName: 'bomb',
    color: AppColors.hot,
    rgbColor: Color(0xFFFF304F),
    minPlayers: 2,
  );

  static const GameModeInfo doubleBomb = GameModeInfo(
    id: GameModeId.doubleBomb,
    name: 'Double Bomb',
    hook: 'Twice the chaos.',
    detail: 'Two visible bombs, two different holders, and two losers. You can never hold both bombs.',
    iconName: 'double',
    color: AppColors.orangeSoft,
    rgbColor: AppColors.orange,
    minPlayers: 3,
  );

  static const GameModeInfo invisible = GameModeInfo(
    id: GameModeId.invisible,
    name: 'Invisible Bomb',
    hook: 'Trust no one.',
    detail: 'Only the holder knows. Tap phones back-to-back (NFC / ultra-close Bluetooth) to silently transfer the bomb. Zero alerts or vibrations.',
    iconName: 'hidden',
    color: AppColors.ghost,
    rgbColor: AppColors.ghostDeep,
    minPlayers: 2,
  );

  static const List<GameModeInfo> all = [classic, doubleBomb, invisible];

  static GameModeInfo byId(GameModeId id) {
    switch (id) {
      case GameModeId.classic:
        return classic;
      case GameModeId.doubleBomb:
        return doubleBomb;
      case GameModeId.invisible:
        return invisible;
    }
  }
}
