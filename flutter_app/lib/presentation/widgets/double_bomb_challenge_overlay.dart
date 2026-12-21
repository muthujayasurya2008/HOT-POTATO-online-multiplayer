import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/challenge_models.dart';
import '../../domain/models/room_models.dart';
import 'app_icons.dart';
import 'ui_components.dart';

/// Synchronized overlay for the four Double Bomb Battle mini-games:
/// 1. Rapid Tap (15 taps)
/// 2. Reaction Challenge (random delay visual signal)
/// 3. Math Challenge (3 identical questions, server validated)
/// 4. Number Order (ascending sequence, server validated)
class DoubleBombChallengeOverlay extends StatefulWidget {
  const DoubleBombChallengeOverlay({
    super.key,
    required this.challenge,
    required this.players,
    required this.viewerId,
    required this.serverClockOffsetMs,
    required this.onAction,
    this.onDismiss,
  });

  final ChallengeState challenge;
  final List<RoomPlayer> players;
  final String viewerId;
  final int serverClockOffsetMs;
  final ValueChanged<Map<String, dynamic>> onAction;
  final VoidCallback? onDismiss;

  @override
  State<DoubleBombChallengeOverlay> createState() =>
      _DoubleBombChallengeOverlayState();
}

class _DoubleBombChallengeOverlayState
    extends State<DoubleBombChallengeOverlay> {
  final _mathCtrl = TextEditingController();
  final List<int> _selectedOrder = [];
  Timer? _signalTimer;
  String? _lastChallengeId;
  String _feedback = '';

  @override
  void initState() {
    super.initState();
    _syncChallenge();
  }

  @override
  void didUpdateWidget(covariant DoubleBombChallengeOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.challenge.id != widget.challenge.id) {
      _syncChallenge();
    }
  }

  void _syncChallenge() {
    if (_lastChallengeId == widget.challenge.id) return;
    _lastChallengeId = widget.challenge.id;
    _mathCtrl.clear();
    _selectedOrder.clear();
    _feedback = '';
    _signalTimer?.cancel();

    if (widget.challenge.type == ChallengeType.reaction &&
        widget.challenge.signalAt != null &&
        widget.challenge.isActive) {
      final nowServer =
          DateTime.now().millisecondsSinceEpoch + widget.serverClockOffsetMs;
      final waitMs = widget.challenge.signalAt! - nowServer;
      if (waitMs > 0) {
        _signalTimer = Timer(Duration(milliseconds: waitMs + 15), () {
          if (mounted) setState(() {});
        });
      }
    }
  }

  @override
  void dispose() {
    _signalTimer?.cancel();
    _mathCtrl.dispose();
    super.dispose();
  }

  String _nameOf(String? id) {
    if (id == null) return 'Player';
    for (final p in widget.players) {
      if (p.id == id) return p.name;
    }
    return 'Player';
  }

  bool get _isSignalLive {
    final sig = widget.challenge.signalAt;
    if (sig == null) return false;
    final nowServer =
        DateTime.now().millisecondsSinceEpoch + widget.serverClockOffsetMs;
    return nowServer >= sig;
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.challenge;
    final me = c.progressFor(widget.viewerId);
    final competing = c.isParticipant(widget.viewerId);
    final oppId = c.playerIds.firstWhere(
      (id) => id != widget.viewerId,
      orElse: () => c.playerIds.first,
    );
    final opp = c.progressFor(oppId);

    return Material(
      color: AppColors.ink.withValues(alpha: 0.96),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: PanelCard(
                padding: const EdgeInsets.all(22),
                borderColor: AppColors.orangeSoft.withValues(alpha: 0.65),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const AppIcon('bolt', size: 18, color: AppColors.orangeSoft),
                        const SizedBox(width: 8),
                        Text(
                          'DOUBLE BOMB CHALLENGE',
                          style: AppTypography.label(
                            color: AppColors.orangeSoft,
                            size: 12,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      c.type.title.toUpperCase(),
                      textAlign: TextAlign.center,
                      style: AppTypography.display(size: 42),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${_nameOf(c.playerIds[0])} vs ${_nameOf(c.playerIds[1])}',
                      textAlign: TextAlign.center,
                      style: AppTypography.body(size: 14, color: AppColors.muted),
                    ),
                    const SizedBox(height: 20),

                    if (c.isFinished) ...[
                      _buildFinishedView(c),
                    ] else if (!competing) ...[
                      Text(
                        'Watching the challenge live…',
                        textAlign: TextAlign.center,
                        style: AppTypography.body(size: 15, color: AppColors.muted),
                      ),
                    ] else ...[
                      switch (c.type) {
                        ChallengeType.rapidTap => _buildRapidTap(c, me, opp, oppId),
                        ChallengeType.reaction => _buildReaction(c, me),
                        ChallengeType.math => _buildMath(c, me, opp, oppId),
                        ChallengeType.numberOrder => _buildNumberOrder(c),
                      },
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFinishedView(ChallengeState c) {
    final won = c.winnerId == widget.viewerId;
    final winnerName = _nameOf(c.winnerId);
    final accent = won ? AppColors.mint : AppColors.orangeSoft;
    return Column(
      children: [
        Text(
          won ? 'YOU WON!' : '$winnerName WON!',
          textAlign: TextAlign.center,
          style: AppTypography.display(size: 48, color: accent),
        ),
        const SizedBox(height: 18),
        if (widget.onDismiss != null)
          HotButton(
            label: 'Continue',
            icon: 'arrow',
            onPressed: widget.onDismiss,
          ),
      ],
    );
  }

  Widget _buildRapidTap(
    ChallengeState c,
    ChallengeProgress me,
    ChallengeProgress opp,
    String oppId,
  ) {
    final target = c.targetTaps;
    final progress = (me.taps / target).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${me.taps} / $target TAPS',
          textAlign: TextAlign.center,
          style: AppTypography.mono(size: 32, color: AppColors.orangeSoft),
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 8,
            backgroundColor: AppColors.line,
            valueColor: const AlwaysStoppedAnimation<Color>(AppColors.orangeSoft),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${_nameOf(oppId)}: ${opp.taps} / $target',
          textAlign: TextAlign.center,
          style: AppTypography.body(size: 13, color: AppColors.muted),
        ),
        const SizedBox(height: 20),
        HotButton(
          label: 'TAP FAST!',
          icon: 'bolt',
          onPressed: () => widget.onAction({'kind': 'tap'}),
        ),
      ],
    );
  }

  Widget _buildReaction(ChallengeState c, ChallengeProgress me) {
    final live = _isSignalLive;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 120,
          decoration: BoxDecoration(
            color: live ? AppColors.mint.withValues(alpha: 0.2) : AppColors.ink,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: live ? AppColors.mint : AppColors.line,
              width: 2,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            live ? 'TAP NOW!' : 'WAIT FOR GREEN…',
            style: AppTypography.display(
              size: 34,
              color: live ? AppColors.mint : AppColors.muted,
            ),
          ),
        ),
        if (me.falseStarts > 0) ...[
          const SizedBox(height: 8),
          Text(
            'Too early! Taps before the signal do not count.',
            textAlign: TextAlign.center,
            style: AppTypography.body(size: 13, color: AppColors.hotSoft),
          ),
        ],
        const SizedBox(height: 16),
        HotButton(
          label: live ? 'TAP NOW' : 'HOLD…',
          variant: live ? HotButtonVariant.primary : HotButtonVariant.secondary,
          onPressed: () => widget.onAction({'kind': 'react'}),
        ),
      ],
    );
  }

  Widget _buildMath(
    ChallengeState c,
    ChallengeProgress me,
    ChallengeProgress opp,
    String oppId,
  ) {
    final total = c.questions.length;
    final idx = me.solved.clamp(0, total > 0 ? total - 1 : 0);
    final q = total > 0 ? c.questions[idx] : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Question ${me.solved + 1} of $total  ·  ${_nameOf(oppId)}: ${opp.solved}/$total',
          textAlign: TextAlign.center,
          style: AppTypography.body(size: 13, color: AppColors.muted),
        ),
        const SizedBox(height: 16),
        if (q != null)
          Text(
            q.prompt,
            textAlign: TextAlign.center,
            style: AppTypography.mono(size: 38, color: Colors.white),
          ),
        const SizedBox(height: 14),
        TextField(
          controller: _mathCtrl,
          keyboardType: const TextInputType.numberWithOptions(signed: true),
          textAlign: TextAlign.center,
          style: AppTypography.mono(size: 24),
          decoration: const InputDecoration(hintText: 'Your answer'),
        ),
        if (_feedback.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            _feedback,
            textAlign: TextAlign.center,
            style: AppTypography.body(size: 13, color: AppColors.hotSoft),
          ),
        ],
        const SizedBox(height: 14),
        HotButton(
          label: 'Submit Answer',
          icon: 'check',
          onPressed: q == null
              ? null
              : () {
                  final parsed = num.tryParse(_mathCtrl.text.trim());
                  if (parsed == null) {
                    setState(() => _feedback = 'Enter a valid number.');
                    return;
                  }
                  setState(() => _feedback = '');
                  widget.onAction({
                    'kind': 'answer',
                    'questionIndex': q.index,
                    'answer': parsed,
                  });
                  _mathCtrl.clear();
                },
        ),
      ],
    );
  }

  Widget _buildNumberOrder(ChallengeState c) {
    final remaining = c.numbers
        .where((n) => !_selectedOrder.contains(n))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Tap numbers from smallest to largest',
          textAlign: TextAlign.center,
          style: AppTypography.body(size: 14, color: AppColors.muted),
        ),
        const SizedBox(height: 14),
        Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.ink,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.line),
          ),
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: _selectedOrder.isEmpty
                ? [
                    Text(
                      'Selected order appears here',
                      style: AppTypography.body(size: 13, color: AppColors.muted),
                    ),
                  ]
                : _selectedOrder
                    .map((n) => Chip(
                          label: Text('$n', style: AppTypography.mono(size: 15)),
                          onDeleted: () => setState(() => _selectedOrder.remove(n)),
                        ))
                    .toList(),
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: remaining
              .map((n) => HotButton(
                    label: '$n',
                    variant: HotButtonVariant.secondary,
                    expand: false,
                    onPressed: () {
                      setState(() => _selectedOrder.add(n));
                      if (_selectedOrder.length == c.numbers.length) {
                        widget.onAction({
                          'kind': 'submit_order',
                          'sequence': List<int>.from(_selectedOrder),
                        });
                      }
                    },
                  ))
              .toList(),
        ),
        const SizedBox(height: 12),
        HotButton(
          label: 'Reset Order',
          variant: HotButtonVariant.quiet,
          onPressed: _selectedOrder.isEmpty
              ? null
              : () => setState(_selectedOrder.clear),
        ),
      ],
    );
  }
}
