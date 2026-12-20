import 'package:flutter/material.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/app_controller.dart';
import '../../domain/models/room_models.dart';
import '../widgets/ui_components.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.ctrl});

  final AppController ctrl;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _serverCtrl;
  bool _showAdvanced = false;

  @override
  void initState() {
    super.initState();
    _serverCtrl = TextEditingController(text: widget.ctrl.prefs.serverUrl);
  }

  @override
  void dispose() {
    _serverCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.ctrl;
    final p = c.prefs;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle(
          eyebrow: 'Control panel',
          heading: 'Settings',
          description: 'Preferences are saved locally on this device.',
        ),
        const SizedBox(height: 18),
        PanelCard(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
          child: Column(
            children: [
              ToggleSwitchRow(
                title: 'Sound effects',
                description: 'Last 5-second countdown beep and bomb blast cues.',
                value: p.sound,
                onChanged: (v) => c.updatePrefs(p.copyWith(sound: v)),
              ),
              const Divider(height: 1, color: AppColors.line),
              ToggleSwitchRow(
                title: 'Music',
                description: 'Ambient pulse during the match.',
                value: p.music,
                onChanged: (v) => c.updatePrefs(p.copyWith(music: v)),
              ),
              const Divider(height: 1, color: AppColors.line),
              ToggleSwitchRow(
                title: 'Animations',
                description: 'Enable transfers, entrances and result effects.',
                value: p.animation,
                onChanged: (v) => c.updatePrefs(p.copyWith(animation: v)),
              ),
              const Divider(height: 1, color: AppColors.line),
              ToggleSwitchRow(
                title: 'Private rooms by default',
                description: 'Use invitation codes for new rooms.',
                value: p.privacy,
                onChanged: (v) => c.updatePrefs(p.copyWith(privacy: v)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        HotButton(
          label: 'Connection & Server Status',
          icon: 'bluetooth',
          variant: HotButtonVariant.secondary,
          onPressed: () => c.openConnect(AppScreen.settings),
        ),
        const SizedBox(height: 8),
        HotButton(
          label: 'Player Profile',
          icon: 'user',
          variant: HotButtonVariant.quiet,
          onPressed: () => c.go(AppScreen.profile),
        ),
        const SizedBox(height: 12),

        // Hidden behind an Advanced toggle so regular players never need to enter an IP address.
        PanelCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                onTap: () => setState(() => _showAdvanced = !_showAdvanced),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'ADVANCED / CUSTOM SERVER',
                        style: AppTypography.label(color: AppColors.muted, size: 12),
                      ),
                      Icon(
                        _showAdvanced
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        color: AppColors.muted,
                      ),
                    ],
                  ),
                ),
              ),
              if (_showAdvanced) ...[
                const SizedBox(height: 6),
                TextField(
                  controller: _serverCtrl,
                  keyboardType: TextInputType.url,
                  style: AppTypography.mono(size: 13),
                  decoration: const InputDecoration(
                    hintText: AppConfig.defaultServerUrl,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Only needed for local testing or self-hosting. Leave as default to use the online server.',
                  style: AppTypography.body(size: 12, color: AppColors.muted),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: HotButton(
                        label: 'Save URL',
                        icon: 'check',
                        variant: HotButtonVariant.secondary,
                        onPressed: () async {
                          await c.updatePrefs(p.copyWith(serverUrl: _serverCtrl.text));
                          c.showNotice('Server URL saved.');
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: HotButton(
                        label: 'Test',
                        icon: 'bolt',
                        onPressed: () async {
                          await c.updatePrefs(p.copyWith(serverUrl: _serverCtrl.text));
                          await c.checkServerHealth();
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                HotButton(
                  label: 'Reset to Default Server',
                  variant: HotButtonVariant.quiet,
                  onPressed: () async {
                    _serverCtrl.text = AppConfig.defaultServerUrl;
                    await c.updatePrefs(p.copyWith(serverUrl: AppConfig.defaultServerUrl));
                    c.showNotice('Reset to default online server.');
                  },
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
