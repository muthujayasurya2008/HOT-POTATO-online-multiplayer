import assert from 'node:assert/strict';
import { describe, it, before, after } from 'node:test';
import { WebSocket } from 'ws';
import { createHotPotatoServer } from '../src/server.js';

function createClient(baseUrl, wsUrl) {
  let token = null;
  let user = null;
  let ws = null;
  const messages = [];
  const waiters = [];

  async function req(method, path, body = undefined, headers = {}) {
    const res = await fetch(`${baseUrl}${path}`, {
      method,
      headers: {
        'Content-Type': 'application/json',
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
        ...headers,
      },
      body: body !== undefined ? JSON.stringify(body) : undefined,
    });
    const data = await res.json();
    return { status: res.status, data };
  }

  function handleMessage(raw) {
    const parsed = JSON.parse(raw.toString('utf8'));
    messages.push(parsed);
    for (let i = waiters.length - 1; i >= 0; i -= 1) {
      const w = waiters[i];
      if (w.predicate(parsed)) {
        waiters.splice(i, 1);
        clearTimeout(w.timer);
        w.resolve(parsed);
      }
    }
  }

  async function connectWs() {
    ws = new WebSocket(`${wsUrl}?token=${encodeURIComponent(token)}`);
    ws.on('message', handleMessage);
    await new Promise((resolve, reject) => {
      ws.once('open', resolve);
      ws.once('error', reject);
    });
    return waitFor((m) => m.type === 'connected');
  }

  function disconnectWs() {
    if (ws) {
      const s = ws;
      ws = null;
      return new Promise((resolve) => {
        if (s.readyState === WebSocket.CLOSED) return resolve();
        s.once('close', resolve);
        s.close();
      });
    }
    return Promise.resolve();
  }

  function sendWs(type, payload = {}, requestId = undefined) {
    ws.send(JSON.stringify({ type, payload, requestId }));
  }

  function waitFor(predicate, timeoutMs = 4000) {
    const existing = messages.find(predicate);
    if (existing) {
      // Remove consumed matched message so consecutive waits get fresh events.
      messages.splice(messages.indexOf(existing), 1);
      return Promise.resolve(existing);
    }
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        const idx = waiters.findIndex((w) => w.timer === timer);
        if (idx >= 0) waiters.splice(idx, 1);
        reject(new Error(`Timed out waiting for WS event after ${timeoutMs}ms`));
      }, timeoutMs);
      waiters.push({ predicate, resolve, timer });
    });
  }

  function clearMessages() {
    messages.length = 0;
  }

  return {
    get token() { return token; },
    get user() { return user; },
    setAuth(u, t) { user = u; token = t; },
    req,
    connectWs,
    disconnectWs,
    sendWs,
    waitFor,
    clearMessages,
    async register(username, password) {
      const r = await req('POST', '/api/auth/register', { username, password });
      if (r.status === 201) { user = r.data.user; token = r.data.token; }
      return r;
    },
    async login(username, password) {
      const r = await req('POST', '/api/auth/login', { username, password });
      if (r.status === 200) { user = r.data.user; token = r.data.token; }
      return r;
    },
  };
}

