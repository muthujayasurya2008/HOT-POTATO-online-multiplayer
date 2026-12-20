import 'dart:async';
import 'package:flutter/services.dart';

enum BleStatus {
  unknown,
  ready,
  active,
  permissionNeeded,
  permissionDenied,
  bluetoothOff,
  unsupportedAdvertise,
  unsupported,
  error,
}

enum NfcState { unknown, enabled, disabled, unsupported }

BleStatus parseBleStatus(String? raw) {
  switch (raw) {
    case 'ready':
      return BleStatus.ready;
    case 'active':
      return BleStatus.active;
    case 'permission_needed':
      return BleStatus.permissionNeeded;
    case 'permission_denied':
      return BleStatus.permissionDenied;
    case 'bluetooth_off':
      return BleStatus.bluetoothOff;
    case 'unsupported_advertise':
      return BleStatus.unsupportedAdvertise;
    case 'unsupported':
      return BleStatus.unsupported;
    case 'error':
      return BleStatus.error;
    default:
      return BleStatus.unknown;
  }
}

NfcState parseNfcState(String? raw) {
  switch (raw) {
    case 'enabled':
      return NfcState.enabled;
    case 'disabled':
      return NfcState.disabled;
    case 'unsupported':
      return NfcState.unsupported;
    default:
      return NfcState.unknown;
  }
}

class BleStatusUpdate {
  const BleStatusUpdate({
    required this.status,
    required this.message,
    this.nfc = NfcState.unknown,
  });

  final BleStatus status;
  final String message;
  final NfcState nfc;

  bool get isUsable => status == BleStatus.ready || status == BleStatus.active;
}

class ProximityReading {
  const ProximityReading({
    required this.tag,
    required this.rssi,
    this.source = 'ble',
  });

  final String tag;
  final int rssi;
  final String source;

  Map<String, dynamic> toJson() => {
        'tag': tag,
        'source': source,
        if (source == 'ble') 'rssi': rssi,
      };
}

class _Sample {
  const _Sample(this.rssi, this.atMs);
  final int rssi;
  final int atMs;
}

/// Pure Dart RSSI smoothing helper (unit-testable without native Android channels).
class RssiSmoother {
  RssiSmoother({this.windowMs = 1500, this.staleMs = 2000, this.maxSamples = 5});

  final int windowMs;
  final int staleMs;
  final int maxSamples;
  final Map<String, List<_Sample>> _samples = {};

  void add(String tag, int rssi, {int? nowMs}) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final cleanTag = tag.toLowerCase();
    final list = _samples.putIfAbsent(cleanTag, () => <_Sample>[]);
    list.add(_Sample(rssi, now));
    list.removeWhere((s) => now - s.atMs > windowMs);
    if (list.length > maxSamples) {
      list.removeRange(0, list.length - maxSamples);
    }
  }

  List<ProximityReading> snapshot({int? nowMs}) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final result = <ProximityReading>[];
    final toRemove = <String>[];

    _samples.forEach((tag, list) {
      list.removeWhere((s) => now - s.atMs > staleMs);
      if (list.isEmpty) {
        toRemove.add(tag);
        return;
      }
      final sorted = list.map((s) => s.rssi).toList()..sort();
      final median = sorted[sorted.length ~/ 2];
      result.add(ProximityReading(tag: tag, rssi: median, source: 'ble'));
    });

    for (final k in toRemove) {
      _samples.remove(k);
    }
    return result;
  }

  void clear() => _samples.clear();
}

/// Bridges Flutter to the native Kotlin NFC HCE + ReaderMode + tight BLE service in `MainActivity.kt`.
class BleProximityService {
  static const MethodChannel _method =
      MethodChannel('com.hotpotato.game/ble_proximity');
  static const EventChannel _events =
      EventChannel('com.hotpotato.game/ble_proximity_events');

  StreamSubscription<dynamic>? _eventSub;
  Timer? _reportTimer;
  final RssiSmoother _smoother = RssiSmoother();
  String? _activeKey;

  final _statusCtrl = StreamController<BleStatusUpdate>.broadcast();
  final _reportCtrl = StreamController<List<ProximityReading>>.broadcast();
  final _nfcTapCtrl = StreamController<ProximityReading>.broadcast();

  Stream<BleStatusUpdate> get statusChanges => _statusCtrl.stream;
  Stream<List<ProximityReading>> get reports => _reportCtrl.stream;
  Stream<ProximityReading> get nfcTaps => _nfcTapCtrl.stream;

