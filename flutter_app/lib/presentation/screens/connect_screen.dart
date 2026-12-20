import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/app_controller.dart';
import '../../domain/models/room_models.dart';
import '../widgets/app_icons.dart';
import '../widgets/ui_components.dart';

class ConnectScreen extends StatelessWidget {
  const ConnectScreen({super.key, required this.ctrl});

  final AppController ctrl;

  @override
  Widget build(BuildContext context) {
    final ok = ctrl.isConnected;
    final busy = ctrl.connection == ConnectionPhase.connecting ||
        ctrl.connection == ConnectionPhase.reconnecting;

    String heading;
    String detail;
    switch (ctrl.connection) {
      case ConnectionPhase.connected:
        heading = 'Connected';
        detail = 'Real-time WebSocket sync is active with the game server.';
      case ConnectionPhase.connecting:
        heading = 'Connecting';
        detail = 'Opening a live session to ${ctrl.prefs.serverUrl}…';
      case ConnectionPhase.reconnecting:
        heading = 'Reconnecting';
        detail = 'Restoring the real-time connection…';
      case ConnectionPhase.lost:
        heading = 'Connection lost';
        detail = 'Live updates are paused until reconnection completes.';
      case ConnectionPhase.unavailable:
        heading = 'Server unavailable';
        detail = 'Could not reach the server. Verify your Wi-Fi or Server URL in Settings.';
      case ConnectionPhase.failed:
        heading = 'Connection failed';
        detail = 'The connection could not be established. Try again.';
      case ConnectionPhase.disconnected:
        heading = 'Not signed in';
        detail = 'Log in to open a real-time multiplayer session.';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle(
          eyebrow: 'Connection / Live Sync',
          heading: 'Multiplayer',
        ),
        const SizedBox(height: 18),
        PanelCard(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppColors.ink,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.line),
                ),
                child: Center(
                  child: AppIcon(
                    'bluetooth',
                    size: 32,
                    color: ok ? AppColors.mint : AppColors.hot,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                heading.toUpperCase(),
                style: AppTypography.display(size: 36),
              ),
              const SizedBox(height: 8),
              Text(
                detail,
                textAlign: TextAlign.center,
                style: AppTypography.body(size: 14, color: AppColors.muted),
              ),
              const SizedBox(height: 12),
              StatusDot(
                ok: ok,
                text: ok ? 'Live server active' : 'Not connected',
              ),
              const SizedBox(height: 10),
              Text(
                ctrl.prefs.serverUrl,
                style: AppTypography.mono(size: 12, color: AppColors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        HotButton(
          label: ok ? 'Continue' : (busy ? heading : 'Reconnect'),
          icon: ok ? 'check' : 'bluetooth',
          onPressed: busy
              ? null
              : () => ok ? ctrl.go(ctrl.connectBack) : ctrl.reconnect(),
        ),
        const SizedBox(height: 10),
        HotButton(
          label: 'Configure Server URL',
          icon: 'settings',
          variant: HotButtonVariant.secondary,
          onPressed: () => ctrl.openSettings(AppScreen.connect),
        ),
      ],
    );
  }
}
