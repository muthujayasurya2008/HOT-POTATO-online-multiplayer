import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../../core/config/app_config.dart';
import '../../domain/models/history_models.dart';
import '../../domain/models/room_models.dart';
import '../../domain/models/user_models.dart';

class ApiException implements Exception {
  const ApiException({
    required this.statusCode,
    required this.code,
    required this.message,
  });

  final int statusCode;
  final String code;
  final String message;

  @override
  String toString() => message;
}

class AuthResponse {
  const AuthResponse({required this.user, required this.token});
  final UserProfile user;
  final String token;
}

class MeResponse {
  const MeResponse({required this.user, this.activeRoom});
  final UserProfile user;
  final RoomState? activeRoom;
}

class HistoryResponse {
  const HistoryResponse({required this.history, required this.stats});
  final List<MatchHistoryEntry> history;
  final UserStats stats;
}

class ApiClient {
  ApiClient({String? baseUrl, http.Client? client})
      : _baseUrl = AppConfig.normalizeServerUrl(baseUrl ?? AppConfig.defaultServerUrl),
        _client = client ?? http.Client();

  String _baseUrl;
  String? _token;
  final http.Client _client;

  String get baseUrl => _baseUrl;

  void setBaseUrl(String url) {
    _baseUrl = AppConfig.normalizeServerUrl(url);
  }

  void setToken(String? token) {
    _token = token;
  }

  Map<String, String> _headers() => {
        'Content-Type': 'application/json',
        'X-App-Version': AppConfig.appVersion,
        if (_token != null && _token!.isNotEmpty)
          'Authorization': 'Bearer $_token',
      };

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse('$_baseUrl$path');
    http.Response res;
    try {
      final encoded = body != null ? jsonEncode(body) : null;
      // Allow enough time for Render's free tier to wake from idle (~30-50s).
      const timeout = Duration(seconds: 60);
      switch (method) {
        case 'GET':
          res = await _client.get(uri, headers: _headers()).timeout(timeout);
        case 'POST':
          res = await _client
              .post(uri, headers: _headers(), body: encoded)
              .timeout(timeout);
        case 'PUT':
          res = await _client
              .put(uri, headers: _headers(), body: encoded)
              .timeout(timeout);
        default:
          throw UnsupportedError('Unsupported method $method');
      }
    } on TimeoutException {
      throw const ApiException(
        statusCode: 0,
        code: 'TIMEOUT',
        message: 'Server timed out. Check your connection and try again.',
      );
    } on SocketException {
      throw const ApiException(
        statusCode: 0,
        code: 'NETWORK_ERROR',
        message: 'Cannot reach the game server. Check Wi-Fi or Server URL in Settings.',
      );
    } on http.ClientException {
      throw const ApiException(
        statusCode: 0,
        code: 'NETWORK_ERROR',
        message: 'Connection failed. Check your network and try again.',
      );
    }