  void _ensureEventListener() {
    if (_eventSub != null) return;
    _eventSub = _events.receiveBroadcastStream().listen(
      (event) {
        if (event is! Map) return;
        final type = event['type'] as String?;
        if (type == 'scan') {
          final tag = event['tag'] as String?;
          final rssi = (event['rssi'] as num?)?.toInt();
          if (tag != null && rssi != null) {
            _smoother.add(tag, rssi);
          }
        } else if (type == 'nfc') {
          final tag = event['tag'] as String?;
          if (tag != null && tag.length == 8) {
            _nfcTapCtrl.add(ProximityReading(tag: tag, rssi: 0, source: 'nfc'));
          }
        } else if (type == 'status') {
          _statusCtrl.add(BleStatusUpdate(
            status: parseBleStatus(event['status'] as String?),
            message: event['message'] as String? ?? '',
            nfc: parseNfcState(event['nfc'] as String?),
          ));
        }
      },
      onError: (_) {
        _statusCtrl.add(const BleStatusUpdate(
          status: BleStatus.error,
          message: 'Proximity stream interrupted.',
        ));
      },
    );
  }

  BleStatusUpdate _parseStatusMap(Map<String, dynamic>? raw) {
    return BleStatusUpdate(
      status: parseBleStatus(raw?['status'] as String?),
      message: raw?['message'] as String? ?? '',
      nfc: parseNfcState(raw?['nfc'] as String?),
    );
  }

  Future<BleStatusUpdate> checkStatus() async {
    _ensureEventListener();
    try {
      final raw = await _method.invokeMapMethod<String, dynamic>('checkStatus');
      final update = _parseStatusMap(raw);
      _statusCtrl.add(update);
      return update;
    } on MissingPluginException {
      return const BleStatusUpdate(
        status: BleStatus.unsupported,
        message: 'Bluetooth/NFC proximity requires an Android device build.',
      );
    } catch (e) {
      return BleStatusUpdate(
        status: BleStatus.error,
        message: 'Proximity check failed: $e',
      );
    }
  }

  Future<BleStatusUpdate> requestPermissions() async {
    _ensureEventListener();
    try {
      final raw =
          await _method.invokeMapMethod<String, dynamic>('requestPermissions');
      final update = _parseStatusMap(raw);
      _statusCtrl.add(update);
      return update;
    } catch (e) {
      return BleStatusUpdate(
        status: BleStatus.error,
        message: 'Could not request Bluetooth permission: $e',
      );
    }
  }

  Future<BleStatusUpdate> requestEnableBluetooth() async {
    _ensureEventListener();
    try {
      final raw = await _method
          .invokeMapMethod<String, dynamic>('requestEnableBluetooth');
      final update = _parseStatusMap(raw);
      _statusCtrl.add(update);
      return update;
    } catch (e) {
      return BleStatusUpdate(
        status: BleStatus.error,
        message: 'Could not turn on Bluetooth: $e',
      );
    }
  }

  Future<void> openNfcSettings() async {
    try {
      await _method.invokeMethod<bool>('openNfcSettings');
    } catch (_) {}
  }

  Future<void> openAppSettings() async {
    try {
      await _method.invokeMethod<bool>('openAppSettings');
    } catch (_) {}
  }

  Future<BleStatusUpdate> start({
    required String roomTag,
    required String myTag,
  }) async {
    _ensureEventListener();
    final key = '$roomTag:$myTag';
    if (_activeKey == key && _reportTimer != null) {
      return checkStatus();
    }
    _activeKey = key;
    _smoother.clear();

    _reportTimer?.cancel();
    _reportTimer = Timer.periodic(const Duration(milliseconds: 350), (_) {
      final snap = _smoother.snapshot();
      if (snap.isNotEmpty) {
        _reportCtrl.add(snap);
      }
    });

    try {
      final raw = await _method.invokeMapMethod<String, dynamic>('start', {
        'roomTag': roomTag,
        'myTag': myTag,
      });
      final update = _parseStatusMap(raw);
      _statusCtrl.add(update);
      return update;
    } catch (e) {
      final update = BleStatusUpdate(
        status: BleStatus.error,
        message: 'Could not start tap proximity: $e',
      );
      _statusCtrl.add(update);
      return update;
    }
  }

  Future<void> stop() async {
    _activeKey = null;
    _reportTimer?.cancel();
    _reportTimer = null;
    _smoother.clear();
    try {
      await _method.invokeMethod<dynamic>('stop');
    } catch (_) {}
  }

  void dispose() {
    stop();
    _eventSub?.cancel();
    _statusCtrl.close();
    _reportCtrl.close();
    _nfcTapCtrl.close();
  }
}
