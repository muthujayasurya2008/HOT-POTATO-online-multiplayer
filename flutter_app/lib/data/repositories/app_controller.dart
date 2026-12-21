import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../core/config/app_config.dart';
import '../../core/utils/formatters.dart';
import '../../domain/models/app_prefs.dart';
import '../../domain/models/challenge_models.dart';
import '../../domain/models/game_mode.dart';
import '../../domain/models/history_models.dart';
import '../../domain/models/room_models.dart';
import '../../domain/models/user_models.dart';
import '../services/api_client.dart';
import '../services/audio_service.dart';
import '../services/ble_proximity_service.dart';
import '../services/storage_service.dart';
import '../services/ws_client.dart';

enum ResultAnnouncementStage { none, candidateReveal, dareGiver }

class AppController extends ChangeNotifier {
  AppController({
    ApiClient? api,
    WsClient? ws,
    StorageService? storage,
    AudioService? audio,
    BleProximityService? ble,
  })  : _api = api ?? ApiClient(),
        _ws = ws ?? WsClient(),
        _storage = storage ?? StorageService(),
        _audio = audio ?? const AudioService(),
        _ble = ble ?? BleProximityService();

  final ApiClient _api;
  final WsClient _ws;
  final StorageService _storage;
  final AudioService _audio;
  final BleProximityService _ble;

  StreamSubscription<WsEvent>? _wsSub;
  StreamSubscription<bool>? _connSub;
  StreamSubscription<BleStatusUpdate>? _bleStatusSub;
  StreamSubscription<List<ProximityReading>>? _bleReportSub;
  StreamSubscription<ProximityReading>? _nfcTapSub;
  Timer? _clockTimer;
  Timer? _noticeTimer;
  Timer? _splashTimer;
  int _lastCountdownTick = -1;
  int _lastFinalBeepSec = -1;

  AppScreen screen = AppScreen.splash;
  AppScreen statusFrom = AppScreen.home;
  AppScreen connectBack = AppScreen.home;
  AppScreen issueBack = AppScreen.home;
  IssueType issue = IssueType.closed;
  ResultAnnouncementStage announcementStage = ResultAnnouncementStage.none;
  String? _announcedMatchId;
  String? _lastBlastedMatchId;
  final Set<String> _playedTransferIds = <String>{};
  ChallengeState? activeChallenge;

  UserProfile? user;
  String? _token;
  AppPrefs prefs = const AppPrefs();

  ConnectionPhase connection = ConnectionPhase.disconnected;
  int serverClockOffsetMs = 0;
  int nowMs = DateTime.now().millisecondsSinceEpoch;

  RoomSetup setup = const RoomSetup();
  bool editingRoom = false;
  RoomState? room;
  List<NearbyRoom> nearbyRooms = const [];
  List<MatchHistoryEntry> history = const [];

  String joinCode = '';
  bool busy = false;
  bool historyLoading = false;
  String error = '';
  String notice = '';

  BleStatus bleStatus = BleStatus.unknown;
  NfcState nfcState = NfcState.unknown;
  String bleMessage = 'Checking NFC & Bluetooth tap status…';
  int? closestRssi;
  int nearbyCount = 0;

  bool get isBleReady =>
      bleStatus == BleStatus.ready || bleStatus == BleStatus.active;
  bool get isBleActive => bleStatus == BleStatus.active;
  bool get isNfcEnabled => nfcState == NfcState.enabled;

  int get passBackCooldownSeconds {
    final until = room?.match?.ble?.cooldownUntil;
    if (until == null) return 0;
    final rem = ((until - adjustedNowMs) / 1000).ceil();
    return rem < 0 ? 0 : rem;
  }

  bool get isAuthenticated => user != null && _token != null;
  bool get isConnected => connection == ConnectionPhase.connected;
  bool get isHost => room != null && user != null && room!.hostUserId == user!.id;
  GameModeInfo get selectedModeInfo => GameModeInfo.byId(setup.mode);
  GameModeInfo get liveModeInfo => GameModeInfo.byId(room?.setup.mode ?? setup.mode);

  int get adjustedNowMs => nowMs + serverClockOffsetMs;

  int get countdownSeconds {
    final startsAt = room?.startsAt;
    if (startsAt == null) return 0;
    final rem = ((startsAt - adjustedNowMs) / 1000).ceil();
    return rem < 0 ? 0 : rem;
  }