describe('HOT POTATO authoritative multiplayer backend', () => {
  let app;
  let baseUrl;
  let wsUrl;

  before(async () => {
    app = createHotPotatoServer({
      port: 0,
      host: '127.0.0.1',
      dbPath: ':memory:',
      countdownMs: 250,
      countdownGoDelayMs: 50,
      proximityRssiThreshold: -45,
      proximityCooldownMs: 350, // Shortened strictly for fast deterministic cooldown tests
      proximityConsecutiveHits: 3,
      proximityReportMaxAgeMs: 2000,
      reconnectGraceMs: 400,
      tickIntervalMs: 30,
      minDurationSec: 1, // Relaxed strictly for fast deterministic tests
      rateLimitAuthMax: 1000,
    });
    const addr = await app.start();
    baseUrl = `http://127.0.0.1:${addr.port}`;
    wsUrl = `ws://127.0.0.1:${addr.port}/ws`;
  });

  after(async () => {
    await app.stop();
  });

  it('registers users, hashes passwords, rejects duplicate & wrong password, supports password change & logout', async () => {
    const a = createClient(baseUrl, wsUrl);
    const reg = await a.register('Nova', 'secret123');
    assert.equal(reg.status, 201);
    assert.equal(reg.data.user.username, 'Nova');
    assert.ok(reg.data.token);

    // Ensure password is NOT stored in plaintext in SQLite.
    const rawUser = app.db.db.prepare('SELECT password_hash, password_salt FROM users WHERE username = ?').get('Nova');
    assert.ok(rawUser.password_hash !== 'secret123');
    assert.ok(rawUser.password_hash.length >= 64);
    assert.ok(rawUser.password_salt.length >= 16);

    // Duplicate registration rejected (case-insensitive).
    const dup = await createClient(baseUrl, wsUrl).register('nova', 'anotherpass');
    assert.equal(dup.status, 409);

    // Wrong password rejected.
    const bad = await createClient(baseUrl, wsUrl).login('Nova', 'wrongpass');
    assert.equal(bad.status, 401);

    // Correct login succeeds.
    const goodClient = createClient(baseUrl, wsUrl);
    const good = await goodClient.login('Nova', 'secret123');
    assert.equal(good.status, 200);
    const oldToken = a.token;

    // Change password rejects wrong current password.
    const badPw = await goodClient.req('POST', '/api/auth/password', {
      currentPassword: 'nope',
      newPassword: 'newpassword1',
    });
    assert.equal(badPw.status, 401);

    // Valid password change issues new token and revokes old tokens.
    const okPw = await goodClient.req('POST', '/api/auth/password', {
      currentPassword: 'secret123',
      newPassword: 'newpassword1',
    });
    assert.equal(okPw.status, 200);
    assert.ok(okPw.data.token);

    const staleCheck = await fetch(`${baseUrl}/api/auth/me`, {
      headers: { Authorization: `Bearer ${oldToken}` },
    });
    assert.equal(staleCheck.status, 401);

    // Login with new password succeeds, then logout invalidates token.
    const reloginClient = createClient(baseUrl, wsUrl);
    const relogin = await reloginClient.login('Nova', 'newpassword1');
    assert.equal(relogin.status, 200);
    await reloginClient.req('POST', '/api/auth/logout');
    const afterLogout = await reloginClient.req('GET', '/api/auth/me');
    assert.equal(afterLogout.status, 401);
  });

  it('supports Classic Bomb BLE proximity auto-pass, blocks manual pass, enforces -55 dBm & cooldown, records history', async () => {
    const p1 = createClient(baseUrl, wsUrl);
    const p2 = createClient(baseUrl, wsUrl);
    const p3 = createClient(baseUrl, wsUrl);
    await p1.register('Alice', 'password1');
    await p2.register('Bob', 'password2');
    await p3.register('Cara', 'password3');
    await p1.connectWs();
    await p2.connectWs();
    await p3.connectWs();

    // Unsupported version rejected.
    const created = await p1.req('POST', '/api/rooms', { mode: 'classic', duration: 15, privacy: 'Nearby' });
    assert.equal(created.status, 201);
    const code = created.data.room.code;
    assert.equal(code.length, 6);

    const badVer = await p2.req('POST', `/api/rooms/${code}/join`, undefined, { 'X-App-Version': '9.9.9' });
    assert.equal(badVer.status, 426);

    // Nearby discovery lists room.
    const nearby = await p2.req('GET', '/api/rooms/nearby');
    assert.equal(nearby.status, 200);
    assert.ok(nearby.data.rooms.some((r) => r.code === code));

    // Join room (p2, p3).
    assert.equal((await p2.req('POST', `/api/rooms/${code}/join`)).status, 200);
    assert.equal((await p3.req('POST', `/api/rooms/${code}/join`)).status, 200);

    // Non-host cannot start match.
    assert.equal((await p2.req('POST', `/api/rooms/${code}/start`)).status, 403);

    const roomObj = app.engine.getRoom(code);

    p1.clearMessages();
    p2.clearMessages();
    p3.clearMessages();
    assert.equal((await p1.req('POST', `/api/rooms/${code}/start`)).status, 200);

    const s1 = await p1.waitFor((m) => m.type === 'room_state' && m.payload.status === 'active');
    roomObj.match.deadline = Date.now() + 1400;
    const holders = s1.payload.match.holders;
    assert.equal(holders.length, 1);

    const clients = [p1, p2, p3];
    const holderClient = clients.find((c) => c.user.id === holders[0]);
    const otherClients = clients.filter((c) => c.user.id !== holders[0]);
    const closeTarget = otherClients[0];
    const farTarget = otherClients[1];
    const closeTag = roomObj.match.bleTagByUser.get(closeTarget.user.id);
    const farTag = roomObj.match.bleTagByUser.get(farTarget.user.id);
    const holderTag = roomObj.match.bleTagByUser.get(holderClient.user.id);

    // Manual pass API MUST be disabled.
    const manual = await holderClient.req('POST', `/api/rooms/${code}/pass`, {
      targetUserId: closeTarget.user.id,
      bombIndex: 0,
    });
    assert.equal(manual.status, 403);
    assert.equal(manual.data.code, 'PROXIMITY_ONLY');

    // Reading merely nearby (-55 dBm) must NOT transfer anymore with tight -45 dBm tap range!
    for (let i = 0; i < 3; i += 1) {
      const nearby = await holderClient.req('POST', `/api/rooms/${code}/proximity`, {
        readings: [{ tag: farTag, rssi: -55 }],
      });
      assert.equal(nearby.status, 200);
      assert.equal(nearby.data.transferred, false);
      assert.equal(nearby.data.room.match.holders[0], holderClient.user.id);
    }

    // Two touch-level readings (-42 dBm) start streak but do not fire yet (needs 3 hits).
    const hit1 = await holderClient.req('POST', `/api/rooms/${code}/proximity`, {
      readings: [{ tag: closeTag, rssi: -42 }, { tag: farTag, rssi: -68 }],
    });
    assert.equal(hit1.data.transferred, false);
    const hit2 = await holderClient.req('POST', `/api/rooms/${code}/proximity`, {
      readings: [{ tag: closeTag, rssi: -41 }, { tag: farTag, rssi: -66 }],
    });
    assert.equal(hit2.data.transferred, false);

    // Third consecutive touch-level reading automatically transfers to closest phone!
    const hit3 = await holderClient.req('POST', `/api/rooms/${code}/proximity`, {
      readings: [{ tag: closeTag, rssi: -39 }, { tag: farTag, rssi: -66 }],
    });
    assert.equal(hit3.status, 200);
    assert.equal(hit3.data.transferred, true);
    assert.equal(hit3.data.room.match.holders[0], closeTarget.user.id);

    // Immediate NFC tap back within cooldown window MUST be blocked (anti-ping-pong).
    const blockedNfc = await closeTarget.req('POST', `/api/rooms/${code}/proximity`, {
      readings: [{ tag: holderTag, source: 'nfc' }],
    });
    assert.equal(blockedNfc.data.transferred, false);
    assert.equal(blockedNfc.data.room.match.holders[0], closeTarget.user.id);

    // Wait for cooldown to expire (350ms test cooldown), then confirm 1-hit NFC tap passes back instantly!
    await new Promise((r) => setTimeout(r, 420));
    const nfcPassBack = await closeTarget.req('POST', `/api/rooms/${code}/proximity`, {
      readings: [{ tag: holderTag, source: 'nfc' }],
    });
    assert.equal(nfcPassBack.data.transferred, true);
    assert.equal(nfcPassBack.data.room.match.holders[0], holderClient.user.id);

    // Wait for match explosion result.
    const res1 = await p1.waitFor((m) => m.type === 'match_result', 5000);
    assert.equal(res1.payload.status, 'finished');
    assert.deepEqual(res1.payload.lastResult.finalHolderIds, [holderClient.user.id]);

    // Verify match history persisted for both winner and loser.
    const loserHist = await holderClient.req('GET', '/api/history');
    assert.equal(loserHist.status, 200);
    assert.equal(loserHist.data.history[0].outcome, 'lost');
    assert.equal(loserHist.data.stats.losses, 1);

    const winnerHist = await closeTarget.req('GET', '/api/history');
    assert.equal(winnerHist.data.history[0].outcome, 'won');
    assert.equal(winnerHist.data.stats.wins, 1);

    await Promise.all([p1.disconnectWs(), p2.disconnectWs(), p3.disconnectWs()]);
  });

  it('enforces Double Bomb transfers (both bombs allowed on one holder)', async () => {
    const p1 = createClient(baseUrl, wsUrl);
    const p2 = createClient(baseUrl, wsUrl);
    const p3 = createClient(baseUrl, wsUrl);
    assert.equal((await p1.register('Double1', 'password1')).status, 201);
    assert.equal((await p2.register('Double2', 'password2')).status, 201);
    assert.equal((await p3.register('Double3', 'password3')).status, 201);
    await p1.connectWs();
    await p2.connectWs();
    await p3.connectWs();

    const { data } = await p1.req('POST', '/api/rooms', { mode: 'double', duration: 20, privacy: 'Private' });
    const code = data.room.code;
    await p2.req('POST', `/api/rooms/${code}/join`);
    await p3.req('POST', `/api/rooms/${code}/join`);
    await p1.req('POST', `/api/rooms/${code}/start`);

    const state = await p1.waitFor((m) => m.type === 'room_state' && m.payload.status === 'active');
    const [h0, h1] = state.payload.match.holders;
    assert.notEqual(h0, h1);

    const roomObj = app.engine.getRoom(code);
    const byId = new Map([[p1.user.id, p1], [p2.user.id, p2], [p3.user.id, p3]]);
    const h1Tag = roomObj.match.bleTagByUser.get(h1);
    const freeId = [p1.user.id, p2.user.id, p3.user.id].find((id) => id !== h0 && id !== h1);
    const freeTag = roomObj.match.bleTagByUser.get(freeId);

    // Two bomb holders tapping backs via NFC in Double Bomb mode now transfers (both bombs allowed on same player).
    const stacked = await byId.get(h0).req('POST', `/api/rooms/${code}/proximity`, {
      readings: [{ tag: h1Tag, source: 'nfc' }],
    });
    assert.equal(stacked.data.transferred, true);
    assert.deepEqual(stacked.data.room.match.holders, [h1, h1]);

    // When the free third player taps the double holder during Bomb 0's cooldown,
    // Bomb 0 stays locked on h1 and the eligible Bomb 1 transfers cleanly in 1 hit!
    const passed = await byId.get(h1).req('POST', `/api/rooms/${code}/proximity`, {
      readings: [{ tag: freeTag, source: 'nfc' }],
    });
    assert.equal(passed.data.transferred, true);
    assert.deepEqual(passed.data.room.match.holders, [h1, freeId]);

    await p1.req('POST', `/api/rooms/${code}/close`);
    await Promise.all([p1.disconnectWs(), p2.disconnectWs(), p3.disconnectWs()]);
  });

  it('strictly hides bomb holder in Invisible Bomb mode (even from the host), uses instant proximity only, and reveals only on explosion', async () => {
    const p1 = createClient(baseUrl, wsUrl);
    const p2 = createClient(baseUrl, wsUrl);
    const p3 = createClient(baseUrl, wsUrl);
    await p1.register('InvHost', 'password1');
    await p2.register('InvP2', 'password2');
    await p3.register('InvP3', 'password3');
    await p1.connectWs();
    await p2.connectWs();
    await p3.connectWs();

    const { data } = await p1.req('POST', '/api/rooms', { mode: 'invisible', duration: 20, privacy: 'Private' });
    const code = data.room.code;
    await p2.req('POST', `/api/rooms/${code}/join`);
    await p3.req('POST', `/api/rooms/${code}/join`);

    const roomObj = app.engine.getRoom(code);

    p1.clearMessages();
    p2.clearMessages();
    p3.clearMessages();
    await p1.req('POST', `/api/rooms/${code}/start`);

    const [s1, s2, s3] = await Promise.all([
      p1.waitFor((m) => m.type === 'room_state' && m.payload.status === 'active'),
      p2.waitFor((m) => m.type === 'room_state' && m.payload.status === 'active'),
      p3.waitFor((m) => m.type === 'room_state' && m.payload.status === 'active'),
    ]);
    roomObj.match.deadline = Date.now() + 1200;

    const states = [s1.payload, s2.payload, s3.payload];
    const holders = states.filter((s) => s.match.youHoldBomb);
    const nonHolders = states.filter((s) => !s.match.youHoldBomb);
    assert.equal(holders.length, 1);
    assert.equal(nonHolders.length, 2);

    // Every single client (holder and non-holders, including host) has null public fields AND no 10s hold timer!
    const roomTags = new Set(states.map((s) => s.match.ble.roomTag));
    assert.equal(roomTags.size, 1);
    for (const s of states) {
      assert.equal(s.match.secretMode, true);
      assert.equal(s.match.holders, null);
      assert.equal(s.match.pending, null);
      assert.equal(s.match.passed, null);
      assert.equal(s.match.holdUntil, null);
      assert.equal(s.match.ble.cooldownUntil, null);
      assert.equal(typeof s.match.ble.myTag, 'string');
    }

    // Proximity pass transfers silently to close player!
    const clients = [p1, p2, p3];
    const firstHolderId = roomObj.match.holders[0];
    const holderClient = clients.find((c) => c.user.id === firstHolderId);
    const targetClient = clients.find((c) => c.user.id !== firstHolderId);
    const targetTag = roomObj.match.bleTagByUser.get(targetClient.user.id);

    holderClient.clearMessages();
    targetClient.clearMessages();
    await holderClient.req('POST', `/api/rooms/${code}/proximity`, {
      readings: [{ tag: targetTag, source: 'nfc' }],
    });
    assert.equal(roomObj.match.holders[0], targetClient.user.id);

    // Confirm target now sees youHoldBomb=true while public fields remain null.
    const targetUpdate = await targetClient.waitFor((m) => m.type === 'room_state' && m.payload.match?.youHoldBomb === true);
    assert.equal(targetUpdate.payload.match.holders, null);
    assert.equal(targetUpdate.payload.match.passed, null);
    assert.equal(targetUpdate.payload.match.ble.cooldownUntil, null);

    // Result reveals final holder only after match ends.
    const result = await p1.waitFor((m) => m.type === 'match_result', 5000);
    assert.deepEqual(result.payload.lastResult.finalHolderIds, [targetClient.user.id]);

    await Promise.all([p1.disconnectWs(), p2.disconnectWs(), p3.disconnectWs()]);
  });

  it('handles player disconnect, reconnection, host disconnect promotion, and room close', async () => {
    const host = createClient(baseUrl, wsUrl);
    const guest = createClient(baseUrl, wsUrl);
    await host.register('HostGuy', 'password1');
    await guest.register('GuestGal', 'password2');
    await host.connectWs();
    await guest.connectWs();

    const { data } = await host.req('POST', '/api/rooms', { mode: 'classic', duration: 30, privacy: 'Private' });
    const code = data.room.code;
    await guest.req('POST', `/api/rooms/${code}/join`);

    // Disconnect guest and verify server marks disconnected.
    host.clearMessages();
    await guest.disconnectWs();
    const disc = await host.waitFor((m) => m.type === 'room_state' && m.payload.players.some((p) => p.id === guest.user.id && !p.connected));
    assert.ok(disc);

    // Reconnect guest promptly before grace expiry and verify state restored.
    const recon = await guest.connectWs();
    assert.equal(recon.payload.room.code, code);
    const back = await host.waitFor((m) => m.type === 'room_state' && m.payload.players.every((p) => p.connected));
    assert.ok(back);

    // Now disconnect host and let reconnect grace expire -> guest is promoted to host!
    await host.disconnectWs();
    const promoted = await guest.waitFor((m) => m.type === 'room_state' && m.payload.hostUserId === guest.user.id, 3000);
    assert.equal(promoted.payload.hostUserId, guest.user.id);

    // New host closes room -> closed error on rejoin.
    assert.equal((await guest.req('POST', `/api/rooms/${code}/close`)).status, 200);
    const rejoinClosed = await host.req('POST', `/api/rooms/${code}/join`);
    assert.equal(rejoinClosed.status, 410);
    assert.equal(rejoinClosed.data.code, 'ROOM_CLOSED');

    await guest.disconnectWs();
  });
});
