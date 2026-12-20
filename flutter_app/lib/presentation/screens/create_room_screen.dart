import 'package:flutter/material.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/repositories/app_controller.dart';
import '../../domain/models/game_mode.dart';
import '../../domain/models/room_models.dart';
import '../widgets/ui_components.dart';

class CreateRoomScreen extends StatefulWidget {
  const CreateRoomScreen({super.key, required this.ctrl});

  final AppController ctrl;

  @override
  State<CreateRoomScreen> createState() => _CreateRoomScreenState();
}

class _CreateRoomScreenState extends State<CreateRoomScreen> {
  late GameModeId _mode;
  late int _preset;
  late TextEditingController _customCtrl;
  late String _privacy;

  @override
  void initState() {
    super.initState();
    final s = widget.ctrl.setup;
    _mode = s.mode;
    _privacy = s.privacy;
    _preset = AppConfig.durationPresets.contains(s.duration) ? s.duration : 0;
    _customCtrl = TextEditingController(text: s.duration.toString());
  }

  @override
  void dispose() {
    _customCtrl.dispose();
    super.dispose();
  }

  int get _effectiveDuration =>
      _preset != 0 ? _preset : (int.tryParse(_customCtrl.text.trim()) ?? 0);

  @override
  Widget build(BuildContext context) {
    final c = widget.ctrl;
    final modeInfo = GameModeInfo.byId(_mode);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          eyebrow: '01 / Room setup',
          heading: c.editingRoom ? 'Game settings' : 'Create room',
          description: 'Choose how the round plays, then invite your crew.',
        ),
        const SizedBox(height: 22),

        // Mode selector
        Text('GAME MODE', style: AppTypography.label(color: AppColors.muted)),
        const SizedBox(height: 10),
        ...GameModeInfo.all.map((m) {
          final selected = _mode == m.id;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              onTap: () => setState(() => _mode = m.id),
              borderRadius: BorderRadius.circular(20),
              child: PanelCard(
                padding: const EdgeInsets.all(14),
                borderColor: selected ? AppColors.hot : AppColors.line,
                backgroundColor: selected ? AppColors.selectedModeBg : AppColors.surface,
                child: Row(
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
                          const SizedBox(height: 2),
                          Text(
                            m.detail,
                            style: AppTypography.body(size: 13, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Radio<GameModeId>(
                      value: m.id,
                      groupValue: _mode,
                      activeColor: AppColors.hot,
                      onChanged: (v) {
                        if (v != null) setState(() => _mode = v);
                      },
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
        const SizedBox(height: 14),

        // Duration presets
        Text('GAME DURATION', style: AppTypography.label(color: AppColors.muted)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: AppConfig.durationPresets.map((sec) {
            final selected = _preset == sec;
            return InkWell(
              onTap: () => setState(() => _preset = sec),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                constraints: const BoxConstraints(minHeight: 44, minWidth: 74),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: selected ? AppColors.hot : AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: selected ? AppColors.hot : AppColors.line),
                ),
                child: Text(
                  sec == 0 ? 'Custom' : formatDurationLabel(sec),
                  textAlign: TextAlign.center,
                  style: AppTypography.body(
                    size: 14,
                    weight: FontWeight.w700,
                    color: selected ? AppColors.ink : Colors.white,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        if (_preset == 0) ...[
          const SizedBox(height: 12),
          Text(
            'Duration in seconds (${AppConfig.minDurationSec}–${AppConfig.maxDurationSec})',
            style: AppTypography.body(size: 13, color: AppColors.muted),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _customCtrl,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            style: AppTypography.body(size: 16),
          ),
        ],
        const SizedBox(height: 18),

        // Room privacy
        Text('Room privacy', style: AppTypography.body(size: 14, weight: FontWeight.w700)),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: _privacy,
          dropdownColor: AppColors.surface,
          items: const [
            DropdownMenuItem(value: 'Private', child: Text('Private')),
            DropdownMenuItem(value: 'Nearby', child: Text('Nearby')),
          ],
          onChanged: (v) {
            if (v != null) setState(() => _privacy = v);
          },
        ),
        const SizedBox(height: 6),
        Text(
          _privacy == 'Private'
              ? 'Invite players using the room code.'
              : 'Make this room discoverable in the Join Room browser.',
          style: AppTypography.body(size: 13, color: AppColors.muted),
        ),
        const SizedBox(height: 16),

        // Summary pill
        PanelCard(
          padding: const EdgeInsets.all(16),
          child: RichText(
            text: TextSpan(
              style: AppTypography.body(size: 14, color: AppColors.muted),
              children: [
                TextSpan(
                  text: modeInfo.name,
                  style: TextStyle(color: modeInfo.color, fontWeight: FontWeight.w700),
                ),
                TextSpan(
                  text: ' · ${formatDurationLabel(_effectiveDuration)} main timer',
                ),
                if (modeInfo.id == GameModeId.invisible)
                  const TextSpan(text: ' · instant Bluetooth proximity pass'),
              ],
            ),
          ),
        ),
        if (c.error.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            c.error,
            style: AppTypography.body(size: 14, color: AppColors.hotSoft),
          ),
        ],
        const SizedBox(height: 18),
        HotButton(
          label: c.busy
              ? 'Saving…'
              : (c.editingRoom ? 'Save Settings' : 'Create Room'),
          icon: c.editingRoom ? 'check' : 'plus',
          onPressed: c.busy
              ? null
              : () => c.submitRoomForm(
                    RoomSetup(
                      mode: _mode,
                      duration: _effectiveDuration,
                      privacy: _privacy,
                    ),
                  ),
        ),
      ],
    );
  }
}