  int get matchSecondsRemaining {
    final deadline = room?.match?.deadline;
    if (deadline == null) return 0;
    final rem = ((deadline - adjustedNowMs) / 1000).ceil();
    return rem < 0 ? 0 : rem;
  }

  int get privateHoldSecondsRemaining {
    final holdUntil = room?.match?.holdUntil;
    if (holdUntil == null) return 0;
    final rem = ((holdUntil - adjustedNowMs) / 1000).ceil();
    return rem < 0 ? 0 : rem;
  }

  bool get isPlaying =>
      screen == AppScreen.game ||
      screen == AppScreen.countdown ||
      (screen == AppScreen.connect && connectBack == AppScreen.game) ||
      (screen == AppScreen.issue &&
          issueBack == AppScreen.connect &&
          connectBack == AppScreen.game);

  Future<void> init() async {
    _wsSub = _ws.events.listen(_onWsEvent);
    _connSub = _ws.connectionChanges.listen((ok) {
      if (ok) {
        connection = ConnectionPhase.connected;
      } else if (_token != null) {
        connection = ConnectionPhase.reconnecting;
      } else {
        connection = ConnectionPhase.disconnected;
      }
      notifyListeners();
    });

    _bleStatusSub = _ble.statusChanges.listen((update) {
      bleStatus = update.status;
      nfcState = update.nfc;
      if (update.message.isNotEmpty) bleMessage = update.message;
      notifyListeners();
    });
    _bleReportSub = _ble.reports.listen(_onProximityReport);
    _nfcTapSub = _ble.nfcTaps.listen(_onNfcTap);
    checkBleStatus();

    _clockTimer = Timer.periodic(const Duration(milliseconds: 120), (_) {
      if (screen == AppScreen.countdown || screen == AppScreen.game) {
        nowMs = DateTime.now().millisecondsSinceEpoch;
        if (screen == AppScreen.countdown) {
          final sec = countdownSeconds;
          if (sec != _lastCountdownTick && sec >= 1 && sec <= 3) {
            _lastCountdownTick = sec;
            _audio.playCountdownBeep(soundEnabled: prefs.sound);
          }
        } else if (screen == AppScreen.game) {
          // Public last-5-seconds warning beep (5, 4, 3, 2, 1) — identical for every player.
          final sec = matchSecondsRemaining;
          if (sec != _lastFinalBeepSec && sec >= 1 && sec <= 5) {
            _lastFinalBeepSec = sec;
            _audio.playCountdownBeep(
              soundEnabled: prefs.sound,
              isFinalSecond: sec == 1,
            );
          }
        }
        notifyListeners();
      }
    });

    prefs = await _storage.loadPrefs();
    _api.setBaseUrl(prefs.serverUrl);

    final storedToken = await _storage.readToken();
    if (storedToken != null && storedToken.isNotEmpty) {
      _token = storedToken;
      _api.setToken(storedToken);
      try {
        final me = await _api.me();
        user = me.user;
        _ws.connect(prefs.serverUrl, storedToken);
        if (me.activeRoom != null) {
          _applyRoomState(me.activeRoom!, autoNavigate: true);
        } else {
          go(AppScreen.home);
        }
        return;
      } on ApiException catch (e) {
        if (e.statusCode == 401) {
          await _storage.clearToken();
          _token = null;
          _api.setToken(null);
        } else {
          connection = ConnectionPhase.unavailable;
        }
      }
    }

    _splashTimer = Timer(const Duration(milliseconds: 1550), () {
      if (screen == AppScreen.splash) {
        go(isAuthenticated ? AppScreen.home : AppScreen.login);
      }
    });
    notifyListeners();
  }

  Future<void> submitChallengeAction(Map<String, dynamic> action) async {
    final current = room;
    final challenge = activeChallenge;
    if (current == null || challenge == null || !challenge.isActive) return;
    if (isConnected) {
      _ws.send(
        'challenge_action',
        payload: {'code': current.code, 'action': action},
      );
      return;
    }
    try {
      final res = await _api.submitChallengeAction(
        code: current.code,
        action: action,
      );
      if (res['challenge'] is Map<String, dynamic>) {
        activeChallenge = ChallengeState.fromJson(
          res['challenge'] as Map<String, dynamic>,
        );
        notifyListeners();
      }
    } on ApiException catch (e) {
      showNotice(e.message);
    }
  }

