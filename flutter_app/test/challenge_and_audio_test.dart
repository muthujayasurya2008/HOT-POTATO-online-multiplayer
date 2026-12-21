import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hot_potato/data/repositories/app_controller.dart';
import 'package:hot_potato/data/services/audio_service.dart';
import 'package:hot_potato/data/services/ble_proximity_service.dart';
import 'package:hot_potato/data/services/storage_service.dart';
import 'package:hot_potato/data/services/ws_client.dart';
import 'package:hot_potato/domain/models/app_prefs.dart';
import 'package:hot_potato/domain/models/challenge_models.dart';
import 'package:hot_potato/domain/models/room_models.dart';
import 'package:hot_potato/presentation/widgets/double_bomb_challenge_overlay.dart';

class _RecordingAudioService extends AudioService {
  int transferSuccessCalls = 0;
  int countdownCalls = 0;
  int blastCalls = 0;

  @override
  Future<void> playTransferSuccess({required bool soundEnabled}) async {
    if (soundEnabled) transferSuccessCalls += 1;
  }

  @override
  Future<void> playCountdownBeep({
    required bool soundEnabled,
    bool isFinalSecond = false,
  }) async {
    if (soundEnabled) countdownCalls += 1;
  }

  @override
  Future<void> playBombBlast({required bool soundEnabled}) async {
    if (soundEnabled) blastCalls += 1;
  }
}

class _FakeWsClient extends WsClient {
  final _eventCtrl = StreamController<WsEvent>.broadcast();
  final _connCtrl = StreamController<bool>.broadcast();

