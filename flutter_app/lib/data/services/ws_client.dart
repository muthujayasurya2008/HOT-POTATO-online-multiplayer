import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../../core/config/app_config.dart';

class WsEvent {
  const WsEvent({required this.type, this.payload});
  final String type;
  final Map<String, dynamic>? payload;
}

class WsClient {
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _reconnectTimer;
  Timer? _pingTimer;
  String? _serverUrl;
  String? _token;
  bool _manualDisconnect = false;
  int _reconnectAttempts = 0;

  final _events = StreamController<WsEvent>.broadcast();
  final _connected = StreamController<bool>.broadcast();

  Stream<WsEvent> get events => _events.stream;
  Stream<bool> get connectionChanges => _connected.stream;

  void connect(String serverUrl, String token) {
    _serverUrl = AppConfig.normalizeServerUrl(serverUrl);
    _token = token;
    _manualDisconnect = false;
    _reconnectAttempts = 0;
    _open();
  }

  void _open() {
    _cleanupSocket();
    final url = _serverUrl;
    final token = _token;
    if (url == null || token == null || token.isEmpty) return;

    try {
      final uri = AppConfig.wsUriFromHttp(url, token);
      final channel = WebSocketChannel.connect(uri);
      _channel = channel;
      _sub = channel.stream.listen(
        (raw) {
          _reconnectAttempts = 0;
          try {
            final parsed = jsonDecode(raw.toString());
            if (parsed is Map<String, dynamic>) {
              final type = parsed['type'] as String? ?? '';
              final payload = parsed['payload'];
              if (type == 'connected') {
                _connected.add(true);
              }
              _events.add(WsEvent(
                type: type,
                payload: payload is Map<String, dynamic> ? payload : null,
              ));
            }
          } catch (_) {
            // Ignore malformed frames safely.
          }
        },
        onError: (_) => _handleDisconnect(),
        onDone: _handleDisconnect,
      );

      _pingTimer?.cancel();
      _pingTimer = Timer.periodic(const Duration(seconds: 15), (_) {
        send('ping');
      });
    } catch (_) {
      _handleDisconnect();
    }
  }

  void _handleDisconnect() {
    _cleanupSocket();
    _connected.add(false);
    if (_manualDisconnect || _token == null) return;
    _reconnectAttempts += 1;
    final delaySec = (_reconnectAttempts * 2).clamp(1, 10);
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: delaySec), _open);
  }

  void send(String type, {Map<String, dynamic>? payload, String? requestId}) {
    final ch = _channel;
    if (ch == null) return;
    try {
      ch.sink.add(jsonEncode({
        'type': type,
        if (payload != null) 'payload': payload,
        if (requestId != null) 'requestId': requestId,
      }));
    } catch (_) {
      // Handled by socket onError/onDone reconnect.
    }
  }

  void reconnectNow() {
    if (_serverUrl == null || _token == null) return;
    _manualDisconnect = false;
    _reconnectAttempts = 0;
    _open();
  }

  void disconnect() {
    _manualDisconnect = true;
    _token = null;
    _reconnectTimer?.cancel();
    _cleanupSocket();
    _connected.add(false);
  }

  void _cleanupSocket() {
    _pingTimer?.cancel();
    _pingTimer = null;
    _sub?.cancel();
    _sub = null;
    try {
      _channel?.sink.close();
    } catch (_) {}
    _channel = null;
  }

  void dispose() {
    disconnect();
    _events.close();
    _connected.close();
  }
}