  void dismissChallenge() {
    if (activeChallenge?.isFinished ?? false) {
      activeChallenge = null;
      notifyListeners();
    }
  }

  void advanceAnnouncement() {
    final result = room?.lastResult;
    if (announcementStage == ResultAnnouncementStage.candidateReveal &&
        result?.dare?.giverId != null) {
      announcementStage = ResultAnnouncementStage.dareGiver;
    } else {
      announcementStage = ResultAnnouncementStage.none;
    }
    notifyListeners();
  }

  void _resetAnnouncementState() {
    announcementStage = ResultAnnouncementStage.none;
  }

  void _scheduleResultAnnouncement(MatchResult result) {
    // Prevent duplicate announcements from repeated events for the same round.
    if (result.matchId.isNotEmpty && _announcedMatchId == result.matchId) {
      return;
    }
    _announcedMatchId = result.matchId;

    final dare = result.dare;
    final hasVoteReveal = result.mode == GameModeId.doubleBomb &&
        dare?.voteX != null &&
        dare?.voteY != null;

    if (hasVoteReveal) {
      announcementStage = ResultAnnouncementStage.candidateReveal;
    } else if (dare?.giverId != null && dare!.giverId!.isNotEmpty) {
      announcementStage = ResultAnnouncementStage.dareGiver;
    } else {
      announcementStage = ResultAnnouncementStage.none;
    }
  }

  void go(AppScreen page) {
    error = '';
    screen = page;
    notifyListeners();
  }

  void clearError() {
    if (error.isNotEmpty) {
      error = '';
      notifyListeners();
    }
  }

  void showNotice(String message) {
    notice = message;
    _noticeTimer?.cancel();
    _noticeTimer = Timer(const Duration(milliseconds: 4200), () {
      notice = '';
      notifyListeners();
    });
    notifyListeners();
  }

  void goBack() {
    switch (screen) {
      case AppScreen.connect:
        go(connectBack);
      case AppScreen.settings:
        go(statusFrom);
      case AppScreen.issue:
        go(issueBack);
      case AppScreen.create:
        go(editingRoom ? AppScreen.lobby : AppScreen.home);
      case AppScreen.created:
        go(AppScreen.lobby);
      case AppScreen.password:
      case AppScreen.history:
        go(AppScreen.profile);
      case AppScreen.register:
      case AppScreen.forgot:
        go(AppScreen.login);
      default:
        go(AppScreen.home);
    }
  }

  void openConnect(AppScreen from) {
    connectBack = from;
    go(AppScreen.connect);
  }

  void openSettings(AppScreen from) {
    statusFrom = from == AppScreen.settings ? AppScreen.home : from;
    go(AppScreen.settings);
  }

  void showIssueScreen(IssueType type, AppScreen from) {
    issue = type;
    issueBack = from;
    go(AppScreen.issue);
  }

  void openCreate({GameModeId? mode}) {
    if (!isAuthenticated) {
      showNotice('Log in or create an account to host a multiplayer room.');
      go(AppScreen.login);
      return;
    }
    editingRoom = false;
    setup = RoomSetup(
      mode: mode ?? GameModeId.classic,
      duration: 120,
      privacy: prefs.privacy ? 'Private' : 'Nearby',
    );
    go(AppScreen.create);
  }

  void openEditSettings() {
    if (room == null) return;
    editingRoom = true;
    setup = room!.setup;
    go(AppScreen.create);
  }

  void openJoin() {
    if (!isAuthenticated) {
      showNotice('Log in or create an account to join a multiplayer room.');
      go(AppScreen.login);
      return;
    }
    joinCode = '';
    go(AppScreen.join);
    refreshNearbyRooms();
  }

  void setJoinCode(String raw) {
    joinCode = normalizeRoomCode(raw);
    error = '';
    notifyListeners();
  }

