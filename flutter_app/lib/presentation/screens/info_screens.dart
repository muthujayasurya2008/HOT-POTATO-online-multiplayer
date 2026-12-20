import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/app_controller.dart';
import '../../domain/models/game_mode.dart';
import '../../domain/models/room_models.dart';
import '../widgets/ui_components.dart';

class InfoScreen extends StatelessWidget {
  const InfoScreen({super.key, required this.ctrl});

  final AppController ctrl;

  @override
  Widget build(BuildContext context) {
    final screen = ctrl.screen;
    final heading = screen == AppScreen.help
        ? 'How to play'
        : screen == AppScreen.rules
            ? 'Game rules'
            : 'About the game';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(eyebrow: 'Hot Potato / Field guide', heading: heading),
        const SizedBox(height: 18),
        if (screen == AppScreen.about)
          PanelCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "HOT POTATO is a real-time multiplayer party game built around one idea: pass it before it's too late.",
                  style: AppTypography.body(size: 15),
                ),
                const SizedBox(height: 12),
                Text(
                  'Matches run on an authoritative Node.js + WebSocket + SQLite server. In Invisible Bomb mode, secret bomb ownership is strictly withheld from every other player (including the host) until detonation.',
                  style: AppTypography.body(size: 14, color: AppColors.muted),
                ),
                const SizedBox(height: 16),
                HotButton(
                  label: 'Replay Splash Screen',
                  variant: HotButtonVariant.secondary,
                  expand: false,
                  onPressed: () => ctrl.go(AppScreen.splash),
                ),
              ],
            ),
          )
        else if (screen == AppScreen.help)
          ...const [
            'Create a room and select your game mode and match duration.',
            'Share the six-character room code so friends can join your lobby in real time.',
            'Turn on NFC / Bluetooth and tap phones back-to-back to automatically pass the bomb.',
          ].asMap().entries.map((entry) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: PanelCard(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Text(
                        '0${entry.key + 1}',
                        style: AppTypography.display(size: 32, color: AppColors.hot),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          entry.value,
                          style: AppTypography.body(size: 15),
                        ),
                      ),
                    ],
                  ),
                ),
              ))
        else
          ...GameModeInfo.all.map((m) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: PanelCard(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ModeIconBox(mode: m),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              m.name.toUpperCase(),
                              style: AppTypography.display(size: 24, weight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              m.detail,
                              style: AppTypography.body(size: 14, color: AppColors.muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              )),
        const SizedBox(height: 16),
        HotButton(
          label: 'Create Room',
          icon: 'plus',
          onPressed: () => ctrl.openCreate(),
        ),
      ],
    );
  }
}
