import 'game_mode.dart';

enum AppScreen {
  splash,
  login,
  register,
  forgot,
  home,
  create,
  created,
  join,
  lobby,
  countdown,
  game,
  result,
  profile,
  password,
  history,
  settings,
  connect,
  help,
  rules,
  about,
  issue,
}

enum ConnectionPhase {
  disconnected,
  connecting,
  connected,
  lost,
  reconnecting,
  unavailable,
  failed,
}

enum IssueType { host, closed, player, cancelled, expired, version }

extension IssueCopy on IssueType {
  String get heading {
    switch (this) {
      case IssueType.host:
        return 'Host disconnected';
      case IssueType.closed:
        return 'Room closed';
      case IssueType.player:
        return 'Player disconnected';
      case IssueType.cancelled:
        return 'Match cancelled';
      case IssueType.expired:
        return 'Room code expired';
      case IssueType.version:
        return 'Unsupported app version';
    }
  }

  String get detail {
    switch (this) {
      case IssueType.host:
        return 'The host left before the room could recover. Create a new room or join another game.';
      case IssueType.closed:
        return 'This room is no longer accepting players. Ask for a new code.';
      case IssueType.player:
        return 'A player dropped out and the match dropped below minimum players.';
      case IssueType.cancelled:
        return 'The match ended before a result was recorded.';
      case IssueType.expired:
        return 'This invitation is no longer active. Get a fresh code from the host.';
      case IssueType.version:
        return 'For a live match, all players need to use the same version of HOT POTATO.';
    }
  }

  static IssueType fromReason(String? reason) {
    switch (reason) {
      case 'host':
        return IssueType.host;
      case 'player':
        return IssueType.player;
      case 'expired':
        return IssueType.expired;
      case 'version':
        return IssueType.version;
      case 'cancelled':
        return IssueType.cancelled;
      default:
        return IssueType.closed;
    }
  }
}

class RoomSetup {
  const RoomSetup({
    this.mode = GameModeId.classic,
    this.duration = 120,
    this.privacy = 'Private',
  });

  final GameModeId mode;
  final int duration;
  final String privacy;

  RoomSetup copyWith({GameModeId? mode, int? duration, String? privacy}) {
    return RoomSetup(
      mode: mode ?? this.mode,
      duration: duration ?? this.duration,
      privacy: privacy ?? this.privacy,
    );
  }

  Map<String, dynamic> toJson() => {
        'mode': mode.wire,
        'duration': duration,
        'privacy': privacy,
      };

  factory RoomSetup.fromJson(Map<String, dynamic> json) {
    return RoomSetup(
      mode: GameModeIdWire.fromWire(json['mode'] as String?),
      duration: (json['duration'] as num?)?.toInt() ?? 120,
      privacy: json['privacy'] as String? ?? 'Private',
    );
  }
}

class RoomPlayer {
  const RoomPlayer({
    required this.id,
    required this.name,
    required this.color,
    this.connected = true,
    this.isHost = false,
  });

  final String id;
  final String name;
  final String color;
  final bool connected;
  final bool isHost;

  factory RoomPlayer.fromJson(Map<String, dynamic> json) {
    return RoomPlayer(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Player',
      color: json['color'] as String? ?? '#ff627a',
      connected: json['connected'] as bool? ?? true,
      isHost: json['isHost'] as bool? ?? false,
    );
  }
}

class PendingTransfer {
  const PendingTransfer({
    required this.index,
    required this.to,
    required this.at,
  });

  final int index;
  final String to;
  final int at;

  factory PendingTransfer.fromJson(Map<String, dynamic> json) {
    return PendingTransfer(
      index: (json['index'] as num?)?.toInt() ?? 0,
      to: json['to'] as String? ?? '',
      at: (json['at'] as num?)?.toInt() ?? 0,
    );
  }
}

class PublicPassEvent {
  const PublicPassEvent({
    required this.index,
    required this.from,
    required this.to,
    required this.at,
  });

  final int index;
  final String from;
  final String to;
  final int at;

  factory PublicPassEvent.fromJson(Map<String, dynamic> json) {
    return PublicPassEvent(
      index: (json['index'] as num?)?.toInt() ?? 0,
      from: json['from'] as String? ?? '',
      to: json['to'] as String? ?? '',
      at: (json['at'] as num?)?.toInt() ?? 0,
    );
  }
}

class BleMatchConfig {
  const BleMatchConfig({
    required this.roomTag,
    required this.myTag,
    this.rssiThreshold = -55,
    this.cooldownMs = 3000,
    this.cooldownUntil,
  });

  final String roomTag;
  final String myTag;
  final int rssiThreshold;
  final int cooldownMs;
  final int? cooldownUntil;

  bool get isValid => roomTag.length == 8 && myTag.length == 8;