  void _onProximityReport(List<ProximityReading> readings) {
    final current = room;
    final match = current?.match;
    if (current == null || current.status != 'active' || match == null) return;

    // Update local radar telemetry strictly for non-secret modes.
    if (!match.secretMode) {
      nearbyCount = readings.length;
      if (readings.isNotEmpty) {
        closestRssi = readings
            .map((r) => r.rssi)
            .reduce((a, b) => a > b ? a : b);
      } else {
        closestRssi = null;
      }
      notifyListeners();
    } else {
      // Zero visual side-channel in Invisible Bomb mode!
      nearbyCount = 0;
      closestRssi = null;
    }

    final encoded = readings.map((r) => r.toJson()).toList();
    if (isConnected) {
      _ws.send(
        'proximity_report',
        payload: {'code': current.code, 'readings': encoded},
      );
    } else {
      _api.reportProximity(code: current.code, readings: encoded).catchError((_) => current);
    }
  }

  void _onNfcTap(ProximityReading tap) {
    final current = room;
    final match = current?.match;
    if (current == null || current.status != 'active' || match == null) return;
    final encoded = [tap.toJson()];
    if (isConnected) {
      _ws.send(
        'proximity_report',
        payload: {'code': current.code, 'readings': encoded},
      );
    } else {
      _api
          .reportProximity(code: current.code, readings: encoded)
          .catchError((_) => current);
    }
  }

  Future<void> checkBleStatus() async {
    final update = await _ble.checkStatus();
    bleStatus = update.status;
    nfcState = update.nfc;
    bleMessage = update.message;
    notifyListeners();
  }

  Future<void> requestBlePermission() async {
    final update = await _ble.requestPermissions();
    bleStatus = update.status;
    nfcState = update.nfc;
    bleMessage = update.message;
    if (update.isUsable) {
      _syncBleWithRoom();
    }
    notifyListeners();
  }

  Future<void> requestEnableBluetooth() async {
    final update = await _ble.requestEnableBluetooth();
    bleStatus = update.status;
    nfcState = update.nfc;
    bleMessage = update.message;
    if (update.isUsable) {
      _syncBleWithRoom();
    }
    notifyListeners();
  }

  Future<void> openNfcSettings() async {
    await _ble.openNfcSettings();
  }

  Future<void> openBleAppSettings() async {
    await _ble.openAppSettings();
  }

  void _syncBleWithRoom() {
    final current = room;
    final bleCfg = current?.match?.ble;
    if (current != null &&
        current.status == 'active' &&
        bleCfg != null &&
        bleCfg.isValid) {
      _ble.start(roomTag: bleCfg.roomTag, myTag: bleCfg.myTag);
    } else {
      closestRssi = null;
      nearbyCount = 0;
      _ble.stop();
    }
  }

  // ---------- Authentication ----------

