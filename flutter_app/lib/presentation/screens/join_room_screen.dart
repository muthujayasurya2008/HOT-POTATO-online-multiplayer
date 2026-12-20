import 'package:flutter/material.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/repositories/app_controller.dart';
import '../../domain/models/game_mode.dart';
import '../widgets/ui_components.dart';

class JoinRoomScreen extends StatefulWidget {
  const JoinRoomScreen({super.key, required this.ctrl});

  final AppController ctrl;

  @override
  State<JoinRoomScreen> createState() => _JoinRoomScreenState();
}

class _JoinRoomScreenState extends State<JoinRoomScreen> {
  final _codeCtrl = TextEditingController();

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.ctrl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle(
          eyebrow: 'Multiplayer / Join',
          heading: 'Join room',
          description: 'Enter the six-character code shared by your host.',
        ),
        const SizedBox(height: 20),
        PanelCard(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Room code',
                style: AppTypography.body(size: 14, weight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _codeCtrl,
                enabled: !c.busy,
                textCapitalization: TextCapitalization.characters,
                textAlign: TextAlign.center,
                maxLength: AppConfig.roomCodeLength,
                style: AppTypography.mono(
                  size: 32,
                  letterSpacing: 7,
                  color: Colors.white,
                ),
                decoration: const InputDecoration(
                  hintText: 'ABC123',
                  counterText: '',
                  contentPadding: EdgeInsets.symmetric(vertical: 18, horizontal: 14),
                ),
                onChanged: (raw) {
                  final clean = normalizeRoomCode(raw);
                  if (clean != raw) {
                    _codeCtrl.value = TextEditingValue(
                      text: clean,
                      selection: TextSelection.collapsed(offset: clean.length),
                    );
                  }
                  c.setJoinCode(clean);
                  if (clean.length == AppConfig.roomCodeLength && !c.busy) {
                    c.joinRoomByCode(clean);
                  }
                },
                onSubmitted: (v) => c.joinRoomByCode(v),
              ),
              if (c.error.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  c.error,
                  style: AppTypography.body(size: 14, color: AppColors.hotSoft),
                ),
              ],
              const SizedBox(height: 16),
              HotButton(
                label: c.busy ? 'Connecting…' : 'Join Room',
                icon: 'enter',
                onPressed: c.busy ? null : () => c.joinRoomByCode(_codeCtrl.text),
              ),
            ],
          ),
        ),
        if (c.nearbyRooms.isNotEmpty) ...[
          const SizedBox(height: 22),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('OPEN NEARBY ROOMS', style: AppTypography.label(color: AppColors.muted)),
              TextButton(
                onPressed: c.refreshNearbyRooms,
                child: const Text('Refresh'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...c.nearbyRooms.map((r) {
            final mode = GameModeInfo.byId(r.mode);
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                onTap: c.busy ? null : () => c.joinRoomByCode(r.code),
                borderRadius: BorderRadius.circular(18),
                child: PanelCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      ModeIconBox(mode: mode),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${r.code} · ${mode.name}',
                              style: AppTypography.body(size: 15, weight: FontWeight.w700),
                            ),
                            Text(
                              'Host: ${r.hostName} · ${formatDurationLabel(r.duration)} · ${r.playerCount}/${r.maxPlayers} players',
                              style: AppTypography.body(size: 13, color: AppColors.muted),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.arrow_forward_rounded, color: AppColors.muted),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ],
    );
  }
}
