import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/app_controller.dart';
import '../../data/services/ble_proximity_service.dart';
import '../../domain/models/game_mode.dart';
import '../../domain/models/room_models.dart';
import '../widgets/app_icons.dart';
import '../widgets/ui_components.dart';

class LobbyScreen extends StatelessWidget {
  const LobbyScreen({super.key, required this.ctrl});

  final AppController ctrl;

  @override
  Widget build(BuildContext context) {
    final room = ctrl.room;
    if (room == null) return const SizedBox.shrink();

    final mode = GameModeInfo.byId(room.setup.mode);
    final isHost = ctrl.isHost;
    final connectedCount = room.players.where((p) => p.connected).length;
    final canStart = ctrl.isConnected && connectedCount >= mode.minPlayers && !ctrl.busy;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          eyebrow: '03 / Waiting lobby',
          heading: 'Get ready',
          description: isHost
              ? 'Start the round when everyone is connected.'
              : 'Waiting for the host to start the match…',
        ),
        const SizedBox(height: 18),
        RoomCodeCard(
          room: room,
          onCopy: () {
            Clipboard.setData(ClipboardData(text: room.code));
            ctrl.showNotice('Room code copied.');
          },
          onShare: () {
            Share.share(
              'Join my HOT POTATO game! Room code: ${room.code}',
              subject: 'HOT POTATO Invite',
            );
          },
        ),
        const SizedBox(height: 16),
        PanelCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '$connectedCount CONNECTED',
                    style: AppTypography.label(color: Colors.white),
                  ),
                  StatusDot(
                    ok: ctrl.isConnected,
                    text: ctrl.isConnected ? 'Live sync' : 'Reconnecting…',
                  ),
                ],
              ),
              const SizedBox(height: 14),
              PlayerGrid(
                players: room.players,
                viewerId: ctrl.user?.id ?? '',
                hostId: room.hostUserId,
                onKick: isHost ? (id) => ctrl.kickPlayer(id) : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _LobbyBleCard(ctrl: ctrl),
        const SizedBox(height: 16),
        if (isHost) ...[
          HotButton(
            label: ctrl.busy ? 'Starting…' : 'Start Game',
            icon: 'bolt',
            onPressed: canStart ? ctrl.startMatch : null,
          ),
          if (connectedCount < mode.minPlayers) ...[
            const SizedBox(height: 8),
            Text(
              'At least ${mode.minPlayers} connected players are needed for this mode.',
              textAlign: TextAlign.center,
              style: AppTypography.body(size: 13, color: AppColors.muted),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              HotButton(
                label: 'Game Settings',
                icon: 'settings',
                variant: HotButtonVariant.secondary,
                expand: false,
                onPressed: ctrl.openEditSettings,
              ),
              HotButton(
                label: 'Close Room',
                variant: HotButtonVariant.quiet,
                expand: false,
                onPressed: ctrl.closeRoom,
              ),
            ],
          ),
        ] else
          HotButton(
            label: 'Leave Room',
            variant: HotButtonVariant.secondary,
            onPressed: () => ctrl.leaveRoom(),
          ),
        const SizedBox(height: 8),
        HotButton(
          label: 'Manage Connection',
          icon: 'bluetooth',
          variant: HotButtonVariant.quiet,
          onPressed: () => ctrl.openConnect(AppScreen.lobby),
        ),
      ],
    );
  }
}

class _LobbyBleCard extends StatelessWidget {
  const _LobbyBleCard({required this.ctrl});

  final AppController ctrl;

  @override
  Widget build(BuildContext context) {
    final ready = ctrl.isBleReady;
    final status = ctrl.bleStatus;
    final nfcOn = ctrl.isNfcEnabled;
    final nfcOff = ctrl.nfcState == NfcState.disabled;

    String? actionLabel;
    VoidCallback? onAction;
    if (status == BleStatus.permissionNeeded) {
      actionLabel = 'Allow';
      onAction = ctrl.requestBlePermission;
    } else if (status == BleStatus.permissionDenied) {
      actionLabel = 'Settings';
      onAction = ctrl.openBleAppSettings;
    } else if (status == BleStatus.bluetoothOff) {
      actionLabel = 'Turn On';
      onAction = ctrl.requestEnableBluetooth;
    } else if (nfcOff) {
      actionLabel = 'Enable NFC';
      onAction = ctrl.openNfcSettings;
    } else if (!ready) {
      actionLabel = 'Retry';
      onAction = ctrl.checkBleStatus;
    }

    final title = ready
        ? (nfcOn ? 'NFC tap + Bluetooth ready' : 'Ultra-close Bluetooth ready')
        : 'Bluetooth / NFC required to pass';

    final subtitle = ready
        ? (nfcOn
            ? 'Tap phone backs together to auto-pass (3s cooldown).'
            : nfcOff
                ? 'Enable NFC for crisp tap passing, or hold phones touching (BLE).'
                : 'Hold phones touching back-to-back to auto-pass (3s cooldown).')
        : ctrl.bleMessage;

    return PanelCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      borderColor: ready ? AppColors.connPillBorder : const Color(0xFF66462E),
      child: Row(
        children: [
          AppIcon(
            'bluetooth',
            size: 20,
            color: ready ? AppColors.mint : AppColors.orangeWarn,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.body(size: 14, weight: FontWeight.w700),
                ),
                Text(
                  subtitle,
                  style: AppTypography.body(size: 12, color: AppColors.muted),
                ),
              ],
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(width: 10),
            HotButton(
              label: actionLabel,
              variant: HotButtonVariant.secondary,
              expand: false,
              onPressed: onAction,
            ),
          ],
        ],
      ),
    );
  }
}
