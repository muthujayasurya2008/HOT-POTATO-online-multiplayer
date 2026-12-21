import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hot_potato/data/repositories/app_controller.dart';
import 'package:hot_potato/data/services/audio_service.dart';
import 'package:hot_potato/data/services/ble_proximity_service.dart';
import 'package:hot_potato/data/services/storage_service.dart';
import 'package:hot_potato/data/services/ws_client.dart';
import 'package:hot_potato/domain/models/app_prefs.dart';
import 'package:hot_potato/presentation/app_shell.dart';

class _FakeWsClient extends WsClient {
  final _eventCtrl = StreamController<WsEvent>.broadcast();
  final _connCtrl = StreamController<bool>.broadcast();

  @override
  Stream<WsEvent> get events => _eventCtrl.stream;

  @override
  Stream<bool> get connectionChanges => _connCtrl.stream;

  void emitEvent(WsEvent event) => _eventCtrl.add(event);

  @override
  void connect(String serverUrl, String token) {}

  @override
  void disconnect() {}

  @override
  void send(String type, {Map<String, dynamic>? payload, String? requestId}) {}

  @override
  void dispose() {
    _eventCtrl.close();
    _connCtrl.close();
  }
}

class _SilentAudioService extends AudioService {
  const _SilentAudioService();
  @override
  Future<void> playCountdownBeep({
    required bool soundEnabled,
    bool isFinalSecond = false,
  }) async {}
  @override
  Future<void> playBombBlast({required bool soundEnabled}) async {}
}

class _FakeStorageService extends StorageService {
  @override
  Future<String?> readToken() async => null;

  @override
  Future<void> writeToken(String token) async {}

  @override
  Future<void> clearToken() async {}

  @override
  Future<AppPrefs> loadPrefs() async =>
      const AppPrefs(animation: false, sound: false);

  @override
  Future<void> savePrefs(AppPrefs prefs) async {}
}

class _FakeBleService extends BleProximityService {
  final _s = StreamController<BleStatusUpdate>.broadcast();
  final _r = StreamController<List<ProximityReading>>.broadcast();
  final _n = StreamController<ProximityReading>.broadcast();

  @override
  Stream<BleStatusUpdate> get statusChanges => _s.stream;
  @override
  Stream<List<ProximityReading>> get reports => _r.stream;
  @override
  Stream<ProximityReading> get nfcTaps => _n.stream;
  @override
  Future<BleStatusUpdate> checkStatus() async => const BleStatusUpdate(
        status: BleStatus.ready,
        message: 'Ready',
      );
  @override
  Future<void> stop() async {}
  @override
  void dispose() {
    _s.close();
    _r.close();
    _n.close();
  }
}

Map<String, dynamic> _roomPayload({
  required String status,
  required String mode,
  Map<String, dynamic>? voting,
  Map<String, dynamic>? lastResult,
}) {
  return {
    'serverTime': 10000,
    'code': 'ABC123',
    'hostUserId': 'u1',
    'status': status,
    'maxPlayers': 8,
    'setup': {'mode': mode, 'duration': 60, 'privacy': 'Private'},
    'players': [
      {'id': 'u1', 'name': 'Nova', 'color': '#ff627a', 'connected': true, 'isHost': true},
      {'id': 'u2', 'name': 'Pixel', 'color': '#ff9b48', 'connected': true, 'isHost': false},
      {'id': 'u3', 'name': 'Jinx', 'color': '#76e9c1', 'connected': true, 'isHost': false},
    ],
    'voting': voting,
    'lastResult': lastResult,
  };
}

