import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/repositories/app_controller.dart';
import '../../domain/models/game_mode.dart';
import '../widgets/ui_components.dart';

/// Match History screen styled strictly with the existing HOT POTATO design system.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key, required this.ctrl});

  final AppController ctrl;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle(
          eyebrow: 'Player / Records',
          heading: 'Match history',
          description: 'Completed and cancelled matches recorded by the server.',
        ),
        const SizedBox(height: 18),
        if (ctrl.historyLoading)
          const PanelCard(
            padding: EdgeInsets.all(32),
            child: Center(
              child: CircularProgressIndicator(color: AppColors.hot),
            ),
          )
        else if (ctrl.error.isNotEmpty)
          PanelCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Text(
                  ctrl.error,
                  style: AppTypography.body(size: 14, color: AppColors.hotSoft),
                ),
                const SizedBox(height: 12),
                HotButton(
                  label: 'Retry',
                  variant: HotButtonVariant.secondary,
                  expand: false,
                  onPressed: ctrl.openHistory,
                ),
              ],
            ),
          )
        else if (ctrl.history.isEmpty)
          PanelCard(
            padding: const EdgeInsets.all(28),
            child: Column(
              children: [
                Text(
                  'NO MATCHES YET',
                  style: AppTypography.display(size: 28, color: Colors.white),
                ),
                const SizedBox(height: 6),
                Text(
                  'Finish a multiplayer round to see your results here.',
                  textAlign: TextAlign.center,
                  style: AppTypography.body(size: 14, color: AppColors.muted),
                ),
              ],
            ),
          )
        else
          ...ctrl.history.map((entry) {
            final mode = GameModeInfo.byId(entry.mode);
            final won = entry.outcome == 'won';
            final cancelled = entry.outcome == 'cancelled';
            final badgeColor = cancelled
                ? AppColors.muted
                : won
                    ? AppColors.mint
                    : AppColors.hot;
            final badgeText = cancelled ? 'CANCELLED' : (won ? 'SURVIVED' : 'CAUGHT');

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: PanelCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        ModeIconBox(mode: mode),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                mode.name.toUpperCase(),
                                style: AppTypography.display(size: 22, weight: FontWeight.w700),
                              ),
                              Text(
                                'Room ${entry.roomCode} · ${formatDurationLabel(entry.durationSec)} · ${entry.playerCount} players · ${formatRelativeTime(entry.endedAt)}',
                                style: AppTypography.body(size: 12, color: AppColors.muted),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: badgeColor.withValues(alpha: 0.5)),
                          ),
                          child: Text(
                            badgeText,
                            style: AppTypography.body(
                              size: 11,
                              weight: FontWeight.w700,
                              color: badgeColor,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (entry.bombHolderIds.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.only(top: 10),
                        decoration: const BoxDecoration(
                          border: Border(top: BorderSide(color: AppColors.line)),
                        ),
                        child: Text(
                          'Eliminated: ${entry.participants.where((p) => entry.bombHolderIds.contains(p.id)).map((p) => p.name).join(', ')}',
                          style: AppTypography.body(size: 13, color: AppColors.muted),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}
