import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/app_controller.dart';
import '../../domain/models/game_mode.dart';
import '../../domain/models/room_models.dart';
import '../widgets/app_icons.dart';
import '../widgets/bomb_art.dart';
import '../widgets/ui_components.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.ctrl});

  final AppController ctrl;

  @override
  Widget build(BuildContext context) {
    final displayName = ctrl.user?.displayName ?? 'Player One';
    final isWide = MediaQuery.of(context).size.width >= 680;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Greeting row
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 12,
          runSpacing: 12,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(width: 20, height: 2, color: AppColors.hot),
                    const SizedBox(width: 8),
                    Text(
                      'THE PARTY STARTS HERE',
                      style: AppTypography.label(color: AppColors.hot),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'HEY, ${displayName.toUpperCase()}.',
                  style: AppTypography.display(size: isWide ? 60 : 44, height: 0.95),
                ),
              ],
            ),
            if (!ctrl.isAuthenticated)
              HotButton(
                label: 'Log in',
                icon: 'user',
                variant: HotButtonVariant.secondary,
                expand: false,
                onPressed: () => ctrl.go(AppScreen.login),
              ),
          ],
        ),
        const SizedBox(height: 22),

        // Hero Banner ("PASS IT. OR BLOW.")
        Container(
          constraints: const BoxConstraints(minHeight: 336),
          decoration: BoxDecoration(
            color: AppColors.heroBg,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.heroBorder),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFFF4639).withValues(alpha: 0.24),
                blurRadius: 54,
                offset: const Offset(0, 18),
                spreadRadius: -24,
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(0.65, 0.25),
                      radius: 1.0,
                      colors: [
                        Color(0xFF70271B),
                        Color(0xFF35111B),
                        Color(0xFF100D13),
                      ],
                      stops: [0.0, 0.35, 0.78],
                    ),
                  ),
                ),
              ),
              Positioned(
                right: isWide ? -10 : -85,
                bottom: isWide ? -28 : -18,
                child: IgnorePointer(
                  child: BombArt(width: isWide ? 540 : 380),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
                          const Color(0xFF100B13),
                          const Color(0xFF100B13).withValues(alpha: 0.78),
                          Colors.transparent,
                        ],
                        stops: const [0.0, 0.36, 0.75],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 18,
                bottom: 14,
                child: Text(
                  'FIG. 01 / LIVE FUSE',
                  style: AppTypography.mono(
                    size: 11,
                    color: AppColors.heroFig,
                    letterSpacing: 1.8,
                    weight: FontWeight.w500,
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: isWide ? 40 : 20,
                  vertical: isWide ? 36 : 26,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.heroPillBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: AppColors.heroPillBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: AppColors.hot,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(color: AppColors.hotGlow, blurRadius: 9),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'THE MULTIPLAYER PARTY GAME',
                            style: AppTypography.body(
                              size: 11,
                              weight: FontWeight.w700,
                              color: AppColors.heroPillText,
                              letterSpacing: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'PASS IT.',
                      style: AppTypography.display(
                        size: isWide ? 96 : 62,
                        height: 0.84,
                        letterSpacing: -1.0,
                      ),
                    ),
                    ShaderMask(
                      shaderCallback: (bounds) => const LinearGradient(
                        colors: [Color(0xFFFF536D), Color(0xFFFFA450)],
                      ).createShader(bounds),
                      child: Text(
                        'OR BLOW.',
                        style: AppTypography.display(
                          size: isWide ? 96 : 62,
                          height: 0.88,
                          letterSpacing: -1.0,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: isWide ? 320 : 190),
                      child: Text(
                        'The fuse is lit. Pass the bomb before time runs out.',
                        style: AppTypography.body(
                          size: isWide ? 16 : 14,
                          weight: FontWeight.w500,
                          color: AppColors.heroSubtext,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Create Room & Join Room CTA cards
        LayoutBuilder(
          builder: (context, constraints) {
            final sideBySide = constraints.maxWidth >= 560;
            final createCard = _ActionCtaCard(
              title: 'Create Room',
              desc: 'Create a game and invite your friends.',
              icon: 'plus',
              primary: true,
              onTap: () => ctrl.openCreate(),
            );
            final joinCard = _ActionCtaCard(
              title: 'Join Room',
              desc: 'Enter a room code and join your friends.',
              icon: 'enter',
              primary: false,
              onTap: ctrl.openJoin,
            );
            if (sideBySide) {
              return Row(
                children: [
                  Expanded(child: createCard),
                  const SizedBox(width: 14),
                  Expanded(child: joinCard),
                ],
              );
            }
            return Column(
              children: [
                createCard,
                const SizedBox(height: 12),
                joinCard,
              ],
            );
          },
        ),
        const SizedBox(height: 26),

        // Game modes section
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                const AppIcon('bolt', size: 20, color: AppColors.hot),
                const SizedBox(width: 8),
                Text('GAME MODES', style: AppTypography.display(size: 28)),
              ],
            ),
            Text(
              '03 WAYS TO PLAY',
              style: AppTypography.body(
                size: 11,
                weight: FontWeight.w700,
                color: AppColors.muted,
                letterSpacing: 1.6,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final threeCol = constraints.maxWidth >= 680;
            final cards = GameModeInfo.all.map((m) {
              return Material(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  onTap: () => ctrl.openCreate(mode: m.id),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 84),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Row(
                      children: [
                        ModeIconBox(mode: m),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                m.name.toUpperCase(),
                                style: AppTypography.display(size: 23, weight: FontWeight.w700),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                m.hook,
                                style: AppTypography.body(size: 13, color: AppColors.muted),
                              ),
                            ],
                          ),
                        ),
                        const AppIcon('chevron', size: 16, color: AppColors.muted),
                      ],
                    ),
                  ),
                ),
              );
            }).toList();

            if (threeCol) {
              return Row(
                children: [
                  Expanded(child: cards[0]),
                  const SizedBox(width: 12),
                  Expanded(child: cards[1]),
                  const SizedBox(width: 12),
                  Expanded(child: cards[2]),
                ],
              );
            }
            return Column(
              children: [
                cards[0],
                const SizedBox(height: 10),
                cards[1],
                const SizedBox(height: 10),
                cards[2],
              ],
            );
          },
        ),
        const SizedBox(height: 24),

        // Utility navigation
        Container(
          padding: const EdgeInsets.only(top: 12),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: AppColors.line)),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceEvenly,
            spacing: 4,
            runSpacing: 4,
            children: [
              HotButton(
                label: 'How to Play',
                icon: 'book',
                variant: HotButtonVariant.quiet,
                expand: false,
                onPressed: () => ctrl.go(AppScreen.help),
              ),
              HotButton(
                label: 'Game Rules',
                icon: 'rules',
                variant: HotButtonVariant.quiet,
                expand: false,
                onPressed: () => ctrl.go(AppScreen.rules),
              ),
              HotButton(
                label: 'Settings',
                icon: 'settings',
                variant: HotButtonVariant.quiet,
                expand: false,
                onPressed: () => ctrl.openSettings(AppScreen.home),
              ),
              HotButton(
                label: 'About the Game',
                icon: 'info',
                variant: HotButtonVariant.quiet,
                expand: false,
                onPressed: () => ctrl.go(AppScreen.about),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ActionCtaCard extends StatelessWidget {
  const _ActionCtaCard({
    required this.title,
    required this.desc,
    required this.icon,
    required this.primary,
    required this.onTap,
  });

  final String title;
  final String desc;
  final String icon;
  final bool primary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = primary ? AppColors.ink : Colors.white;
    final subFg = primary ? AppColors.ctaPrimaryDesc : AppColors.muted;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          constraints: const BoxConstraints(minHeight: 92),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: primary ? AppColors.ctaPrimaryBorder : AppColors.ctaSecondaryBorder,
            ),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: primary
                  ? const [AppColors.ctaPrimaryStart, AppColors.ctaPrimaryEnd]
                  : const [AppColors.ctaSecondaryStart, AppColors.ctaSecondaryEnd],
            ),
            boxShadow: primary
                ? [
                    BoxShadow(
                      color: const Color(0xFFFF553E).withValues(alpha: 0.42),
                      blurRadius: 32,
                      offset: const Offset(0, 10),
                      spreadRadius: -10,
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: primary
                      ? const Color(0xFF2D0D12).withValues(alpha: 0.14)
                      : AppColors.ctaSecondaryIconBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: primary
                        ? const Color(0xFF19090C).withValues(alpha: 0.22)
                        : AppColors.ctaSecondaryIconBorder,
                  ),
                ),
                child: Center(
                  child: AppIcon(
                    icon,
                    size: 25,
                    color: primary ? AppColors.ink : AppColors.ctaSecondaryIconText,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title.toUpperCase(),
                      style: AppTypography.display(size: 30, color: fg),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      desc,
                      style: AppTypography.body(size: 13, weight: FontWeight.w500, color: subFg),
                    ),
                  ],
                ),
              ),
              AppIcon('arrow', size: 22, color: fg),
            ],
          ),
        ),
      ),
    );
  }
}