  @override
  Stream<WsEvent> get events => _eventCtrl.stream;
  @override
  Stream<bool> get connectionChanges => _connCtrl.stream;
  void emitEvent(WsEvent e) => _eventCtrl.add(e);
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

class _FakeStorageService extends StorageService {
  @override
  Future<String?> readToken() async => null;
  @override
  Future<void> writeToken(String token) async {}
  @override
  Future<void> clearToken() async {}
  @override
  Future<AppPrefs> loadPrefs() async =>
      const AppPrefs(sound: true, animation: false);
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

void main() {
  test('BOMB_TRANSFER_SUCCESS triggers transfer beep once per unique transferId and never duplicates', () async {
    final ws = _FakeWsClient();
    final audio = _RecordingAudioService();
    final ctrl = AppController(
      ws: ws,
      storage: _FakeStorageService(),
      audio: audio,
      ble: _FakeBleService(),
    );
    await ctrl.init();

    // First transfer event plays once.
    ws.emitEvent(const WsEvent(
      type: AudioService.transferSuccessEvent,
      payload: {'transferId': 'txf_1', 'roomCode': 'ABC123', 'slotIdx': 0, 'role': 'sender'},
    ));
    await Future<void>.delayed(Duration.zero);
    expect(audio.transferSuccessCalls, 1);

    // Duplicate event for same transferId MUST NOT replay.
    ws.emitEvent(const WsEvent(
      type: AudioService.transferSuccessEvent,
      payload: {'transferId': 'txf_1', 'roomCode': 'ABC123', 'slotIdx': 0, 'role': 'sender'},
    ));
    await Future<void>.delayed(Duration.zero);
    expect(audio.transferSuccessCalls, 1);

    // New transferId plays again.
    ws.emitEvent(const WsEvent(
      type: AudioService.transferSuccessEvent,
      payload: {'transferId': 'txf_2', 'roomCode': 'ABC123', 'slotIdx': 0, 'role': 'receiver'},
    ));
    await Future<void>.delayed(Duration.zero);
    expect(audio.transferSuccessCalls, 2);

    // Countdown and blast counters remain unaffected.
    expect(audio.countdownCalls, 0);
    expect(audio.blastCalls, 0);

    // Invisible Bomb mode must suppress transfer confirmation beep even if an event arrives.
    ws.emitEvent(const WsEvent(
      type: 'room_state',
      payload: {
        'serverTime': 10000,
        'code': 'ABC123',
        'hostUserId': 'u1',
        'status': 'active',
        'maxPlayers': 8,
        'setup': {'mode': 'invisible', 'duration': 60, 'privacy': 'Private'},
        'players': [
          {'id': 'u1', 'name': 'Nova', 'color': '#ff627a', 'connected': true, 'isHost': true},
          {'id': 'u2', 'name': 'Pixel', 'color': '#ff9b48', 'connected': true, 'isHost': false},
        ],
        'match': {
          'id': 'm_inv',
          'startedAt': 1000,
          'deadline': 61000,
          'secretMode': true,
          'youHoldBomb': true,
        },
      },
    ));
    await Future<void>.delayed(Duration.zero);
    ws.emitEvent(const WsEvent(
      type: AudioService.transferSuccessEvent,
      payload: {'transferId': 'txf_inv_1', 'roomCode': 'ABC123', 'slotIdx': 0, 'role': 'sender'},
    ));
    await Future<void>.delayed(Duration.zero);
    expect(audio.transferSuccessCalls, 2);

    ctrl.dispose();
  });

  testWidgets('All 4 Double Bomb mini-game views render cleanly and emit valid actions', (tester) async {
    const players = [
      RoomPlayer(id: 'u1', name: 'Nova', color: '#ff627a'),
      RoomPlayer(id: 'u2', name: 'Pixel', color: '#ff9b48'),
    ];
    final actions = <Map<String, dynamic>>[];

    Widget mount(ChallengeState state) => MaterialApp(
          home: DoubleBombChallengeOverlay(
            challenge: state,
            players: players,
            viewerId: 'u1',
            serverClockOffsetMs: 0,
            onAction: actions.add,
          ),
        );

    // 1. Rapid Tap
    await tester.pumpWidget(mount(ChallengeState.fromJson({
      'id': 'c1',
      'type': 'rapid_tap',
      'playerIds': ['u1', 'u2'],
      'status': 'active',
      'startedAt': 1000,
      'data': {'targetTaps': 15},
      'progress': {'u1': {'taps': 3}, 'u2': {'taps': 2}},
    })));
    expect(find.text('RAPID TAP'), findsOneWidget);
    expect(find.text('3 / 15 TAPS'), findsOneWidget);
    await tester.tap(find.text('TAP FAST!'));
    expect(actions.last['kind'], 'tap');

    // 2. Reaction Challenge (waiting signal in future)
    final futureSignal = DateTime.now().millisecondsSinceEpoch + 30000;
    await tester.pumpWidget(mount(ChallengeState.fromJson({
      'id': 'c2',
      'type': 'reaction',
      'playerIds': ['u1', 'u2'],
      'status': 'active',
      'startedAt': 1000,
      'data': {'signalAt': futureSignal},
      'progress': {'u1': {'falseStarts': 0}, 'u2': {'falseStarts': 0}},
    })));
    expect(find.text('REACTION CHALLENGE'), findsOneWidget);
    expect(find.text('WAIT FOR GREEN…'), findsOneWidget);
    await tester.tap(find.text('HOLD…'));
    expect(actions.last['kind'], 'react');

    // 3. Math Challenge
    await tester.pumpWidget(mount(ChallengeState.fromJson({
      'id': 'c3',
      'type': 'math',
      'playerIds': ['u1', 'u2'],
      'status': 'active',
      'startedAt': 1000,
      'data': {
        'questionCount': 3,
        'questions': [
          {'index': 0, 'prompt': '7 + 5 = ?'},
          {'index': 1, 'prompt': '9 - 3 = ?'},
          {'index': 2, 'prompt': '4 × 6 = ?'},
        ],
      },
      'progress': {'u1': {'solved': 0}, 'u2': {'solved': 0}},
    })));
    expect(find.text('MATH CHALLENGE'), findsOneWidget);
    expect(find.text('7 + 5 = ?'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '12');
    await tester.tap(find.text('Submit Answer'));
    expect(actions.last, {'kind': 'answer', 'questionIndex': 0, 'answer': 12});

    // 4. Number Order
    await tester.pumpWidget(mount(ChallengeState.fromJson({
      'id': 'c4',
      'type': 'number_order',
      'playerIds': ['u1', 'u2'],
      'status': 'active',
      'startedAt': 1000,
      'data': {'numbers': [30, 10, 20]},
      'progress': {'u1': {'completed': false}, 'u2': {'completed': false}},
    })));
    expect(find.text('NUMBER ORDER'), findsOneWidget);
    await tester.tap(find.text('10'));
    await tester.pump();
    await tester.tap(find.text('20'));
    await tester.pump();
    await tester.tap(find.text('30'));
    await tester.pump();
    expect(actions.last, {'kind': 'submit_order', 'sequence': [10, 20, 30]});
  });
}
