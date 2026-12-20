import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/repositories/app_controller.dart';
import '../../data/services/ble_proximity_service.dart';
import '../../domain/models/game_mode.dart';
import '../../domain/models/room_models.dart';
import '../widgets/app_icons.dart';
import '../widgets/bomb_art.dart';
import '../widgets/ui_components.dart';

class GameScreen extends StatelessWidget {
  const GameScreen({super.key, required this.ctrl});

  final AppController ctrl;

  @override
  Widget build(BuildContext context) {
    final room = ctrl.room;
    final match = room?.match;
    final meId = ctrl.user?.id ?? '';
    if (room == null || match == null) return const SizedBox.shrink();

    final mode = GameModeInfo.byId(room.setup.mode);
    final isSecret = match.secretMode;
    final isDouble = mode.id == GameModeId.doubleBomb;
    final seconds = ctrl.matchSecondsRemaining;
    final accent = seconds <= 10 ? const Color(0xFFFF657A) : mode.color;
    final progress = (room.setup.duration > 0 ? seconds / room.setup.duration : 0.0)
        .clamp(0.0, 1.0);

    final holders = match.holders ?? const <String>[];
    final recentlyReceivedSecret = match.secretReceivedAt != null &&
        ctrl.adjustedNowMs - match.secretReceivedAt! < 2300;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Live header row
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Row(
                children: [
                  ModeIconBox(mode: mode),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'MATCH LIVE',
                          style: AppTypography.body(
                            size: 12,
                            weight: FontWeight.w700,
                            color: mode.color,
                            letterSpacing: 1.2,
                          ),
                        ),
                        Text(
                          mode.name.toUpperCase(),
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.display(size: 34, height: 0.96),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            StatusDot(
              ok: ctrl.isConnected,
              text: ctrl.isConnected ? 'Live sync' : 'Reconnecting…',
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Main Match Timer Card
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: mode.rgbColor.withValues(alpha: 0.4)),
            gradient: RadialGradient(
              center: Alignment.bottomCenter,
              radius: 1.1,
              colors: [
                mode.rgbColor.withValues(alpha: 0.16),
                const Color(0xFF101116),
              ],
            ),
          ),
          child: Column(
            children: [
              Text('MATCH TIME REMAINING', style: AppTypography.label(color: AppColors.muted)),
              const SizedBox(height: 8),
              Text(
                formatClock(seconds),
                style: AppTypography.mono(
                  size: 62,
                  color: accent,
                ).copyWith(
                  shadows: [Shadow(color: accent.withValues(alpha: 0.35), blurRadius: 24)],
                ),
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 6,
                  backgroundColor: AppColors.line,
                  valueColor: AlwaysStoppedAnimation<Color>(accent),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Bomb Arena
        if (isSecret)
          _InvisibleBombCard(
            youHoldBomb: match.youHoldBomb,
            recentlyReceived: recentlyReceivedSecret,
          )
        else
          isDouble
              ? Row(
                  children: [
                    for (var i = 0; i < holders.length; i++) ...[
                      if (i > 0) const SizedBox(width: 10),
                      Expanded(
                        child: _VisibleBombCard(
                          room: room,
                          match: match,
                          index: i,
                          holderId: holders[i],
                          viewerId: meId,
                          isDouble: true,
                          nowMs: ctrl.adjustedNowMs,
                        ),
                      ),
                    ],
                  ],
                )
              : holders.isNotEmpty
                  ? _VisibleBombCard(
                      room: room,
                      match: match,
                      index: 0,
                      holderId: holders[0],
                      viewerId: meId,
                      isDouble: false,
                      nowMs: ctrl.adjustedNowMs,
                    )
                  : const SizedBox.shrink(),

        const SizedBox(height: 12),

        // 100% Automatic NFC Tap + Ultra-Close BLE Radar (no manual dropdown/button).
        _ProximityRadarCard(
          ctrl: ctrl,
          isSecret: isSecret,
          youHoldBomb: match.youHoldBomb,
          rssiThreshold: match.ble?.rssiThreshold ?? -45,
        ),

        const SizedBox(height: 14),
        // Player roster
        PanelCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const AppIcon('people', size: 18, color: Colors.white),
                  const SizedBox(width: 8),
                  Text(
                    '${room.players.where((p) => p.connected).length} PLAYERS LIVE',
                    style: AppTypography.label(color: Colors.white),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              PlayerGrid(
                players: room.players,
                viewerId: meId,
                hostId: room.hostUserId,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            HotButton(
              label: 'Connection',
              icon: 'bluetooth',
              variant: HotButtonVariant.quiet,
              expand: false,
              onPressed: () => ctrl.openConnect(AppScreen.game),
            ),
            HotButton(
              label: 'Leave Match',
              variant: HotButtonVariant.quiet,
              expand: false,
              onPressed: () => ctrl.leaveRoom(fromLiveMatch: true),
            ),
          ],
        ),
      ],
    );
  }
}

class _ProximityRadarCard extends StatelessWidget {
  const _ProximityRadarCard({
    required this.ctrl,
    required this.isSecret,
    required this.youHoldBomb,
    required this.rssiThreshold,
  });

  final AppController ctrl;
  final bool isSecret;
  final bool youHoldBomb;
  final int rssiThreshold;

  @override
  Widget build(BuildContext context) {
    final status = ctrl.bleStatus;
    final active = status == BleStatus.active;
    final cooldownSec = isSecret ? 0 : ctrl.passBackCooldownSeconds;

    if (!active) {
      String buttonText = 'Retry Bluetooth';
      VoidCallback onTap = ctrl.checkBleStatus;
      if (status == BleStatus.permissionNeeded) {
        buttonText = 'Allow Nearby Devices';
        onTap = ctrl.requestBlePermission;
      } else if (status == BleStatus.permissionDenied) {
        buttonText = 'Open App Settings';
        onTap = ctrl.openBleAppSettings;
      } else if (status == BleStatus.bluetoothOff) {
        buttonText = 'Enable Bluetooth';
        onTap = ctrl.requestEnableBluetooth;
      }

      return PanelCard(
        padding: const EdgeInsets.all(16),
        borderColor: const Color(0xFF66462E),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const AppIcon('bluetooth', size: 20, color: AppColors.orangeWarn),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'BLUETOOTH PROXIMITY PAUSED',
                    style: AppTypography.label(color: AppColors.orangeWarn),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              ctrl.bleMessage,
              style: AppTypography.body(size: 13, color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            HotButton(
              label: buttonText,
              icon: 'bluetooth',
              onPressed: onTap,
            ),
          ],
        ),
      );
    }

    // In Invisible Bomb mode, show IDENTICAL generic radar state for BOTH holder and non-holder
    // so there is zero visual side-channel if someone glances at another phone.
    if (isSecret) {
      return PanelCard(
        padding: const EdgeInsets.all(16),
        borderColor: AppColors.ghostBadgeBorder,
        backgroundColor: AppColors.ghostBadgeBg,
        child: Row(
          children: [
            const AppIcon('bluetooth', size: 22, color: AppColors.ghostText),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ctrl.isNfcEnabled ? 'TAP-TO-PASS ACTIVE (NFC + BLE)' : 'TAP-TO-PASS ACTIVE',
                    style: AppTypography.label(color: AppColors.ghostText),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Silent transfer triggers when two phones touch back-to-back.',
                    style: AppTypography.body(size: 13, color: AppColors.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // Classic & Double Bomb visible proximity telemetry.
    final rssi = ctrl.closestRssi;
    final signalNorm = rssi == null
        ? 0.0
        : ((rssi + 95) / (rssiThreshold + 95)).clamp(0.0, 1.0);
    final inRange = rssi != null && rssi >= rssiThreshold;
    final barColor = cooldownSec > 0
        ? AppColors.orangeWarn
        : (inRange ? AppColors.mint : (youHoldBomb ? AppColors.hot : AppColors.muted));

    final subtitle = cooldownSec > 0
        ? 'Pass-back cooldown · ${cooldownSec}s before sender can get it back.'
        : youHoldBomb
            ? (inRange
                ? 'Phones touching · transferring automatically…'
                : ctrl.isNfcEnabled
                    ? 'Tap phone backs together (NFC) or hold touching to pass.'
                    : 'Hold phones touching back-to-back to auto-pass.')
            : 'Avoid getting tapped! Touching phones auto-pass to you.';

    return PanelCard(
      padding: const EdgeInsets.all(16),
      borderColor: inRange ? AppColors.mint : AppColors.line,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppIcon('bluetooth', size: 20, color: barColor),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  cooldownSec > 0
                      ? 'COOLDOWN ACTIVE'
                      : (inRange
                          ? 'TOUCH DETECTED'
                          : (ctrl.isNfcEnabled ? 'NFC + BLE TAP READY' : 'BLE TAP RADAR ACTIVE')),
                  style: AppTypography.label(color: barColor),
                ),
              ),
              Text(
                rssi != null ? '$rssi dBm' : 'Tap to pass',
                style: AppTypography.mono(size: 12, color: barColor),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: signalNorm,
              minHeight: 6,
              backgroundColor: AppColors.line,
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            style: AppTypography.body(size: 13, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

class _InvisibleBombCard extends StatelessWidget {
  const _InvisibleBombCard({
    required this.youHoldBomb,
    required this.recentlyReceived,
  });

  final bool youHoldBomb;
  final bool recentlyReceived;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.ghostBorder),
        gradient: const RadialGradient(
          center: Alignment.topCenter,
          radius: 1.0,
          colors: [Color(0xFF412960), Color(0xFF15101F)],
        ),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.ghostBadgeBg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: AppColors.ghostBadgeBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AppIcon('hidden', size: 16, color: Color(0xFFE6D4FF)),
                const SizedBox(width: 8),
                Text(
                  'Secret ownership',
                  style: AppTypography.body(
                    size: 13,
                    weight: FontWeight.w700,
                    color: const Color(0xFFE6D4FF),
                  ),
                ),
              ],
            ),
          ),
          const BombArt(tone: BombTone.ghost, width: 280),
          if (youHoldBomb)
            Container(
              constraints: const BoxConstraints(maxWidth: 360),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.ghostCardBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.ghostCardBorder),
              ),
              child: Column(
                children: [
                  Text(
                    'YOU HAVE THE SECRET BOMB',
                    textAlign: TextAlign.center,
                    style: AppTypography.label(color: AppColors.ghostText),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    recentlyReceived
                        ? 'Secret bomb received · tap another phone to pass it.'
                        : 'Tap backs together to pass the bomb silently.',
                    textAlign: TextAlign.center,
                    style: AppTypography.body(size: 13, color: AppColors.muted),
                  ),
                ],
              ),
            )
          else ...[
            Text('THE BOMB IS HIDDEN', style: AppTypography.label(color: AppColors.ghostText)),
            const SizedBox(height: 8),
            Text(
              'Stay sharp. The final holder is revealed when time runs out.',
              textAlign: TextAlign.center,
              style: AppTypography.body(size: 14, color: AppColors.muted),
            ),
          ],
        ],
      ),
    );
  }
}