  Future<bool> login(String username, String password) async {
    final name = username.trim();
    if (name.isEmpty) {
      error = 'Enter your username.';
      notifyListeners();
      return false;
    }
    if (password.isEmpty) {
      error = 'Enter your password.';
      notifyListeners();
      return false;
    }
    busy = true;
    error = '';
    notifyListeners();
    try {
      final res = await _api.login(name, password);
      await _setAuth(res.user, res.token);
      go(AppScreen.home);
      return true;
    } on ApiException catch (e) {
      error = e.message;
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<bool> register(String username, String password, String confirm) async {
    final name = username.trim();
    if (name.length < 3) {
      error = 'Use at least 3 characters for your username.';
      notifyListeners();
      return false;
    }
    if (password.length < 6) {
      error = 'Use at least 6 characters for your password.';
      notifyListeners();
      return false;
    }
    if (password != confirm) {
      error = 'Passwords do not match.';
      notifyListeners();
      return false;
    }
    busy = true;
    error = '';
    notifyListeners();
    try {
      final res = await _api.register(name, password);
      await _setAuth(res.user, res.token);
      go(AppScreen.home);
      return true;
    } on ApiException catch (e) {
      error = e.message;
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<bool> changePassword(
    String currentPassword,
    String newPassword,
    String confirm,
  ) async {
    if (newPassword.length < 6) {
      error = 'Use at least 6 characters for your new password.';
      notifyListeners();
      return false;
    }
    if (newPassword != confirm) {
      error = 'Passwords do not match.';
      notifyListeners();
      return false;
    }
    busy = true;
    error = '';
    notifyListeners();
    try {
      final newToken = await _api.changePassword(currentPassword, newPassword);
      _token = newToken;
      _api.setToken(newToken);
      await _storage.writeToken(newToken);
      _ws.connect(prefs.serverUrl, newToken);
      go(AppScreen.profile);
      showNotice('Password updated securely.');
      return true;
    } on ApiException catch (e) {
      error = e.message;
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    busy = true;
    notifyListeners();
    try {
      if (room != null) {
        try {
          await _api.leaveRoom(room!.code);
        } catch (_) {}
      }
      await _api.logout();
    } finally {
      _ws.disconnect();
      await _storage.clearToken();
      _token = null;
      _api.setToken(null);
      user = null;
      room = null;
      _resetAnnouncementState();
      _announcedMatchId = null;
      _lastBlastedMatchId = null;
      history = const [];
      connection = ConnectionPhase.disconnected;
      busy = false;
      go(AppScreen.login);
    }
  }

  Future<void> _setAuth(UserProfile profile, String token) async {
    user = profile;
    _token = token;
    _api.setToken(token);
    await _storage.writeToken(token);
    connection = ConnectionPhase.connecting;
    _ws.connect(prefs.serverUrl, token);
  }

  Future<void> refreshProfile() async {
    if (!isAuthenticated) return;
    try {
      final me = await _api.me();
      user = me.user;
      notifyListeners();
    } catch (_) {}
  }

  // ---------- Rooms & Gameplay ----------

  Future<void> submitRoomForm(RoomSetup nextSetup) async {
    if (nextSetup.duration < AppConfig.minDurationSec ||
        nextSetup.duration > AppConfig.maxDurationSec) {
      error =
          'Choose a duration from ${AppConfig.minDurationSec} to ${AppConfig.maxDurationSec} seconds.';
      notifyListeners();
      return;
    }
    busy = true;
    error = '';
    notifyListeners();
    try {
      if (editingRoom && room != null) {
        final updated = await _api.updateRoomSettings(room!.code, nextSetup);
        _applyRoomState(updated, autoNavigate: false);
        go(AppScreen.lobby);
        showNotice('Game settings saved.');
      } else {
        final created = await _api.createRoom(nextSetup);
        _applyRoomState(created, autoNavigate: false);
        go(AppScreen.created);
      }
    } on ApiException catch (e) {
      error = e.message;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> refreshNearbyRooms() async {
    if (!isAuthenticated) return;
    try {
      nearbyRooms = await _api.listNearbyRooms();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> joinRoomByCode(String rawCode) async {
    final normalized = normalizeRoomCode(rawCode);
    joinCode = normalized;
    if (normalized.length != AppConfig.roomCodeLength) {
      error = 'Enter a six-character room code.';
      notifyListeners();
      return;
    }
    busy = true;
    error = '';
    notifyListeners();
    try {
      final joined = await _api.joinRoom(normalized);
      _applyRoomState(joined, autoNavigate: false);
      go(AppScreen.lobby);
    } on ApiException catch (e) {
      if (e.code == 'UNSUPPORTED_VERSION') {
        showIssueScreen(IssueType.version, AppScreen.home);
      } else {
        error = e.message;
      }
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> startMatch() async {
    final current = room;
    if (current == null) return;
    busy = true;
    error = '';
    notifyListeners();
    try {
      final started = await _api.startMatch(current.code);
      _applyRoomState(started, autoNavigate: true);
    } on ApiException catch (e) {
      error = e.message;
      showNotice(e.message);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> kickPlayer(String userId) async {
    final current = room;
    if (current == null) return;
    try {
      final updated = await _api.kickPlayer(current.code, userId);
      _applyRoomState(updated, autoNavigate: false);
    } on ApiException catch (e) {
      showNotice(e.message);
    }
  }

  Future<void> leaveRoom({bool fromLiveMatch = false}) async {
    final current = room;
    room = null;
    _resetAnnouncementState();
    _syncBleWithRoom();
    if (current != null) {
      try {
        await _api.leaveRoom(current.code);
      } catch (_) {}
    }
    if (fromLiveMatch) {
      showIssueScreen(IssueType.cancelled, AppScreen.home);
    } else {
      go(AppScreen.home);
    }
  }

  Future<void> closeRoom() async {
    final current = room;
    room = null;
    _resetAnnouncementState();
    _syncBleWithRoom();
    if (current != null) {
      try {
        await _api.closeRoom(current.code);
      } catch (_) {}
    }
    showIssueScreen(IssueType.closed, AppScreen.home);
  }

  Future<void> castVote(String choice) async {
    final current = room;
    if (current == null || current.status != 'voting' || busy) return;
    busy = true;
    notifyListeners();
    try {
      final updated = await _api.castVote(code: current.code, choice: choice);
      _applyRoomState(updated, autoNavigate: true);
    } on ApiException catch (e) {
      showNotice(e.message);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> finalizeVote() async {
    final current = room;
    if (current == null || current.status != 'voting' || busy) return;
    busy = true;
    notifyListeners();
    try {
      final updated = await _api.finalizeVote(current.code);
      _applyRoomState(updated, autoNavigate: true);
    } on ApiException catch (e) {
      showNotice(e.message);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> returnToLobbyForRematch() async {
    final current = room;
    if (current == null) {
      go(AppScreen.home);
      return;
    }
    try {
      final updated = await _api.rematch(current.code);
      _applyRoomState(updated, autoNavigate: true);
    } catch (_) {
      go(AppScreen.lobby);
    }
  }

  // ---------- History & Settings ----------

  Future<void> openHistory() async {
    go(AppScreen.history);
    if (!isAuthenticated) return;
    historyLoading = true;
    notifyListeners();
    try {
      final res = await _api.getHistory();
      history = res.history;
      if (user != null) {
        user = UserProfile(
          id: user!.id,
          username: user!.username,
          displayName: user!.displayName,
          avatarColor: user!.avatarColor,
          createdAt: user!.createdAt,
          stats: res.stats,
        );
      }
    } on ApiException catch (e) {
      error = e.message;
    } finally {
      historyLoading = false;
      notifyListeners();
    }
  }

  Future<void> updatePrefs(AppPrefs next) async {
    final urlChanged =
        AppConfig.normalizeServerUrl(next.serverUrl) != prefs.serverUrl;
    prefs = next.copyWith(serverUrl: AppConfig.normalizeServerUrl(next.serverUrl));
    await _storage.savePrefs(prefs);
    if (urlChanged) {
      _api.setBaseUrl(prefs.serverUrl);
      if (_token != null) {
        connection = ConnectionPhase.reconnecting;
        _ws.connect(prefs.serverUrl, _token!);
      }
    }
    notifyListeners();
  }

  Future<void> checkServerHealth() async {
    connection = ConnectionPhase.connecting;
    notifyListeners();
    try {
      await _api.health();
      if (_token != null) {
        _ws.reconnectNow();
      } else {
        connection = ConnectionPhase.connected;
      }
      showNotice('Server reachable at ${prefs.serverUrl}');
    } on ApiException catch (e) {
      connection = ConnectionPhase.failed;
      showNotice(e.message);
    }
    notifyListeners();
  }

  void reconnect() {
    if (_token == null) {
      checkServerHealth();
      return;
    }
    connection = ConnectionPhase.reconnecting;
    _ws.reconnectNow();
    notifyListeners();
  }

  // ---------- WebSocket Event Handling ----------

  void _onWsEvent(WsEvent event) {
    final p = event.payload;
    switch (event.type) {
      case 'connected':
        connection = ConnectionPhase.connected;
        final serverTime = (p?['serverTime'] as num?)?.toInt();
        if (serverTime != null) {
          serverClockOffsetMs = serverTime - DateTime.now().millisecondsSinceEpoch;
        }
        if (p?['room'] is Map<String, dynamic>) {
          final rMap = p!['room'] as Map<String, dynamic>;
          activeChallenge = rMap['challenge'] is Map<String, dynamic>
              ? ChallengeState.fromJson(rMap['challenge'] as Map<String, dynamic>)
              : null;
          _applyRoomState(
            RoomState.fromJson(rMap),
            autoNavigate: true,
          );
        }
        notifyListeners();
      case 'pong':
        final serverTime = (p?['serverTime'] as num?)?.toInt();
        if (serverTime != null) {
          serverClockOffsetMs = serverTime - DateTime.now().millisecondsSinceEpoch;
        }
      case AudioService.transferSuccessEvent:
        // Never play transfer confirmation sound in Invisible Bomb mode.
        if (room?.setup.mode == GameModeId.invisible ||
            (room?.match?.secretMode ?? false)) {
          break;
        }
        final transferId = p?['transferId'] as String?;
        if (transferId != null && transferId.isNotEmpty) {
          if (_playedTransferIds.contains(transferId)) break;
          _playedTransferIds.add(transferId);
          if (_playedTransferIds.length > 200) {
            _playedTransferIds.remove(_playedTransferIds.first);
          }
          _audio.playTransferSuccess(soundEnabled: prefs.sound);
        }
      case 'challenge_state':
      case 'challenge_result':
        final rawChallenge = p?['challenge'];
        if (rawChallenge is Map<String, dynamic>) {
          final parsed = ChallengeState.fromJson(rawChallenge);
          serverClockOffsetMs =
              parsed.serverTime - DateTime.now().millisecondsSinceEpoch;
          activeChallenge = parsed;
        } else {
          activeChallenge = null;
        }
        notifyListeners();
      case 'room_state':
        if (p != null) {
          if (p['challenge'] is Map<String, dynamic>) {
            activeChallenge = ChallengeState.fromJson(
              p['challenge'] as Map<String, dynamic>,
            );
          } else if (p.containsKey('challenge') && p['challenge'] == null) {
            activeChallenge = null;
          }
          _applyRoomState(RoomState.fromJson(p), autoNavigate: true);
        }
      case 'match_result':
        if (p != null) {
          final parsed = RoomState.fromJson(p);
          final matchId = parsed.lastResult?.matchId;
          if (matchId == null ||
              matchId.isEmpty ||
              _lastBlastedMatchId != matchId) {
            _lastBlastedMatchId = matchId;
            _audio.playBombBlast(soundEnabled: prefs.sound);
          }
          _applyRoomState(parsed, autoNavigate: true);
          refreshProfile();
        }
      case 'room_closed':
        room = null;
        activeChallenge = null;
        _playedTransferIds.clear();
        _resetAnnouncementState();
        showIssueScreen(IssueCopy.fromReason(p?['reason'] as String?), AppScreen.home);
      case 'match_cancelled':
        activeChallenge = null;
        _playedTransferIds.clear();
        _resetAnnouncementState();
        if (room != null) {
          _ws.send('sync_room', payload: {'code': room!.code});
        }
        showIssueScreen(IssueCopy.fromReason(p?['reason'] as String?), AppScreen.home);
      case 'kicked':
        room = null;
        activeChallenge = null;
        _playedTransferIds.clear();
        _resetAnnouncementState();
        showNotice(p?['message'] as String? ?? 'Removed from room.');
        go(AppScreen.home);
      case 'error':
        final msg = p?['message'] as String? ?? 'Action failed.';
        showNotice(msg);
    }
  }

  void _applyRoomState(RoomState next, {required bool autoNavigate}) {
    final prevStatus = room?.status;
    room = next;
    nowMs = DateTime.now().millisecondsSinceEpoch;
    serverClockOffsetMs = next.serverTime - nowMs;

    _syncBleWithRoom();

    if (!autoNavigate) {
      notifyListeners();
      return;
    }

    switch (next.status) {
      case 'countdown':
        if (prevStatus != 'countdown') _lastCountdownTick = -1;
        _playedTransferIds.clear();
        activeChallenge = null;
        _resetAnnouncementState();
        if (screen != AppScreen.countdown) screen = AppScreen.countdown;
      case 'active':
        if (prevStatus != 'active') _lastFinalBeepSec = -1;
        _resetAnnouncementState();
        if (screen != AppScreen.game && screen != AppScreen.connect) {
          screen = AppScreen.game;
        }
      case 'voting':
        _resetAnnouncementState();
        if (screen != AppScreen.result) screen = AppScreen.result;
      case 'finished':
        if (next.lastResult != null) {
          _scheduleResultAnnouncement(next.lastResult!);
        }
        if (screen != AppScreen.result) screen = AppScreen.result;
      case 'lobby':
        _resetAnnouncementState();
        if (screen == AppScreen.countdown ||
            screen == AppScreen.game ||
            screen == AppScreen.result) {
          screen = AppScreen.lobby;
        }
      default:
        break;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    _connSub?.cancel();
    _bleStatusSub?.cancel();
    _bleReportSub?.cancel();
    _nfcTapSub?.cancel();
    _clockTimer?.cancel();
    _noticeTimer?.cancel();
    _splashTimer?.cancel();
    _ble.dispose();
    _ws.dispose();
    super.dispose();
  }
}