  factory BleMatchConfig.fromJson(Map<String, dynamic> json) {
    return BleMatchConfig(
      roomTag: json['roomTag'] as String? ?? '',
      myTag: json['myTag'] as String? ?? '',
      rssiThreshold: (json['rssiThreshold'] as num?)?.toInt() ?? -55,
      cooldownMs: (json['cooldownMs'] as num?)?.toInt() ?? 3000,
      cooldownUntil: (json['cooldownUntil'] as num?)?.toInt(),
    );
  }
}

class MatchState {
  const MatchState({
    required this.id,
    required this.startedAt,
    required this.deadline,
    required this.secretMode,
    required this.youHoldBomb,
    this.holdUntil,
    this.secretReceivedAt,
    this.retry = false,
    this.holders,
    this.pending,
    this.passed,
    this.ble,
  });

  final String id;
  final int startedAt;
  final int deadline;
  final bool secretMode;
  final bool youHoldBomb;
  final int? holdUntil;
  final int? secretReceivedAt;
  final bool retry;
  final List<String>? holders;
  final PendingTransfer? pending;
  final PublicPassEvent? passed;
  final BleMatchConfig? ble;

  factory MatchState.fromJson(Map<String, dynamic> json) {
    final holdersRaw = json['holders'];
    return MatchState(
      id: json['id'] as String? ?? '',
      startedAt: (json['startedAt'] as num?)?.toInt() ?? 0,
      deadline: (json['deadline'] as num?)?.toInt() ?? 0,
      secretMode: json['secretMode'] as bool? ?? false,
      youHoldBomb: json['youHoldBomb'] as bool? ?? false,
      holdUntil: (json['holdUntil'] as num?)?.toInt(),
      secretReceivedAt: (json['secretReceivedAt'] as num?)?.toInt(),
      retry: json['retry'] as bool? ?? false,
      holders: holdersRaw is List
          ? holdersRaw.map((e) => e.toString()).toList()
          : null,
      pending: json['pending'] is Map<String, dynamic>
          ? PendingTransfer.fromJson(json['pending'] as Map<String, dynamic>)
          : null,
      passed: json['passed'] is Map<String, dynamic>
          ? PublicPassEvent.fromJson(json['passed'] as Map<String, dynamic>)
          : null,
      ble: json['ble'] is Map<String, dynamic>
          ? BleMatchConfig.fromJson(json['ble'] as Map<String, dynamic>)
          : null,
    );
  }
}

class MatchResultPlayer {
  const MatchResultPlayer({
    required this.id,
    required this.name,
    required this.color,
    required this.outcome,
  });

  final String id;
  final String name;
  final String color;
  final String outcome;

  factory MatchResultPlayer.fromJson(Map<String, dynamic> json) {
    return MatchResultPlayer(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Player',
      color: json['color'] as String? ?? '#ff627a',
      outcome: json['outcome'] as String? ?? 'won',
    );
  }
}

class VotingState {
  const VotingState({
    required this.candidates,
    required this.deadline,
    required this.totalEligible,
    required this.votesCast,
    required this.hasVoted,
    required this.canVote,
    required this.isHost,
    this.myVote,
  });

  final List<String> candidates;
  final int deadline;
  final int totalEligible;
  final int votesCast;
  final bool hasVoted;
  final bool canVote;
  final bool isHost;
  final String? myVote;

  factory VotingState.fromJson(Map<String, dynamic> json) {
    final candRaw = json['candidates'] as List? ?? const ['X', 'Y'];
    return VotingState(
      candidates: candRaw.map((e) => e.toString()).toList(),
      deadline: (json['deadline'] as num?)?.toInt() ?? 0,
      totalEligible: (json['totalEligible'] as num?)?.toInt() ?? 0,
      votesCast: (json['votesCast'] as num?)?.toInt() ?? 0,
      hasVoted: json['hasVoted'] as bool? ?? false,
      canVote: json['canVote'] as bool? ?? false,
      isHost: json['isHost'] as bool? ?? false,
      myVote: json['myVote'] as String?,
    );
  }
}

class VoteCandidateResult {
  const VoteCandidateResult({required this.playerId, required this.count});

  final String playerId;
  final int count;

  factory VoteCandidateResult.fromJson(Map<String, dynamic> json) {
    return VoteCandidateResult(
      playerId: json['playerId'] as String? ?? '',
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }
}

class DareAssignment {
  const DareAssignment({
    required this.receiverId,
    required this.reason,
    this.giverId,
    this.voteX,
    this.voteY,
  });

  final String? giverId;
  final String receiverId;
  final String reason;
  final VoteCandidateResult? voteX;
  final VoteCandidateResult? voteY;

