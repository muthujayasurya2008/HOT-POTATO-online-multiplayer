import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/game_mode.dart';
import '../../domain/models/room_models.dart';
import 'app_icons.dart';
import 'ui_components.dart';

MatchResultPlayer? _findPlayer(MatchResult result, String? id) {
  if (id == null) return null;
  for (final p in result.players) {
    if (p.id == id) return p;
  }
  return null;
}

/// Full-screen Double Bomb post-voting announcement revealing Candidate X and Candidate Y
/// simultaneously on every player's device using the authoritative match result.
class CandidateRevealOverlay extends StatefulWidget {
  const CandidateRevealOverlay({
    super.key,
    required this.result,
    required this.onContinue,
    this.animate = true,
  });

  final MatchResult result;
  final VoidCallback onContinue;
  final bool animate;

  @override
  State<CandidateRevealOverlay> createState() => _CandidateRevealOverlayState();
}

class _CandidateRevealOverlayState extends State<CandidateRevealOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<double> _scale;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.animate
          ? const Duration(milliseconds: 620)
          : Duration.zero,
    );
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _scale = Tween<double>(begin: 0.78, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutBack),
    );
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dare = widget.result.dare;
    final voteX = dare?.voteX;
    final voteY = dare?.voteY;
    final playerX = _findPlayer(widget.result, voteX?.playerId);
    final playerY = _findPlayer(widget.result, voteY?.playerId);
    final isTie = dare?.reason == 'voting_tie';

    return Material(
      color: AppColors.ink,
      child: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.35),
            radius: 1.25,
            colors: [
              Color(0xFF42210E),
              Color(0xFF151018),
              AppColors.ink,
            ],
            stops: [0.0, 0.55, 1.0],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 688),
                child: FadeTransition(
                  opacity: _fade,
                  child: SlideTransition(
                    position: _slide,
                    child: ScaleTransition(
                      scale: _scale,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.orange.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: AppColors.orangeSoft.withValues(alpha: 0.55),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const AppIcon(
                                    'double',
                                    size: 16,
                                    color: AppColors.orangeSoft,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'VOTING COMPLETE',
                                    style: AppTypography.label(
                                      color: AppColors.orangeSoft,
                                      size: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            'DOUBLE BOMB – VOTING RESULTS',
                            textAlign: TextAlign.center,
                            style: AppTypography.display(
                              size: 46,
                              color: Colors.white,
                              height: 0.96,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            isTie
                                ? 'Votes were tied — safe player chosen fairly at random.'
                                : 'The hidden bomb holders have been revealed.',
                            textAlign: TextAlign.center,
                            style: AppTypography.body(
                              size: 14,
                              color: AppColors.muted,
                            ),
                          ),
                          const SizedBox(height: 28),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final sideBySide = constraints.maxWidth >= 500;
                              final cardX = _CandidateCard(
                                label: 'CANDIDATE X',
                                accent: AppColors.orangeSoft,
                                player: playerX,
                                votes: voteX?.count ?? 0,
                                isSafe: dare?.giverId == voteX?.playerId,
                              );
                              final cardY = _CandidateCard(
                                label: 'CANDIDATE Y',
                                accent: AppColors.ghost,
                                player: playerY,
                                votes: voteY?.count ?? 0,
                                isSafe: dare?.giverId == voteY?.playerId,
                              );
                              if (sideBySide) {
                                return Row(
                                  children: [
                                    Expanded(child: cardX),
                                    const SizedBox(width: 14),
                                    Expanded(child: cardY),
                                  ],
                                );
                              }
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  cardX,
                                  const SizedBox(height: 14),
                                  cardY,
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 30),
                          HotButton(
                            label: 'Continue',
                            icon: 'arrow',
                            onPressed: widget.onContinue,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CandidateCard extends StatelessWidget {
  const _CandidateCard({
    required this.label,
    required this.accent,
    required this.player,
    required this.votes,
    required this.isSafe,
  });

  final String label;
  final Color accent;
  final MatchResultPlayer? player;
  final int votes;
  final bool isSafe;

  @override
  Widget build(BuildContext context) {
    final name = player?.name ?? 'Unknown';
    final avatarColor = player?.color ?? '#ff9b48';
    final statusColor = isSafe ? AppColors.mint : AppColors.hot;
    final statusLabel = isSafe ? 'SAFE · DARE GIVER' : 'CAUGHT · DARE RECEIVER';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: accent.withValues(alpha: 0.72),
          width: 1.5,
        ),
        gradient: RadialGradient(
          center: Alignment.topCenter,
          radius: 1.15,
          colors: [
            accent.withValues(alpha: 0.2),
            AppColors.surface,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.22),
            blurRadius: 28,
            offset: const Offset(0, 10),
            spreadRadius: -8,
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            label,
            style: AppTypography.label(color: accent, size: 13),
          ),
          const SizedBox(height: 16),
          PlayerAvatar(name: name, hexColor: avatarColor, size: 64),
          const SizedBox(height: 14),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              name.toUpperCase(),
              textAlign: TextAlign.center,
              maxLines: 1,
              style: AppTypography.display(size: 42, color: Colors.white),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '$votes ${votes == 1 ? 'vote' : 'votes'}',
            style: AppTypography.mono(size: 14, color: AppColors.muted),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: statusColor.withValues(alpha: 0.65)),
            ),
            child: Text(
              statusLabel,
              textAlign: TextAlign.center,
              style: AppTypography.body(
                size: 11,
                weight: FontWeight.w700,
                color: statusColor,
                letterSpacing: 0.9,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-screen Dare Giver announcement shared across Classic, Double Bomb, and Invisible modes.
class DareGiverAnnouncementOverlay extends StatefulWidget {
  const DareGiverAnnouncementOverlay({
    super.key,
    required this.result,
    required this.onContinue,
    this.animate = true,
  });

  final MatchResult result;
  final VoidCallback onContinue;
  final bool animate;

  @override
  State<DareGiverAnnouncementOverlay> createState() =>
      _DareGiverAnnouncementOverlayState();
}

class _DareGiverAnnouncementOverlayState
    extends State<DareGiverAnnouncementOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _bgFade;
  late final Animation<double> _nameScale;
  late final Animation<double> _nameFade;
  late final Animation<double> _ringScale;
  late final Animation<double> _buttonFade;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.animate
          ? const Duration(milliseconds: 850)
          : Duration.zero,
    );
    _bgFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.35, curve: Curves.easeOut),
    );
    _ringScale = Tween<double>(begin: 0.55, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.05, 0.68, curve: Curves.easeOutCubic),
      ),
    );
    _nameScale = Tween<double>(begin: 0.42, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.18, 0.78, curve: Curves.easeOutBack),
      ),
    );
    _nameFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.14, 0.55, curve: Curves.easeOut),
    );
    _buttonFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.62, 1.0, curve: Curves.easeOut),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mode = GameModeInfo.byId(widget.result.mode);
    final dare = widget.result.dare;
    final giver = _findPlayer(widget.result, dare?.giverId);
    final receiver = _findPlayer(widget.result, dare?.receiverId);
    final giverName = giver?.name ?? 'Player';
    final giverColor = giver?.color ?? '#ff526d';

    final accent = mode.color;
    final glowDeep = mode.rgbColor;

    return Material(
      color: AppColors.ink,
      child: FadeTransition(
        opacity: _bgFade,
        child: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: Alignment.center,
              radius: 1.05,
              colors: [
                glowDeep.withValues(alpha: 0.32),
                const Color(0xFF130E18),
                AppColors.ink,
              ],
              stops: const [0.0, 0.55, 1.0],
            ),
          ),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 688),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Mode badge
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: glowDeep.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppIcon(mode.iconName, size: 16, color: accent),
                            const SizedBox(width: 8),
                            Text(
                              mode.name.toUpperCase(),
                              style: AppTypography.label(
                                color: accent,
                                size: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 28),

                      // Required heading
                      Text(
                        'WHO WILL GIVE THE DARE?',
                        textAlign: TextAlign.center,
                        style: AppTypography.display(
                          size: 46,
                          color: Colors.white,
                          height: 0.96,
                        ),
                      ),
                      const SizedBox(height: 36),

                      // Glowing centerpiece with pop-out scale animation
                      Stack(
                        alignment: Alignment.center,
                        children: [
                          ScaleTransition(
                            scale: _ringScale,
                            child: Container(
                              width: 240,
                              height: 240,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: accent.withValues(alpha: 0.35),
                                  width: 2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: glowDeep.withValues(alpha: 0.38),
                                    blurRadius: 68,
                                    spreadRadius: 8,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          FadeTransition(
                            opacity: _nameFade,
                            child: ScaleTransition(
                              scale: _nameScale,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  PlayerAvatar(
                                    name: giverName,
                                    hexColor: giverColor,
                                    size: 84,
                                  ),
                                  const SizedBox(height: 18),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        giverName.toUpperCase(),
                                        textAlign: TextAlign.center,
                                        maxLines: 1,
                                        style: AppTypography.display(
                                          size: 74,
                                          weight: FontWeight.w900,
                                          color: Colors.white,
                                          height: 0.95,
                                        ).copyWith(
                                          shadows: [
                                            Shadow(
                                              color:
                                                  glowDeep.withValues(alpha: 0.7),
                                              blurRadius: 30,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),

                      if (receiver != null) ...[
                        const SizedBox(height: 26),
                        FadeTransition(
                          opacity: _nameFade,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.line),
                            ),
                            child: Text(
                              'Giving a dare to ${receiver.name}',
                              textAlign: TextAlign.center,
                              style: AppTypography.body(
                                size: 14,
                                weight: FontWeight.w600,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 40),

                      FadeTransition(
                        opacity: _buttonFade,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 340),
                          child: HotButton(
                            label: 'Continue',
                            icon: 'arrow',
                            onPressed: widget.onContinue,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
