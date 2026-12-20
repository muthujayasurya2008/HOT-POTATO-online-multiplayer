import 'game_mode.dart';

class HistoryParticipant {
  const HistoryParticipant({
    required this.id,
    required this.name,
    required this.color,
    required this.outcome,
    required this.wasHost,
  });

  final String id;
  final String name;
  final String color;
  final String outcome;
  final bool wasHost;

  factory HistoryParticipant.fromJson(Map<String, dynamic> json) {
    return HistoryParticipant(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Player',
      color: json['color'] as String? ?? '#ff627a',
      outcome: json['outcome'] as String? ?? 'won',
      wasHost: json['wasHost'] as bool? ?? false,
    );
  }
}

class MatchHistoryEntry {
  const MatchHistoryEntry({
    required this.id,
    required this.roomCode,
    required this.mode,
    required this.durationSec,
    required this.playerCount,
    required this.status,
    required this.outcome,
    required this.wasHost,
    required this.bombHolderIds,
    required this.participants,
    required this.startedAt,
    required this.endedAt,
  });

  final String id;
  final String roomCode;
  final GameModeId mode;
  final int durationSec;
  final int playerCount;
  final String status;
  final String outcome;
  final bool wasHost;
  final List<String> bombHolderIds;
  final List<HistoryParticipant> participants;
  final int startedAt;
  final int endedAt;

  factory MatchHistoryEntry.fromJson(Map<String, dynamic> json) {
    final holdersRaw = json['bombHolderIds'] as List? ?? const [];
    final partRaw = json['participants'] as List? ?? const [];
    return MatchHistoryEntry(
      id: json['id'] as String? ?? '',
      roomCode: json['roomCode'] as String? ?? '',
      mode: GameModeIdWire.fromWire(json['mode'] as String?),
      durationSec: (json['durationSec'] as num?)?.toInt() ?? 0,
      playerCount: (json['playerCount'] as num?)?.toInt() ?? 0,
      status: json['status'] as String? ?? 'finished',
      outcome: json['outcome'] as String? ?? 'won',
      wasHost: json['wasHost'] as bool? ?? false,
      bombHolderIds: holdersRaw.map((e) => e.toString()).toList(),
      participants: partRaw
          .whereType<Map<String, dynamic>>()
          .map(HistoryParticipant.fromJson)
          .toList(),
      startedAt: (json['startedAt'] as num?)?.toInt() ?? 0,
      endedAt: (json['endedAt'] as num?)?.toInt() ?? 0,
    );
  }
}