  factory DareAssignment.fromJson(Map<String, dynamic> json) {
    final votesRaw = json['votes'] as Map<String, dynamic>?;
    return DareAssignment(
      giverId: json['giverId'] as String?,
      receiverId: json['receiverId'] as String? ?? '',
      reason: json['reason'] as String? ?? 'none',
      voteX: votesRaw?['X'] is Map<String, dynamic>
          ? VoteCandidateResult.fromJson(votesRaw!['X'] as Map<String, dynamic>)
          : null,
      voteY: votesRaw?['Y'] is Map<String, dynamic>
          ? VoteCandidateResult.fromJson(votesRaw!['Y'] as Map<String, dynamic>)
          : null,
    );
  }
}

class MatchResult {
  const MatchResult({
    required this.matchId,
    required this.roomCode,
    required this.mode,
    required this.duration,
    required this.playerCount,
    required this.startedAt,
    required this.endedAt,
    required this.finalHolderIds,
    required this.players,
    this.safeHolderId,
    this.dare,
  });

  final String matchId;
  final String roomCode;
  final GameModeId mode;
  final int duration;
  final int playerCount;
  final int startedAt;
  final int endedAt;
  final List<String> finalHolderIds;
  final List<MatchResultPlayer> players;
  final String? safeHolderId;
  final DareAssignment? dare;

  factory MatchResult.fromJson(Map<String, dynamic> json) {
    final holdersRaw = json['finalHolderIds'] as List? ?? const [];
    final playersRaw = json['players'] as List? ?? const [];
    return MatchResult(
      matchId: json['matchId'] as String? ?? '',
      roomCode: json['roomCode'] as String? ?? '',
      mode: GameModeIdWire.fromWire(json['mode'] as String?),
      duration: (json['duration'] as num?)?.toInt() ?? 0,
      playerCount: (json['playerCount'] as num?)?.toInt() ?? 0,
      startedAt: (json['startedAt'] as num?)?.toInt() ?? 0,
      endedAt: (json['endedAt'] as num?)?.toInt() ?? 0,
      finalHolderIds: holdersRaw.map((e) => e.toString()).toList(),
      players: playersRaw
          .whereType<Map<String, dynamic>>()
          .map(MatchResultPlayer.fromJson)
          .toList(),
      safeHolderId: json['safeHolderId'] as String?,
      dare: json['dare'] is Map<String, dynamic>
          ? DareAssignment.fromJson(json['dare'] as Map<String, dynamic>)
          : null,
    );
  }
}

class RoomState {
  const RoomState({
    required this.serverTime,
    required this.code,
    required this.hostUserId,
    required this.status,
    required this.maxPlayers,
    required this.setup,
    required this.players,
    this.startsAt,
    this.match,
    this.voting,
    this.lastResult,
  });

  final int serverTime;
  final String code;
  final String hostUserId;
  final String status; // lobby | countdown | active | voting | finished | closed
  final int maxPlayers;
  final RoomSetup setup;
  final int? startsAt;
  final List<RoomPlayer> players;
  final MatchState? match;
  final VotingState? voting;
  final MatchResult? lastResult;

  RoomPlayer? playerById(String id) {
    for (final p in players) {
      if (p.id == id) return p;
    }
    return null;
  }

  factory RoomState.fromJson(Map<String, dynamic> json) {
    final playersRaw = json['players'] as List? ?? const [];
    return RoomState(
      serverTime: (json['serverTime'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
      code: json['code'] as String? ?? '',
      hostUserId: json['hostUserId'] as String? ?? '',
      status: json['status'] as String? ?? 'lobby',
      maxPlayers: (json['maxPlayers'] as num?)?.toInt() ?? 32,
      setup: RoomSetup.fromJson(json['setup'] as Map<String, dynamic>? ?? const {}),
      startsAt: (json['startsAt'] as num?)?.toInt(),
      players: playersRaw
          .whereType<Map<String, dynamic>>()
          .map(RoomPlayer.fromJson)
          .toList(),
      match: json['match'] is Map<String, dynamic>
          ? MatchState.fromJson(json['match'] as Map<String, dynamic>)
          : null,
      voting: json['voting'] is Map<String, dynamic>
          ? VotingState.fromJson(json['voting'] as Map<String, dynamic>)
          : null,
      lastResult: json['lastResult'] is Map<String, dynamic>
          ? MatchResult.fromJson(json['lastResult'] as Map<String, dynamic>)
          : null,
    );
  }
}

class NearbyRoom {
  const NearbyRoom({
    required this.code,
    required this.mode,
    required this.duration,
    required this.playerCount,
    required this.maxPlayers,
    required this.hostName,
  });

  final String code;
  final GameModeId mode;
  final int duration;
  final int playerCount;
  final int maxPlayers;
  final String hostName;

  factory NearbyRoom.fromJson(Map<String, dynamic> json) {
    return NearbyRoom(
      code: json['code'] as String? ?? '',
      mode: GameModeIdWire.fromWire(json['mode'] as String?),
      duration: (json['duration'] as num?)?.toInt() ?? 120,
      playerCount: (json['playerCount'] as num?)?.toInt() ?? 1,
      maxPlayers: (json['maxPlayers'] as num?)?.toInt() ?? 32,
      hostName: json['hostName'] as String? ?? 'Host',
    );
  }
}