Map<String, dynamic> _resultPayload({
  required String matchId,
  required String mode,
  required String giverId,
  required String receiverId,
  Map<String, dynamic>? votes,
  String reason = 'most_sessions',
}) {
  return {
    'matchId': matchId,
    'roomCode': 'ABC123',
    'mode': mode,
    'duration': 60,
    'playerCount': 3,
    'startedAt': 1000,
    'endedAt': 61000,
    'finalHolderIds': [receiverId],
    'safeHolderId': votes != null ? giverId : null,
    'dare': {
      'giverId': giverId,
      'receiverId': receiverId,
      'reason': reason,
      'votes': votes,
    },
    'players': [
      {'id': 'u1', 'name': 'Nova', 'color': '#ff627a', 'outcome': receiverId == 'u1' ? 'lost' : 'won'},
      {'id': 'u2', 'name': 'Pixel', 'color': '#ff9b48', 'outcome': receiverId == 'u2' ? 'lost' : 'won'},
      {'id': 'u3', 'name': 'Jinx', 'color': '#76e9c1', 'outcome': receiverId == 'u3' ? 'lost' : 'won'},
    ],
  };
}

Widget _wrap(AppController ctrl) {
  return MaterialApp(
    home: ListenableBuilder(
      listenable: ctrl,
      builder: (_, __) => AppShell(ctrl: ctrl),
    ),
  );
}