class _VisibleBombCard extends StatelessWidget {
  const _VisibleBombCard({
    required this.room,
    required this.match,
    required this.index,
    required this.holderId,
    required this.viewerId,
    required this.isDouble,
    required this.nowMs,
  });

  final RoomState room;
  final MatchState match;
  final int index;
  final String holderId;
  final String viewerId;
  final bool isDouble;
  final int nowMs;

  @override
  Widget build(BuildContext context) {
    final yours = holderId == viewerId;
    final color = index == 1 ? AppColors.orangeSoft : const Color(0xFFFF647B);
    final holder = room.playerById(holderId);
    final last = (match.passed != null &&
            match.passed!.index == index &&
            nowMs - match.passed!.at < 1500)
        ? match.passed
        : null;

    final statusText = last != null
        ? '${room.playerById(last.from)?.name ?? 'Player'} → ${room.playerById(last.to)?.name ?? 'Player'}'
        : ' ';

    return Container(
      padding: EdgeInsets.symmetric(horizontal: isDouble ? 10 : 18, vertical: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: yours ? color : color.withValues(alpha: 0.35)),
        gradient: RadialGradient(
          center: Alignment.topCenter,
          radius: 1.0,
          colors: [color.withValues(alpha: 0.17), const Color(0xFF101116)],
        ),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: color),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIcon('bomb', size: 14, color: color),
                const SizedBox(width: 6),
                Text(
                  isDouble ? (index == 1 ? 'Bomb B' : 'Bomb A') : 'Live bomb',
                  style: AppTypography.body(size: 12, weight: FontWeight.w700, color: color),
                ),
              ],
            ),
          ),
          BombArt(
            tone: index == 1 ? BombTone.orange : BombTone.red,
            width: isDouble ? 160 : 250,
          ),
          Text(
            yours ? 'YOU HAVE THE BOMB' : 'BOMB HOLDER',
            textAlign: TextAlign.center,
            style: AppTypography.body(
              size: 12,
              weight: FontWeight.w700,
              color: color,
              letterSpacing: 0.9,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              if (holder != null)
                PlayerAvatar(name: holder.name, hexColor: holder.color, size: 34),
              Text(
                holder?.name.toUpperCase() ?? 'PLAYER',
                textAlign: TextAlign.center,
                style: AppTypography.display(size: isDouble ? 24 : 34),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            statusText,
            textAlign: TextAlign.center,
            style: AppTypography.body(size: 13, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}