    Map<String, dynamic> decoded = const {};
    if (res.body.isNotEmpty) {
      final raw = jsonDecode(res.body);
      if (raw is Map<String, dynamic>) {
        decoded = raw;
      }
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw ApiException(
        statusCode: res.statusCode,
        code: decoded['code'] as String? ?? 'REQUEST_FAILED',
        message: decoded['message'] as String? ?? 'Request failed (${res.statusCode}).',
      );
    }
    return decoded;
  }

  Future<Map<String, dynamic>> health() => _request('GET', '/api/health');

  Future<AuthResponse> register(String username, String password) async {
    final data = await _request('POST', '/api/auth/register', body: {
      'username': username,
      'password': password,
    });
    return AuthResponse(
      user: UserProfile.fromJson(data['user'] as Map<String, dynamic>),
      token: data['token'] as String,
    );
  }

  Future<AuthResponse> login(String username, String password) async {
    final data = await _request('POST', '/api/auth/login', body: {
      'username': username,
      'password': password,
    });
    return AuthResponse(
      user: UserProfile.fromJson(data['user'] as Map<String, dynamic>),
      token: data['token'] as String,
    );
  }

  Future<void> logout() async {
    try {
      await _request('POST', '/api/auth/logout');
    } catch (_) {
      // Clear local session even if server is temporarily unreachable.
    }
  }

  Future<MeResponse> me() async {
    final data = await _request('GET', '/api/auth/me');
    return MeResponse(
      user: UserProfile.fromJson(data['user'] as Map<String, dynamic>),
      activeRoom: data['activeRoom'] is Map<String, dynamic>
          ? RoomState.fromJson(data['activeRoom'] as Map<String, dynamic>)
          : null,
    );
  }

  Future<String> changePassword(String currentPassword, String newPassword) async {
    final data = await _request('POST', '/api/auth/password', body: {
      'currentPassword': currentPassword,
      'newPassword': newPassword,
    });
    return data['token'] as String;
  }

  Future<HistoryResponse> getHistory({int limit = 50}) async {
    final data = await _request('GET', '/api/history?limit=$limit');
    final raw = data['history'] as List? ?? const [];
    return HistoryResponse(
      history: raw
          .whereType<Map<String, dynamic>>()
          .map(MatchHistoryEntry.fromJson)
          .toList(),
      stats: UserStats.fromJson(data['stats'] as Map<String, dynamic>?),
    );
  }

  Future<List<NearbyRoom>> listNearbyRooms() async {
    final data = await _request('GET', '/api/rooms/nearby');
    final raw = data['rooms'] as List? ?? const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(NearbyRoom.fromJson)
        .toList();
  }

  Future<RoomState> createRoom(RoomSetup setup) async {
    final data = await _request('POST', '/api/rooms', body: {'setup': setup.toJson()});
    return RoomState.fromJson(data['room'] as Map<String, dynamic>);
  }

  Future<RoomState> joinRoom(String code) async {
    final data = await _request('POST', '/api/rooms/$code/join');
    return RoomState.fromJson(data['room'] as Map<String, dynamic>);
  }

  Future<RoomState> updateRoomSettings(String code, RoomSetup setup) async {
    final data = await _request('PUT', '/api/rooms/$code/settings', body: setup.toJson());
    return RoomState.fromJson(data['room'] as Map<String, dynamic>);
  }

  Future<RoomState> startMatch(String code) async {
    final data = await _request('POST', '/api/rooms/$code/start');
    return RoomState.fromJson(data['room'] as Map<String, dynamic>);
  }

  Future<void> leaveRoom(String code) async {
    await _request('POST', '/api/rooms/$code/leave');
  }

  Future<void> closeRoom(String code) async {
    await _request('POST', '/api/rooms/$code/close');
  }

  Future<RoomState> rematch(String code) async {
    final data = await _request('POST', '/api/rooms/$code/rematch');
    return RoomState.fromJson(data['room'] as Map<String, dynamic>);
  }

  Future<RoomState> kickPlayer(String code, String userId) async {
    final data = await _request('POST', '/api/rooms/$code/kick', body: {'userId': userId});
    return RoomState.fromJson(data['room'] as Map<String, dynamic>);
  }

  Future<RoomState> reportProximity({
    required String code,
    required List<Map<String, dynamic>> readings,
  }) async {
    final data = await _request('POST', '/api/rooms/$code/proximity', body: {
      'readings': readings,
    });
    return RoomState.fromJson(data['room'] as Map<String, dynamic>);
  }

  Future<RoomState> castVote({
    required String code,
    required String choice,
  }) async {
    final data = await _request('POST', '/api/rooms/$code/vote', body: {
      'choice': choice,
    });
    return RoomState.fromJson(data['room'] as Map<String, dynamic>);
  }

  Future<RoomState> finalizeVote(String code) async {
    final data = await _request('POST', '/api/rooms/$code/vote/finalize');
    return RoomState.fromJson(data['room'] as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> submitChallengeAction({
    required String code,
    required Map<String, dynamic> action,
  }) {
    return _request('POST', '/api/rooms/$code/challenge/action', body: action);
  }
}