void main() {
  late _FakeWsClient ws;
  late AppController ctrl;

  setUp(() async {
    ws = _FakeWsClient();
    ctrl = AppController(
      ws: ws,
      storage: _FakeStorageService(),
      audio: const _SilentAudioService(),
      ble: _FakeBleService(),
    );
    await ctrl.init();
  });

  tearDown(() {
    ctrl.dispose();
  });

  testWidgets('Test 1: Classic Mode shows full-screen Dare Giver announcement then ResultScreen without corner card', (tester) async {
    await tester.pumpWidget(_wrap(ctrl));

    ws.emitEvent(WsEvent(
      type: 'match_result',
      payload: _roomPayload(
        status: 'finished',
        mode: 'classic',
        lastResult: _resultPayload(
          matchId: 'm_classic_1',
          mode: 'classic',
          giverId: 'u1',
          receiverId: 'u2',
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('WHO WILL GIVE THE DARE?'), findsOneWidget);
    expect(find.text('NOVA'), findsOneWidget);
    expect(find.text('Giving a dare to Pixel'), findsOneWidget);
    expect(find.text('DARE ASSIGNMENT'), findsNothing);

    // Duplicate event with same matchId must NOT re-open overlay after Continue.
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('WHO WILL GIVE THE DARE?'), findsNothing);
    expect(find.text('Play Again'), findsOneWidget);
    expect(find.text('DARE ASSIGNMENT'), findsNothing);

    ws.emitEvent(WsEvent(
      type: 'match_result',
      payload: _roomPayload(
        status: 'finished',
        mode: 'classic',
        lastResult: _resultPayload(
          matchId: 'm_classic_1',
          mode: 'classic',
          giverId: 'u1',
          receiverId: 'u2',
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('WHO WILL GIVE THE DARE?'), findsNothing);
    expect(find.text('Play Again'), findsOneWidget);
  });

  testWidgets('Test 2 & 3: Double Bomb hides names during voting, then announces Candidate X & Y, then Dare Giver', (tester) async {
    await tester.pumpWidget(_wrap(ctrl));

    // Active voting: actual names MUST NOT be revealed.
    ws.emitEvent(WsEvent(
      type: 'room_state',
      payload: _roomPayload(
        status: 'voting',
        mode: 'double',
        voting: {
          'candidates': ['X', 'Y'],
          'deadline': 999999999999,
          'totalEligible': 1,
          'votesCast': 0,
          'hasVoted': false,
          'canVote': true,
          'isHost': true,
        },
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Vote Candidate X'), findsOneWidget);
    expect(find.text('Vote Candidate Y'), findsOneWidget);
    expect(find.text('DOUBLE BOMB – VOTING RESULTS'), findsNothing);
    expect(find.text('NOVA'), findsNothing);
    expect(find.text('PIXEL'), findsNothing);

    // Voting completed: Candidate X = Nova (2 votes, SAFE/Giver), Candidate Y = Pixel (1 vote, CAUGHT/Receiver).
    ws.emitEvent(WsEvent(
      type: 'match_result',
      payload: _roomPayload(
        status: 'finished',
        mode: 'double',
        lastResult: _resultPayload(
          matchId: 'm_double_1',
          mode: 'double',
          giverId: 'u1',
          receiverId: 'u2',
          reason: 'voting',
          votes: {
            'X': {'playerId': 'u1', 'count': 2},
            'Y': {'playerId': 'u2', 'count': 1},
          },
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('DOUBLE BOMB – VOTING RESULTS'), findsOneWidget);
    expect(find.text('CANDIDATE X'), findsOneWidget);
    expect(find.text('CANDIDATE Y'), findsOneWidget);
    expect(find.text('NOVA'), findsOneWidget);
    expect(find.text('PIXEL'), findsOneWidget);
    expect(find.text('2 votes'), findsOneWidget);
    expect(find.text('1 vote'), findsOneWidget);
    expect(find.text('SAFE · DARE GIVER'), findsOneWidget);
    expect(find.text('CAUGHT · DARE RECEIVER'), findsOneWidget);

    // Continue -> Dare Giver full-screen announcement.
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('DOUBLE BOMB – VOTING RESULTS'), findsNothing);
    expect(find.text('WHO WILL GIVE THE DARE?'), findsOneWidget);
    expect(find.text('NOVA'), findsOneWidget);

    // Continue -> existing ResultScreen summary.
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('WHO WILL GIVE THE DARE?'), findsNothing);
    expect(find.text('Play Again'), findsOneWidget);
    expect(find.text('DARE ASSIGNMENT'), findsNothing);

    // New round with different candidates must NOT show stale names from round 1.
    ws.emitEvent(WsEvent(
      type: 'match_result',
      payload: _roomPayload(
        status: 'finished',
        mode: 'double',
        lastResult: _resultPayload(
          matchId: 'm_double_2',
          mode: 'double',
          giverId: 'u3',
          receiverId: 'u1',
          reason: 'voting_tie',
          votes: {
            'X': {'playerId': 'u3', 'count': 1},
            'Y': {'playerId': 'u1', 'count': 1},
          },
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('DOUBLE BOMB – VOTING RESULTS'), findsOneWidget);
    expect(find.text('JINX'), findsOneWidget);
    expect(find.text('NOVA'), findsOneWidget);
    expect(find.text('PIXEL'), findsNothing);
    expect(ctrl.announcementStage, ResultAnnouncementStage.candidateReveal);
  });

  testWidgets('Test 4: Invisible Mode & Double Bomb same-holder skip candidate reveal and open Dare Giver directly', (tester) async {
    await tester.pumpWidget(_wrap(ctrl));

    ws.emitEvent(WsEvent(
      type: 'match_result',
      payload: _roomPayload(
        status: 'finished',
        mode: 'invisible',
        lastResult: _resultPayload(
          matchId: 'm_inv_1',
          mode: 'invisible',
          giverId: 'u3',
          receiverId: 'u1',
          reason: 'previous_holder',
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('DOUBLE BOMB – VOTING RESULTS'), findsNothing);
    expect(find.text('WHO WILL GIVE THE DARE?'), findsOneWidget);
    expect(find.text('JINX'), findsOneWidget);
    expect(find.text('Giving a dare to Nova'), findsOneWidget);

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Play Again'), findsOneWidget);
    expect(find.text('SECRET HOLDER REVEALED'), findsOneWidget);
    expect(find.text('DARE ASSIGNMENT'), findsNothing);
  });

  testWidgets('Test 4b: Double Bomb same-holder skips candidate reveal and opens Dare Giver directly', (tester) async {
    await tester.pumpWidget(_wrap(ctrl));

    ws.emitEvent(WsEvent(
      type: 'match_result',
      payload: _roomPayload(
        status: 'finished',
        mode: 'double',
        lastResult: _resultPayload(
          matchId: 'm_double_same_1',
          mode: 'double',
          giverId: 'u2',
          receiverId: 'u1',
          reason: 'most_sessions',
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('DOUBLE BOMB – VOTING RESULTS'), findsNothing);
    expect(find.text('WHO WILL GIVE THE DARE?'), findsOneWidget);
    expect(find.text('PIXEL'), findsOneWidget);
    expect(find.text('Giving a dare to Nova'), findsOneWidget);

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Play Again'), findsOneWidget);
    expect(find.text('DARE ASSIGNMENT'), findsNothing);
  });
}
