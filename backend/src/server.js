import http from 'node:http';
import path from 'node:path';
import { URL, pathToFileURL } from 'node:url';
import { WebSocket, WebSocketServer } from 'ws';
import { config } from './config.js';
import { AppError, HotPotatoDb } from './db.js';
import { GameEngine, normalizeRoomCode } from './gameEngine.js';
import { PostgresHotPotatoDb } from './postgresDb.js';

class RateLimiter {
  constructor(windowMs, max) {
    this.windowMs = windowMs;
    this.max = max;
    this.hits = new Map();
  }

  allow(key, now = Date.now()) {
    const entry = this.hits.get(key);
    if (!entry || entry.resetAt <= now) {
      this.hits.set(key, { count: 1, resetAt: now + this.windowMs });
      return true;
    }
    if (entry.count >= this.max) return false;
    entry.count += 1;
    return true;
  }
}

export function createHotPotatoServer(options = {}) {
  const cfg = { ...config, ...options };
  const databaseUrl = cfg.databaseUrl ?? process.env.DATABASE_URL ?? '';
  const db = databaseUrl && cfg.dbPath !== ':memory:'
    ? new PostgresHotPotatoDb(databaseUrl)
    : new HotPotatoDb(cfg.dbPath, cfg.schemaPath);
  const engine = new GameEngine(db, cfg);
  const authLimiter = new RateLimiter(cfg.rateLimitWindowMs, cfg.rateLimitAuthMax);

  /** @type {Map<string, Set<WebSocket>>} userId -> sockets */
  const socketsByUser = new Map();
  /** @type {WeakMap<WebSocket, { userId: string, token: string, user: object, authCheckedAt: number, roomCode: string | null }>} */
  const socketMeta = new WeakMap();
  const WS_AUTH_CACHE_MS = 15_000;

  function sendJson(res, status, payload) {
    const body = JSON.stringify(payload);
    res.writeHead(status, {
      'Content-Type': 'application/json; charset=utf-8',
      'Cache-Control': 'no-store',
      'Access-Control-Allow-Origin': cfg.corsOrigins,
      'Access-Control-Allow-Headers': 'Content-Type, Authorization, X-App-Version',
      'Access-Control-Allow-Methods': 'GET, POST, PUT, PATCH, DELETE, OPTIONS',
    });
    res.end(body);
  }

  function sendWs(ws, type, payload) {
    if (ws.readyState === WebSocket.OPEN) {
      ws.send(JSON.stringify({ type, payload }));
    }
  }

  function sendToUser(userId, type, payload) {
    const set = socketsByUser.get(userId);
    if (!set) return;
    for (const ws of set) {
      sendWs(ws, type, payload);
    }
  }

  function broadcastRoom(room, eventType = 'room_state') {
    const now = Date.now();
    for (const p of room.players) {
      const state = engine.serializeForPlayer(room, p.id, now);
      sendToUser(p.id, eventType, state);
    }
  }

  engine.setEventListener(({ room, type, targetUserId, reason, transferId, fromId, toId, slotIdx }) => {
    if (type === 'BOMB_TRANSFER_SUCCESS' && transferId) {
      // Send exclusively to sender & receiver with zero identity/holder leaks.
      sendToUser(fromId, 'BOMB_TRANSFER_SUCCESS', {
        transferId,
        roomCode: room.code,
        slotIdx,
        role: 'sender',
      });
      sendToUser(toId, 'BOMB_TRANSFER_SUCCESS', {
        transferId,
        roomCode: room.code,
        slotIdx,
        role: 'receiver',
      });
      return;
    }
    if (type === 'challenge_state' || type === 'challenge_result') {
      const challengePayload = engine.getChallengeState(room.code);
      for (const p of room.players) {
        sendToUser(p.id, type, {
          roomCode: room.code,
          challenge: challengePayload,
        });
      }
      return;
    }
    if (type === 'player_kicked' && targetUserId) {
      sendToUser(targetUserId, 'kicked', { code: room.code, message: 'The host removed you from the room.' });
      return;
    }
    if (type === 'room_closed') {
      for (const p of room.players) {
        sendToUser(p.id, 'room_closed', { code: room.code, reason: reason ?? 'closed' });
      }
      return;
    }
    if (type === 'match_cancelled') {
      for (const p of room.players) {
        sendToUser(p.id, 'match_cancelled', { code: room.code, reason: reason ?? 'cancelled' });
      }
      return;
    }
    broadcastRoom(room, type === 'match_result' ? 'match_result' : 'room_state');
  });

  async function readJsonBody(req, maxBytes = 32 * 1024) {
    return new Promise((resolve, reject) => {
      let total = 0;
      const chunks = [];
      req.on('data', (chunk) => {
        total += chunk.length;
        if (total > maxBytes) {
          reject(new AppError(413, 'PAYLOAD_TOO_LARGE', 'Request body is too large.'));
          req.destroy();
          return;
        }
        chunks.push(chunk);
      });
      req.on('end', () => {
        if (!chunks.length) {
          resolve({});
          return;
        }
        try {
          resolve(JSON.parse(Buffer.concat(chunks).toString('utf8')));
        } catch {
          reject(new AppError(400, 'INVALID_JSON', 'Request body must be valid JSON.'));
        }
      });
      req.on('error', reject);
    });
  }

  function extractToken(req, urlObj = null) {
    const auth = req.headers.authorization;
    if (typeof auth === 'string' && auth.startsWith('Bearer ')) {
      return auth.slice(7).trim();
    }
    if (urlObj) {
      const q = urlObj.searchParams.get('token');
      if (q) return q.trim();
    }
    return null;
  }

  async function requireAuth(req) {
    const token = extractToken(req);
    const user = await db.authenticateToken(token);
    if (!user) {
      throw new AppError(401, 'UNAUTHORIZED', 'Please log in to continue.');
    }
    return { user, token };
  }

  const server = http.createServer(async (req, res) => {
    if (req.method === 'OPTIONS') {
      sendJson(res, 204, {});
      return;
    }

    const url = new URL(req.url ?? '/', `http://${req.headers.host ?? 'localhost'}`);
    const pathname = url.pathname;
    const ip = req.socket.remoteAddress ?? 'unknown';

    try {
      // Health check
      if (req.method === 'GET' && pathname === '/api/health') {
        sendJson(res, 200, {
          ok: true,
          app: 'HOT POTATO',
          version: cfg.appVersion,
          serverTime: Date.now(),
          activeRooms: [...engine.rooms.values()].filter((r) => r.status !== 'closed').length,
        });
        return;
      }

      // Auth endpoints
      if (req.method === 'POST' && pathname === '/api/auth/register') {
        if (!authLimiter.allow(`reg:${ip}`)) {
          throw new AppError(429, 'RATE_LIMITED', 'Too many attempts. Please wait a minute.');
        }
        const body = await readJsonBody(req);
        const result = await db.registerUser(body);
        sendJson(res, 201, result);
        return;
      }

      if (req.method === 'POST' && pathname === '/api/auth/login') {
        if (!authLimiter.allow(`login:${ip}`)) {
          throw new AppError(429, 'RATE_LIMITED', 'Too many attempts. Please wait a minute.');
        }
        const body = await readJsonBody(req);
        const result = await db.loginUser(body);
        sendJson(res, 200, result);
        return;
      }

      // Auth endpoints
      if (req.method === 'POST' && pathname === '/api/auth/logout') {
        const token = extractToken(req);
        await db.revokeToken(token);
        sendJson(res, 200, { ok: true });
        return;
      }

      if (req.method === 'GET' && pathname === '/api/auth/me') {
        const { user } = await requireAuth(req);
        const activeRoom = engine.getActiveRoomForUser(user.id);
        sendJson(res, 200, {
          user,
          activeRoom: activeRoom ? engine.serializeForPlayer(activeRoom, user.id) : null,
        });
        return;
      }

      if (req.method === 'POST' && pathname === '/api/auth/password') {
        const { user } = await requireAuth(req);
        const body = await readJsonBody(req);
        const result = await db.changePassword({
          userId: user.id,
          currentPassword: body.currentPassword,
          newPassword: body.newPassword,
        });
        sendJson(res, 200, { ok: true, token: result.token });
        return;
      }

      // Match history
      if (req.method === 'GET' && pathname === '/api/history') {
        const { user } = await requireAuth(req);
        const limit = url.searchParams.get('limit') ?? '50';
        const history = await db.getMatchHistory(user.id, Number(limit));
        sendJson(res, 200, { history, stats: user.stats });
        return;
      }

      // Room discovery (Nearby privacy rooms)
      if (req.method === 'GET' && pathname === '/api/rooms/nearby') {
        await requireAuth(req);
        sendJson(res, 200, { rooms: engine.listNearbyRooms() });
        return;
      }

      // Create room
      if (req.method === 'POST' && pathname === '/api/rooms') {
        const { user } = await requireAuth(req);
        const body = await readJsonBody(req);
        const room = engine.createRoom(user, body.setup ?? body, { maxPlayers: body.maxPlayers });
        sendJson(res, 201, { room: engine.serializeForPlayer(room, user.id) });
        return;
      }

      // Join room via signed QR invitation link
      if (req.method === 'POST' && pathname === '/api/rooms/join-invite') {
        const { user } = await requireAuth(req);
        const body = await readJsonBody(req);
        const appVersion = req.headers['x-app-version'] ?? cfg.appVersion;
        const room = engine.validateAndJoinByInvite(body, user, { appVersion: String(appVersion) });
        sendJson(res, 200, { room: engine.serializeForPlayer(room, user.id) });
        return;
      }

      // Join room
      const joinMatch = pathname.match(/^\/api\/rooms\/([^/]+)\/join$/);
      if (req.method === 'POST' && joinMatch) {
        const { user } = await requireAuth(req);
        const appVersion = req.headers['x-app-version'] ?? cfg.appVersion;
        const room = engine.joinRoom(joinMatch[1], user, { appVersion: String(appVersion) });
        sendJson(res, 200, { room: engine.serializeForPlayer(room, user.id) });
        return;
      }

      // Get room state
      const roomMatch = pathname.match(/^\/api\/rooms\/([^/]+)$/);
      if (req.method === 'GET' && roomMatch) {
        const { user } = await requireAuth(req);
        const code = normalizeRoomCode(roomMatch[1]);
        const room = engine.getRoom(code);
        if (!room || room.status === 'closed') {
          throw new AppError(404, 'ROOM_NOT_FOUND', 'This room is no longer available.');
        }
        if (!room.players.some((p) => p.id === user.id)) {
          throw new AppError(403, 'NOT_IN_ROOM', 'Join the room first to view its state.');
        }
        sendJson(res, 200, { room: engine.serializeForPlayer(room, user.id) });
        return;
      }

      // Update room settings
      const settingsMatch = pathname.match(/^\/api\/rooms\/([^/]+)\/settings$/);
      if (req.method === 'PUT' && settingsMatch) {
        const { user } = await requireAuth(req);
        const body = await readJsonBody(req);
        const room = engine.updateSetup(settingsMatch[1], user.id, body);
        sendJson(res, 200, { room: engine.serializeForPlayer(room, user.id) });
        return;
      }

      // Start match
      const startMatch = pathname.match(/^\/api\/rooms\/([^/]+)\/start$/);
      if (req.method === 'POST' && startMatch) {
        const { user } = await requireAuth(req);
        const room = engine.startMatch(startMatch[1], user.id);
        sendJson(res, 200, { room: engine.serializeForPlayer(room, user.id) });
        return;
      }

      // Leave room
      const leaveMatch = pathname.match(/^\/api\/rooms\/([^/]+)\/leave$/);
      if (req.method === 'POST' && leaveMatch) {
        const { user } = await requireAuth(req);
        engine.leaveRoom(leaveMatch[1], user.id);
        sendJson(res, 200, { ok: true });
        return;
      }

      // Close room
      const closeMatch = pathname.match(/^\/api\/rooms\/([^/]+)\/close$/);
      if (req.method === 'POST' && closeMatch) {
        const { user } = await requireAuth(req);
        engine.closeRoom(closeMatch[1], user.id);
        sendJson(res, 200, { ok: true });
        return;
      }

      // Return to lobby (rematch)
      const lobbyMatch = pathname.match(/^\/api\/rooms\/([^/]+)\/rematch$/);
      if (req.method === 'POST' && lobbyMatch) {
        const { user } = await requireAuth(req);
        const room = engine.returnToLobby(lobbyMatch[1], user.id);
        sendJson(res, 200, { room: engine.serializeForPlayer(room, user.id) });
        return;
      }

      // Kick player
      const kickMatch = pathname.match(/^\/api\/rooms\/([^/]+)\/kick$/);
      if (req.method === 'POST' && kickMatch) {
        const { user } = await requireAuth(req);
        const body = await readJsonBody(req);
        const room = engine.kickPlayer(kickMatch[1], user.id, body.userId);
        sendJson(res, 200, { room: engine.serializeForPlayer(room, user.id) });
        return;
      }

      // BLE proximity scan report (authoritative auto-transfer & battle trigger engine).
      const proxMatch = pathname.match(/^\/api\/rooms\/([^/]+)\/proximity$/);
      if (req.method === 'POST' && proxMatch) {
        const { user } = await requireAuth(req);
        const body = await readJsonBody(req);
        const { room, transferred, battleTriggered } = engine.reportProximity(
          proxMatch[1],
          user.id,
          body.readings ?? [],
        );
        sendJson(res, 200, {
          transferred,
          battleTriggered: Boolean(battleTriggered),
          room: engine.serializeForPlayer(room, user.id),
        });
        return;
      }

      // Hidden voting for Double Bomb Scenario A (two different holders).
      const voteMatch = pathname.match(/^\/api\/rooms\/([^/]+)\/vote$/);
      if (req.method === 'POST' && voteMatch) {
        const { user } = await requireAuth(req);
        const body = await readJsonBody(req);
        const { room, finalized } = engine.castVote(voteMatch[1], user.id, body.choice);
        sendJson(res, 200, { finalized, room: engine.serializeForPlayer(room, user.id) });
        return;
      }

      const voteFinalizeMatch = pathname.match(/^\/api\/rooms\/([^/]+)\/vote\/finalize$/);
      if (req.method === 'POST' && voteFinalizeMatch) {
        const { user } = await requireAuth(req);
        const room = engine.finalizeVoting(voteFinalizeMatch[1], user.id);
        sendJson(res, 200, { room: engine.serializeForPlayer(room, user.id) });
        return;
      }

      // Double Bomb mini-game challenge endpoints (authoritative server validation).
      const challengeStartMatch = pathname.match(/^\/api\/rooms\/([^/]+)\/challenge\/start$/);
      if (req.method === 'POST' && challengeStartMatch) {
        const { user } = await requireAuth(req);
        const body = await readJsonBody(req);
        engine.startDoubleBombChallenge(challengeStartMatch[1], user.id, {
          playerIds: body.playerIds,
          forcedType: body.forcedType ?? null,
        });
        sendJson(res, 200, { challenge: engine.getChallengeState(challengeStartMatch[1]) });
        return;
      }

      const challengeActionMatch = pathname.match(/^\/api\/rooms\/([^/]+)\/challenge\/action$/);
      if (req.method === 'POST' && challengeActionMatch) {
        const { user } = await requireAuth(req);
        const body = await readJsonBody(req);
        const outcome = engine.submitChallengeAction(challengeActionMatch[1], user.id, body);
        sendJson(res, 200, {
          accepted: outcome.accepted,
          finished: outcome.finished,
          reason: outcome.reason,
          challenge: engine.getChallengeState(challengeActionMatch[1]),
        });
        return;
      }

      const challengeGetMatch = pathname.match(/^\/api\/rooms\/([^/]+)\/challenge$/);
      if (req.method === 'GET' && challengeGetMatch) {
        const { user } = await requireAuth(req);
        const code = normalizeRoomCode(challengeGetMatch[1]);
        const room = engine.getRoom(code);
        if (!room || !room.players.some((p) => p.id === user.id)) {
          throw new AppError(403, 'NOT_IN_ROOM', 'Join the room first.');
        }
        sendJson(res, 200, { challenge: engine.getChallengeState(code) });
        return;
      }

      const challengeClearMatch = pathname.match(/^\/api\/rooms\/([^/]+)\/challenge\/clear$/);
      if (req.method === 'POST' && challengeClearMatch) {
        const { user } = await requireAuth(req);
        engine.clearChallenge(challengeClearMatch[1], user.id);
        sendJson(res, 200, { ok: true });
        return;
      }

      // Manual pass is disabled — transfers happen strictly via BLE proximity.
      const passMatch = pathname.match(/^\/api\/rooms\/([^/]+)\/pass$/);
      if (req.method === 'POST' && passMatch) {
        await requireAuth(req);
        engine.transferBomb();
        return;
      }

      sendJson(res, 404, { code: 'NOT_FOUND', message: 'Endpoint not found.' });
    } catch (err) {
      if (err instanceof AppError) {
        sendJson(res, err.status, { code: err.code, message: err.message });
      } else {
        console.error('[hot-potato] Unhandled HTTP error:', err?.message ?? err);
        sendJson(res, 500, { code: 'INTERNAL_ERROR', message: 'An unexpected server error occurred.' });
      }
    }
  });

  // WebSocket server on /ws — disable perMessageDeflate for minimal latency on small game frames.
  const wss = new WebSocketServer({ noServer: true, perMessageDeflate: false });

  server.on('upgrade', async (req, socket, head) => {
    // Disable Nagle's algorithm so tiny bomb-transfer frames flush instantly over TCP.
    if (typeof socket.setNoDelay === 'function') {
      socket.setNoDelay(true);
    }
    const url = new URL(req.url ?? '/', `http://${req.headers.host ?? 'localhost'}`);
    if (url.pathname !== '/ws') {
      socket.destroy();
      return;
    }
    const token = extractToken(req, url);
    let user = null;
    try {
      user = await db.authenticateToken(token);
    } catch {
      user = null;
    }
    if (!user) {
      socket.write('HTTP/1.1 401 Unauthorized\r\n\r\n');
      socket.destroy();
      return;
    }
    wss.handleUpgrade(req, socket, head, (ws) => {
      wss.emit('connection', ws, user, token);
    });
  });

  wss.on('connection', (ws, user, token) => {
    let set = socketsByUser.get(user.id);
    if (!set) {
      set = new Set();
      socketsByUser.set(user.id, set);
    }
    set.add(ws);
    socketMeta.set(ws, {
      userId: user.id,
      token,
      user,
      authCheckedAt: Date.now(),
      roomCode: null,
    });

    const active = engine.markConnected(user.id, true);
    sendWs(ws, 'connected', {
      user,
      serverTime: Date.now(),
      version: cfg.appVersion,
      room: active ? engine.serializeForPlayer(active, user.id) : null,
    });

    ws.isAlive = true;
    ws.on('pong', () => {
      ws.isAlive = true;
    });

    ws.on('message', async (rawBuf) => {
      let msg;
      try {
        msg = JSON.parse(rawBuf.toString('utf8'));
      } catch {
        sendWs(ws, 'error', { code: 'INVALID_JSON', message: 'WebSocket message must be valid JSON.' });
        return;
      }

      // Fast path: reuse verified WS session for up to 15s instead of hammering PostgreSQL
      // with SELECT + UPDATE on every single BLE proximity frame!
      const meta = socketMeta.get(ws);
      const nowMs = Date.now();
      let freshUser = meta?.user ?? null;
      const { type, payload = {}, requestId } = msg ?? {};
      const isHotFrame =
        type === 'proximity_report' || type === 'ping' || type === 'challenge_action';

      if (!freshUser || !isHotFrame || !meta || nowMs - meta.authCheckedAt >= WS_AUTH_CACHE_MS) {
        try {
          freshUser = await db.authenticateToken(token);
          if (meta && freshUser) {
            meta.user = freshUser;
            meta.authCheckedAt = nowMs;
          }
        } catch {
          freshUser = null;
        }
      }
      if (!freshUser) {
        sendWs(ws, 'error', { code: 'UNAUTHORIZED', message: 'Session expired. Please log in again.' });
        ws.close(4001, 'Unauthorized');
        return;
      }

      try {
        switch (type) {
          case 'ping':
            sendWs(ws, 'pong', { serverTime: Date.now(), requestId });
            break;
          case 'sync_room': {
            const room = payload.code
              ? engine.getRoom(payload.code)
              : engine.getActiveRoomForUser(freshUser.id);
            if (!room || !room.players.some((p) => p.id === freshUser.id)) {
              sendWs(ws, 'room_state', null);
            } else {
              sendWs(ws, 'room_state', engine.serializeForPlayer(room, freshUser.id));
            }
            break;
          }
          case 'create_room': {
            const room = engine.createRoom(freshUser, payload.setup ?? payload);
            sendWs(ws, 'ack', { requestId, ok: true, code: room.code });
            break;
          }
          case 'join_room': {
            const room = engine.joinRoom(payload.code, freshUser, {
              appVersion: payload.appVersion ?? cfg.appVersion,
            });
            sendWs(ws, 'ack', { requestId, ok: true, code: room.code });
            break;
          }
          case 'join_invite': {
            const room = engine.validateAndJoinByInvite(payload, freshUser, {
              appVersion: payload.appVersion ?? cfg.appVersion,
            });
            sendWs(ws, 'ack', { requestId, ok: true, code: room.code });
            break;
          }
          case 'update_settings': {
            engine.updateSetup(payload.code, freshUser.id, payload.setup ?? payload);
            sendWs(ws, 'ack', { requestId, ok: true });
            break;
          }
          case 'start_match': {
            engine.startMatch(payload.code, freshUser.id);
            sendWs(ws, 'ack', { requestId, ok: true });
            break;
          }
          case 'proximity_report': {
            const { transferred, battleTriggered } = engine.reportProximity(
              payload.code,
              freshUser.id,
              payload.readings ?? [],
            );
            if (requestId) {
              sendWs(ws, 'ack', {
                requestId,
                ok: true,
                transferred,
                battleTriggered: Boolean(battleTriggered),
              });
            }
            break;
          }
          case 'cast_vote': {
            const { finalized } = engine.castVote(payload.code, freshUser.id, payload.choice);
            sendWs(ws, 'ack', { requestId, ok: true, finalized });
            break;
          }
          case 'finalize_vote': {
            engine.finalizeVoting(payload.code, freshUser.id);
            sendWs(ws, 'ack', { requestId, ok: true });
            break;
          }
          case 'challenge_start': {
            engine.startDoubleBombChallenge(payload.code, freshUser.id, {
              playerIds: payload.playerIds,
              forcedType: payload.forcedType ?? null,
            });
            sendWs(ws, 'ack', { requestId, ok: true });
            break;
          }
          case 'challenge_action': {
            const outcome = engine.submitChallengeAction(payload.code, freshUser.id, payload.action ?? payload);
            sendWs(ws, 'ack', {
              requestId,
              ok: true,
              accepted: outcome.accepted,
              finished: outcome.finished,
              reason: outcome.reason,
            });
            break;
          }
          case 'challenge_sync': {
            sendWs(ws, 'challenge_state', {
              roomCode: normalizeRoomCode(payload.code),
              challenge: engine.getChallengeState(payload.code),
            });
            break;
          }
          case 'challenge_clear': {
            engine.clearChallenge(payload.code, freshUser.id);
            sendWs(ws, 'ack', { requestId, ok: true });
            break;
          }
          case 'pass_bomb': {
            engine.transferBomb();
            break;
          }
          case 'kick_player': {
            engine.kickPlayer(payload.code, freshUser.id, payload.userId);
            sendWs(ws, 'ack', { requestId, ok: true });
            break;
          }
          case 'leave_room': {
            engine.leaveRoom(payload.code, freshUser.id);
            sendWs(ws, 'ack', { requestId, ok: true });
            break;
          }
          case 'close_room': {
            engine.closeRoom(payload.code, freshUser.id);
            sendWs(ws, 'ack', { requestId, ok: true });
            break;
          }
          case 'rematch': {
            engine.returnToLobby(payload.code, freshUser.id);
            sendWs(ws, 'ack', { requestId, ok: true });
            break;
          }
          default:
            sendWs(ws, 'error', { code: 'UNKNOWN_MESSAGE', message: `Unknown message type: ${String(type)}`, requestId });
        }
      } catch (err) {
        if (err instanceof AppError) {
          sendWs(ws, 'error', { code: err.code, message: err.message, requestId });
        } else {
          console.error('[hot-potato] Unhandled WS error:', err?.message ?? err);
          sendWs(ws, 'error', { code: 'INTERNAL_ERROR', message: 'Action could not be processed.', requestId });
        }
      }
    });

    ws.on('close', () => {
      const meta = socketMeta.get(ws);
      if (!meta) return;
      const userSockets = socketsByUser.get(meta.userId);
      if (userSockets) {
        userSockets.delete(ws);
        if (userSockets.size === 0) {
          socketsByUser.delete(meta.userId);
          engine.markConnected(meta.userId, false);
        }
      }
    });
  });

  const tickTimer = setInterval(() => {
    engine.tick(Date.now());
  }, cfg.tickIntervalMs);

  const heartbeatTimer = setInterval(() => {
    for (const ws of wss.clients) {
      if (ws.isAlive === false) {
        ws.terminate();
        continue;
      }
      ws.isAlive = false;
      ws.ping();
    }
    db.purgeExpiredSessions(Date.now());
  }, 30_000);

  async function start() {
    if (typeof db.init === 'function') {
      await db.init();
      console.log('[hot-potato] Connected to PostgreSQL database.');
    } else {
      console.log(`[hot-potato] Using SQLite database at ${cfg.dbPath}`);
    }
    await new Promise((resolve) => server.listen(cfg.port, cfg.host, resolve));
    const addr = server.address();
    return addr;
  }

  async function stop() {
    clearInterval(tickTimer);
    clearInterval(heartbeatTimer);
    for (const ws of wss.clients) {
      ws.terminate();
    }
    await new Promise((resolve) => wss.close(resolve));
    await new Promise((resolve) => server.close(resolve));
    await db.close();
  }

  return { server, wss, db, engine, start, stop };
}

// Start server when invoked directly (`node src/server.js`).
const isMain = process.argv[1] && pathToFileURL(path.resolve(process.argv[1])).href === import.meta.url;
if (isMain) {
  const app = createHotPotatoServer();
  app.start().then((addr) => {
    const port = typeof addr === 'object' && addr ? addr.port : config.port;
    console.log(`[hot-potato] Server listening on http://${config.host}:${port} (WS: /ws)`);
  });

  const shutdown = async () => {
    console.log('\n[hot-potato] Shutting down...');
    await app.stop();
    process.exit(0);
  };
  process.on('SIGINT', shutdown);
  process.on('SIGTERM', shutdown);
}
