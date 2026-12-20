import 'package:flutter_test/flutter_test.dart';
import 'package:hot_potato/core/config/app_config.dart';
import 'package:hot_potato/core/utils/formatters.dart';
import 'package:hot_potato/data/services/ble_proximity_service.dart';
import 'package:hot_potato/domain/models/game_mode.dart';
import 'package:hot_potato/domain/models/room_models.dart';

void main() {
  group('Formatters', () {
    test('formatDurationLabel formats minutes and seconds cleanly', () {
      expect(formatDurationLabel(60), '1 min');
      expect(formatDurationLabel(120), '2 min');
      expect(formatDurationLabel(90), '1m 30s');
      expect(formatDurationLabel(45), '45s');
    });

    test('formatClock clamps negative values and pads digits', () {
      expect(formatClock(125), '02:05');
      expect(formatClock(9), '00:09');
      expect(formatClock(-5), '00:00');
    });

    test('normalizeRoomCode strips symbols and uppercases to max 6 chars', () {
      expect(normalizeRoomCode('ab-c12345'), 'ABC123');
      expect(normalizeRoomCode('po ta to'), 'POTATO');
    });
  });

  group('AppConfig', () {
    test('wsUriFromHttp converts http and https to ws and wss', () {
      final ws = AppConfig.wsUriFromHttp('http://10.0.2.2:8787/', 'tok_1');
      expect(ws.scheme, 'ws');
      expect(ws.host, '10.0.2.2');
      expect(ws.port, 8787);
      expect(ws.path, '/ws');
      expect(ws.queryParameters['token'], 'tok_1');

      final wss = AppConfig.wsUriFromHttp('https://api.example.com', 'tok_2');
      expect(wss.scheme, 'wss');
      expect(wss.host, 'api.example.com');
    });
  });

  group('Models & anti-leak parsing', () {
    test('Invisible Bomb MatchState keeps public holders null for non-holder', () {
      final state = MatchState.fromJson({
        'id': 'mch_1',
        'startedAt': 1000,
        'deadline': 61000,
        'secretMode': true,
        'youHoldBomb': false,
        'holdUntil': null,
        'secretReceivedAt': null,
        'retry': false,
        'holders': null,
        'pending': null,
        'passed': null,
      });

      expect(state.secretMode, isTrue);
      expect(state.youHoldBomb, isFalse);
      expect(state.holders, isNull);
      expect(state.holdUntil, isNull);
      expect(state.passed, isNull);
    });

    test('GameModeInfo exposes expected minimum players', () {
      expect(GameModeInfo.classic.minPlayers, 2);
      expect(GameModeInfo.doubleBomb.minPlayers, 3);
      expect(GameModeInfo.invisible.minPlayers, 2);
    });

    test('BleMatchConfig parses valid 8-char opaque beacon tags', () {
      final cfg = BleMatchConfig.fromJson({
        'roomTag': 'a1b2c3d4',
        'myTag': '11223344',
        'rssiThreshold': -45,
        'cooldownMs': 3000,
      });
      expect(cfg.isValid, isTrue);
      expect(cfg.rssiThreshold, -45);
      expect(cfg.cooldownMs, 3000);
    });

    test('ProximityReading serializes BLE with rssi and NFC without rssi', () {
      const ble = ProximityReading(tag: 'aabbccdd', rssi: -42, source: 'ble');
      expect(ble.toJson(), {'tag': 'aabbccdd', 'source': 'ble', 'rssi': -42});

      const nfc = ProximityReading(tag: 'aabbccdd', rssi: 0, source: 'nfc');
      expect(nfc.toJson(), {'tag': 'aabbccdd', 'source': 'nfc'});
    });

    test('RssiSmoother computes median and prunes stale beacons', () {
      final smoother = RssiSmoother(windowMs: 1500, staleMs: 2000);
      smoother.add('aabbccdd', -80, nowMs: 1000);
      smoother.add('aabbccdd', -52, nowMs: 1100);
      smoother.add('aabbccdd', -49, nowMs: 1200);
      final snap = smoother.snapshot(nowMs: 1300);
      expect(snap.length, 1);
      expect(snap.first.rssi, -52);
      expect(smoother.snapshot(nowMs: 4000), isEmpty);
    });

    test('VotingState and DareAssignment parse anonymous voting and outcome cleanly', () {
      final voting = VotingState.fromJson({
        'candidates': ['X', 'Y'],
        'deadline': 50000,
        'totalEligible': 3,
        'votesCast': 1,
        'hasVoted': true,
        'myVote': 'X',
        'canVote': false,
        'isHost': true,
      });
      expect(voting.candidates, ['X', 'Y']);
      expect(voting.votesCast, 1);
      expect(voting.hasVoted, isTrue);
      expect(voting.myVote, 'X');

      final dare = DareAssignment.fromJson({
        'giverId': 'u1',
        'receiverId': 'u2',
        'reason': 'voting',
        'votes': {
          'X': {'playerId': 'u1', 'count': 2},
          'Y': {'playerId': 'u2', 'count': 1},
        },
      });
      expect(dare.giverId, 'u1');
      expect(dare.receiverId, 'u2');
      expect(dare.reason, 'voting');
      expect(dare.voteX?.count, 2);
      expect(dare.voteY?.count, 1);
    });
  });
}
