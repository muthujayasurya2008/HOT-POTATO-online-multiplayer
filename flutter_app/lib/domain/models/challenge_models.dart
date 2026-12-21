enum ChallengeType { rapidTap, reaction, math, numberOrder }

extension ChallengeTypeWire on ChallengeType {
  String get wire {
    switch (this) {
      case ChallengeType.rapidTap:
        return 'rapid_tap';
      case ChallengeType.reaction:
        return 'reaction';
      case ChallengeType.math:
        return 'math';
      case ChallengeType.numberOrder:
        return 'number_order';
    }
  }

  String get title {
    switch (this) {
      case ChallengeType.rapidTap:
        return 'Rapid Tap';
      case ChallengeType.reaction:
        return 'Reaction Challenge';
      case ChallengeType.math:
        return 'Math Challenge';
      case ChallengeType.numberOrder:
        return 'Number Order';
    }
  }

  static ChallengeType fromWire(String? raw) {
    switch (raw) {
      case 'reaction':
        return ChallengeType.reaction;
      case 'math':
        return ChallengeType.math;
      case 'number_order':
        return ChallengeType.numberOrder;
      default:
        return ChallengeType.rapidTap;
    }
  }
}

class MathQuestion {
  const MathQuestion({required this.index, required this.prompt});

  final int index;
  final String prompt;

  factory MathQuestion.fromJson(Map<String, dynamic> json) {
    return MathQuestion(
      index: (json['index'] as num?)?.toInt() ?? 0,
      prompt: json['prompt'] as String? ?? '',
    );
  }
}

class ChallengeProgress {
  const ChallengeProgress({
    this.taps = 0,
    this.reactionMs,
    this.falseStarts = 0,
    this.solved = 0,
    this.wrongAttempts = 0,
    this.completed = false,
  });

  final int taps;
  final int? reactionMs;
  final int falseStarts;
  final int solved;
  final int wrongAttempts;
  final bool completed;

  factory ChallengeProgress.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const ChallengeProgress();
    return ChallengeProgress(
      taps: (json['taps'] as num?)?.toInt() ?? 0,
      reactionMs: (json['reactionMs'] as num?)?.toInt(),
      falseStarts: (json['falseStarts'] as num?)?.toInt() ?? 0,
      solved: (json['solved'] as num?)?.toInt() ?? 0,
      wrongAttempts: (json['wrongAttempts'] as num?)?.toInt() ?? 0,
      completed: json['completed'] as bool? ?? false,
    );
  }
}

class ChallengeState {
  const ChallengeState({
    required this.serverTime,
    required this.id,
    required this.type,
    required this.playerIds,
    required this.status,
    required this.startedAt,
    required this.progress,
    this.endedAt,
    this.winnerId,
    this.loserId,
    this.targetTaps = 15,
    this.signalAt,
    this.questions = const [],
    this.numbers = const [],
  });

  final int serverTime;
  final String id;
  final ChallengeType type;
  final List<String> playerIds;
  final String status; // active | finished
  final int startedAt;
  final int? endedAt;
  final String? winnerId;
  final String? loserId;
  final int targetTaps;
  final int? signalAt;
  final List<MathQuestion> questions;
  final List<int> numbers;
  final Map<String, ChallengeProgress> progress;

  bool get isActive => status == 'active';
  bool get isFinished => status == 'finished';

  bool isParticipant(String userId) => playerIds.contains(userId);

  ChallengeProgress progressFor(String userId) =>
      progress[userId] ?? const ChallengeProgress();

  factory ChallengeState.fromJson(Map<String, dynamic> json) {
    final data = json['data'] as Map<String, dynamic>? ?? const {};
    final playerRaw = json['playerIds'] as List? ?? const [];
    final qRaw = data['questions'] as List? ?? const [];
    final nRaw = data['numbers'] as List? ?? const [];
    final progRaw = json['progress'] as Map<String, dynamic>? ?? const {};

    final progMap = <String, ChallengeProgress>{};
    progRaw.forEach((key, value) {
      if (value is Map<String, dynamic>) {
        progMap[key] = ChallengeProgress.fromJson(value);
      }
    });

    return ChallengeState(
      serverTime: (json['serverTime'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
      id: json['id'] as String? ?? '',
      type: ChallengeTypeWire.fromWire(json['type'] as String?),
      playerIds: playerRaw.map((e) => e.toString()).toList(),
      status: json['status'] as String? ?? 'active',
      startedAt: (json['startedAt'] as num?)?.toInt() ?? 0,
      endedAt: (json['endedAt'] as num?)?.toInt(),
      winnerId: json['winnerId'] as String?,
      loserId: json['loserId'] as String?,
      targetTaps: (data['targetTaps'] as num?)?.toInt() ?? 15,
      signalAt: (data['signalAt'] as num?)?.toInt(),
      questions: qRaw
          .whereType<Map<String, dynamic>>()
          .map(MathQuestion.fromJson)
          .toList(),
      numbers: nRaw.map((e) => (e as num).toInt()).toList(),
      progress: progMap,
    );
  }
}
