import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/repositories/app_controller.dart';
import '../../domain/models/game_mode.dart';
import '../../domain/models/room_models.dart';
import '../widgets/app_icons.dart';
import '../widgets/ui_components.dart';

class ResultScreen extends StatelessWidget {
  const ResultScreen({super.key, required this.ctrl});

  final AppController ctrl;

  @override
  Widget build(BuildContext context) {
    final room = ctrl.room;
    final meId = ctrl.user?.id ?? '';
    if (room == null) return const SizedBox.shrink();

    // Double Bomb Scenario A: Anonymous hidden voting before revealing holders.
    if (room.status == 'voting' && room.voting != null) {
      final voting = room.voting!;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelCard(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Text(
                  'DOUBLE BOMB / HIDDEN VOTE',
                  style: AppTypography.label(color: AppColors.orangeSoft),
                ),
                const SizedBox(height: 12),
                Text(
                  'WHO IS SAFE?',
                  textAlign: TextAlign.center,
                  style: AppTypography.display(size: 46, height: 0.96),
                ),
                const SizedBox(height: 8),
                Text(
                  'Higher votes = SAFE & Dare Giver. Lower votes = Dare Receiver.',
                  textAlign: TextAlign.center,
                  style: AppTypography.body(size: 14, color: AppColors.muted),
                ),
                const SizedBox(height: 16),
                Text(
                  '${voting.votesCast} / ${voting.totalEligible} votes cast',
                  style: AppTypography.mono(size: 14, color: AppColors.orangeSoft),
                ),
                const SizedBox(height: 18),
                if (voting.canVote) ...[
                  HotButton(
                    label: 'Vote Candidate X',
                    icon: 'check',
                    onPressed: ctrl.busy ? null : () => ctrl.castVote('X'),
                  ),
                  const SizedBox(height: 10),
                  HotButton(
                    label: 'Vote Candidate Y',
                    icon: 'check',
                    variant: HotButtonVariant.secondary,
                    onPressed: ctrl.busy ? null : () => ctrl.castVote('Y'),
                  ),
                ] else
                  Text(
                    voting.hasVoted
                        ? 'Vote locked for Candidate ${voting.myVote ?? ''}. Waiting for other players…'
                        : 'You are one of the bomb holders. Waiting for the hidden vote…',
                    textAlign: TextAlign.center,
                    style: AppTypography.body(size: 14, color: AppColors.muted),
                  ),
                if (voting.isHost) ...[
                  const SizedBox(height: 16),
                  HotButton(
                    label: 'End Voting & Reveal',
                    icon: 'bolt',
                    variant: HotButtonVariant.quiet,
                    onPressed: ctrl.busy ? null : ctrl.finalizeVote,
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    }

    final result = room.lastResult;
    if (result == null) return const SizedBox.shrink();

    final mode = GameModeInfo.byId(result.mode);
    final lost = result.finalHolderIds.contains(meId);
    final accent = lost ? AppColors.hot : AppColors.mint;
    final dare = result.dare;
    MatchResultPlayer? findResultPlayer(String? id) {
      if (id == null) return null;
      for (final p in result.players) {
        if (p.id == id) return p;
      }
      return null;
    }

    final giver = findResultPlayer(dare?.giverId);
    final receiver = findResultPlayer(dare?.receiverId);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: lost ? AppColors.loseBorder : AppColors.winBorder,
            ),
            gradient: RadialGradient(
              center: Alignment.topCenter,
              radius: 1.0,
              colors: lost
                  ? const [AppColors.loseGlowTop, AppColors.loseGlowBottom]
                  : const [AppColors.winGlowTop, AppColors.winGlowBottom],
            ),
          ),
          child: Column(
            children: [
              Text(
                "TIME'S UP / ${mode.name.toUpperCase()}",
                style: AppTypography.label(color: accent),
              ),
              const SizedBox(height: 18),
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: accent, width: 3),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.42),
                      blurRadius: 42,
                    ),
                  ],
                ),
                child: Center(
                  child: AppIcon(lost ? 'bolt' : 'trophy', size: 48, color: accent),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                lost ? 'YOU GOT CAUGHT!' : 'YOU SURVIVED!',
                textAlign: TextAlign.center,
                style: AppTypography.display(size: 56, height: 0.96),
              ),
              const SizedBox(height: 10),
              Text(
                '${formatDurationLabel(result.duration)} match · ${result.playerCount} players',
                style: AppTypography.body(size: 15, color: AppColors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        PanelCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                mode.id == GameModeId.invisible
                    ? 'SECRET HOLDER REVEALED'
                    : 'FINAL BOMB HOLDERS',
                style: AppTypography.label(color: AppColors.muted),
              ),
              const SizedBox(height: 12),
              ...result.finalHolderIds.map((id) {
                final matches = result.players.where((item) => item.id == id);
                if (matches.isEmpty) return const SizedBox.shrink();
                final p = matches.first;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      PlayerAvatar(name: p.name, hexColor: p.color),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          p.name,
                          style: AppTypography.body(size: 15, weight: FontWeight.w700),
                        ),
                      ),
                      Text(
                        'Eliminated',
                        style: AppTypography.body(
                          size: 14,
                          weight: FontWeight.w700,
                          color: AppColors.hot,
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
        if (dare != null && receiver != null) ...[
          const SizedBox(height: 14),
          PanelCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'DARE ASSIGNMENT',
                  style: AppTypography.label(color: AppColors.muted),
                ),
                const SizedBox(height: 10),
                Text(
                  giver != null
                      ? '${giver.name} gives a dare to ${receiver.name}'
                      : 'Dare Receiver: ${receiver.name}',
                  style: AppTypography.body(size: 15, weight: FontWeight.w700),
                ),
                if (dare.voteX != null && dare.voteY != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Hidden vote — X: ${dare.voteX!.count}, Y: ${dare.voteY!.count}${dare.reason == 'voting_tie' ? ' (tie broken randomly)' : ''}',
                    style: AppTypography.body(size: 13, color: AppColors.muted),
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        PlayerGrid(
          players: room.players,
          viewerId: meId,
          hostId: room.hostUserId,
        ),
        const SizedBox(height: 16),
        HotButton(
          label: 'Play Again',
          icon: 'bolt',
          onPressed: ctrl.returnToLobbyForRematch,
        ),
        const SizedBox(height: 10),
        HotButton(
          label: 'Return Home',
          variant: HotButtonVariant.secondary,
          onPressed: () => ctrl.leaveRoom(),
        ),
      ],
    );
  }
}
