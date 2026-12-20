import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/app_controller.dart';
import '../../domain/models/room_models.dart';
import '../widgets/ui_components.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.ctrl});

  final AppController ctrl;

  @override
  Widget build(BuildContext context) {
    final user = ctrl.user;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle(eyebrow: 'Player / Account', heading: 'Profile'),
        const SizedBox(height: 18),
        PanelCard(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              PlayerAvatar(
                name: user?.displayName ?? 'Player One',
                hexColor: user?.avatarColor ?? '#ff627a',
                size: 48,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user?.displayName ?? 'Guest Player',
                      style: AppTypography.body(size: 17, weight: FontWeight.w700),
                    ),
                    Text(
                      user != null ? 'Registered account' : 'Not signed in',
                      style: AppTypography.body(size: 14, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (user != null) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _StatTile(
                  label: 'MATCHES',
                  value: '${user.stats.totalMatches}',
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatTile(
                  label: 'WINS',
                  value: '${user.stats.wins}',
                  color: AppColors.mint,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatTile(
                  label: 'LOSSES',
                  value: '${user.stats.losses}',
                  color: AppColors.hot,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          HotButton(
            label: 'Match History',
            icon: 'clock',
            onPressed: ctrl.openHistory,
          ),
          const SizedBox(height: 10),
          HotButton(
            label: 'Change Password',
            variant: HotButtonVariant.secondary,
            onPressed: () => ctrl.go(AppScreen.password),
          ),
          const SizedBox(height: 10),
          HotButton(
            label: 'Log Out',
            variant: HotButtonVariant.secondary,
            onPressed: ctrl.busy ? null : ctrl.logout,
          ),
        ] else ...[
          const SizedBox(height: 16),
          HotButton(
            label: 'Log In or Create Account',
            icon: 'user',
            onPressed: () => ctrl.go(AppScreen.login),
          ),
        ],
        const SizedBox(height: 10),
        HotButton(
          label: 'Open Settings',
          icon: 'settings',
          variant: HotButtonVariant.quiet,
          onPressed: () => ctrl.openSettings(AppScreen.profile),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return PanelCard(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      child: Column(
        children: [
          Text(
            value,
            style: AppTypography.display(size: 36, color: color, height: 1.0),
          ),
          const SizedBox(height: 4),
          Text(label, style: AppTypography.label(color: AppColors.muted, size: 11)),
        ],
      ),
    );
  }
}
