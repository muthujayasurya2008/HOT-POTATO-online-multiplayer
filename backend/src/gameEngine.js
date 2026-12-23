import { config, MODES, PRIVACY_OPTIONS } from './config.js';
import {
  createId,
  generateHexTag,
  generateRoomCode,
  pickDistinctRandom,
  pickRandom,
  signRoomInvite,
  verifyRoomInvite,
} from './crypto.js';
import { AppError } from './db.js';
import {
  applyChallengeAction,
  createChallenge,
  serializeChallenge,
} from './doubleBombChallenge.js';

export function minimumPlayersForMode(mode) {
  return mode === 'double' ? 3 : 2;
}

export function validateSetup(raw = {}) {
  const mode = raw.mode ?? 'classic';
  if (!MODES.includes(mode)) {
    throw new AppError(400, 'INVALID_MODE', 'Choose Classic Bomb, Double Bomb, or Invisible Bomb.');
  }
  const duration = Number(raw.duration);
  if (!Number.isInteger(duration) || duration < config.minDurationSec || duration > config.maxDurationSec) {
    throw new AppError(
      400,
      'INVALID_DURATION',
      `Choose a duration from ${config.minDurationSec} to ${config.maxDurationSec} seconds.`,
    );
  }
  const privacy = raw.privacy ?? 'Private';
  if (!PRIVACY_OPTIONS.includes(privacy)) {
    throw new AppError(400, 'INVALID_PRIVACY', 'Choose Private or Nearby room privacy.');
  }
  return { mode, duration, privacy };
}

export function normalizeRoomCode(raw) {
  return String(raw ?? '')
    .toUpperCase()
    .replace(/[^A-Z0-9]/g, '')
    .slice(0, 6);
}

/**
 * Authoritative multiplayer game engine.
 *
 * Security invariants:
 * 1. Initial bomb assignment uses CSPRNG (crypto.randomInt). Host cannot pick holders.
 * 2. In 'invisible' mode during 'active' play, serialized state NEVER includes
 *    bomb holder IDs, pending transfers, or pass history for ANY client (including host).
 * 3. Every pass transfer validates room status, sender ownership, target eligibility,
 *    and idempotency key (actionId) to eliminate races and duplicate transfers.
 * 4. Server clock drives countdown, private hold timer, and detonation deadline.
 */
export class GameEngine {
  constructor(db, options = {}) {
    this.db = db;
    this.cfg = { ...config, ...options };
    /** @type {Map<string, object>} */
    this.rooms = new Map();
    /** @type {Map<string, string>} userId -> roomCode */
    this.userRoom = new Map();
    /** @type {((event: object) => void) | null} */
    this.onEvent = null;
    this.inviteSecret = this.cfg.inviteSecret || generateHexTag(32);
  }

  setEventListener(fn) {
    this.onEvent = fn;
  }

  #emit(room, type, extra = {}) {
    if (this.onEvent) {
      this.onEvent({ room, type, ...extra });
    }
  }

  #uniqueRoomCode() {
    for (let i = 0; i < 64; i += 1) {
      const candidate = generateRoomCode(6);
      if (!this.rooms.has(candidate) && !this.db.getRoomRecord(candidate)) {
        return candidate;
      }
    }
    throw new AppError(503, 'CODE_EXHAUSTION', 'Could not allocate a unique room code. Please try again.');
  }

  createRoom(user, setupInput, options = {}, now = Date.now()) {
    const setup = validateSetup(setupInput);
    const maxPlayers = Math.min(
      Math.max(minimumPlayersForMode(setup.mode), Number(options.maxPlayers ?? this.cfg.maxPlayersDefault)),
      500,
    );

    // Ensure creator cleanly leaves any previous lobby room.
    const existingCode = this.userRoom.get(user.id);
    if (existingCode) {
      const prev = this.rooms.get(existingCode);
      if (prev && (prev.status === 'lobby' || prev.status === 'finished')) {
        this.leaveRoom(existingCode, user.id, { now });
      }
    }

    const code = this.#uniqueRoomCode();
    const room = {
      code,
      inviteNonce: generateHexTag(6),
      hostUserId: user.id,
      setup,
      maxPlayers,
      status: 'lobby', // lobby | countdown | active | finished | closed
      createdAt: now,
      expiresAt: now + this.cfg.roomTtlMs,
      seatCounter: 1,
      players: [
        {
          id: user.id,
          name: user.displayName,
          color: user.avatarColor,
          connected: true,
          seatOrder: 0,
          joinedAt: now,
          disconnectedAt: null,
        },
      ],
      startsAt: null,
      match: null,
      voting: null,
      challenge: null,
      lastChallengeType: null,
      lastResult: null,
      processedActions: new Set(),
    };

    this.rooms.set(code, room);
    this.userRoom.set(user.id, code);
    this.db.saveRoom(room, now);
    this.db.upsertRoomPlayer(code, user.id, 0, true, now);
    this.#emit(room, 'room_updated');
    return room;
  }

  getRoom(codeRaw) {
    const code = normalizeRoomCode(codeRaw);
    return this.rooms.get(code) ?? null;
  }

  getActiveRoomForUser(userId) {
    const code = this.userRoom.get(userId);
    if (!code) return null;
    const room = this.rooms.get(code);
    if (!room || room.status === 'closed') {
      this.userRoom.delete(userId);
      return null;
    }
    return room;
  }

  listNearbyRooms(now = Date.now()) {
    const list = [];
    for (const room of this.rooms.values()) {
      if (
        room.setup.privacy === 'Nearby' &&
        room.status === 'lobby' &&
        room.expiresAt > now
      ) {
        list.push({
          code: room.code,
          mode: room.setup.mode,
          duration: room.setup.duration,
          playerCount: room.players.length,
          maxPlayers: room.maxPlayers,
          hostName: room.players.find((p) => p.id === room.hostUserId)?.name ?? 'Host',
        });
      }
    }
    return list;
  }

  joinRoom(codeRaw, user, { appVersion = this.cfg.appVersion, now = Date.now() } = {}) {
    if (appVersion && appVersion !== this.cfg.appVersion) {
      throw new AppError(426, 'UNSUPPORTED_VERSION', 'For a live match, all players need to use the same version of HOT POTATO.');
    }
    const code = normalizeRoomCode(codeRaw);
    if (code.length !== 6) {
      throw new AppError(400, 'INVALID_CODE_FORMAT', 'Enter a six-character room code.');
    }
    const room = this.rooms.get(code);
    if (!room) {
      const archived = this.db.getRoomRecord(code);
      if (archived) {
        if (archived.status === 'closed') {
          throw new AppError(410, 'ROOM_CLOSED', 'This room is no longer accepting players. Ask for a new code.');
        }
        if (archived.expires_at <= now) {
          throw new AppError(410, 'ROOM_EXPIRED', 'This invitation is no longer active. Get a fresh code from the host.');
        }
      }
      throw new AppError(404, 'ROOM_NOT_FOUND', 'Invalid room code. Check the six characters and try again.');
    }
    if (room.status === 'closed') {
      throw new AppError(410, 'ROOM_CLOSED', 'This room is no longer accepting players. Ask for a new code.');
    }
    if (room.expiresAt <= now) {
      room.status = 'closed';
      this.db.updateRoomStatus(room.code, 'closed', now);
      throw new AppError(410, 'ROOM_EXPIRED', 'This invitation is no longer active. Get a fresh code from the host.');
    }

    const existing = room.players.find((p) => p.id === user.id);
    if (existing) {
      existing.connected = true;
      existing.disconnectedAt = null;
      existing.name = user.displayName;
      existing.color = user.avatarColor;
      this.userRoom.set(user.id, code);
      this.db.setRoomPlayerConnected(code, user.id, true, now);
      this.#emit(room, 'room_updated');
      return room;
    }

    if (room.status === 'countdown' || room.status === 'active') {
      throw new AppError(409, 'MATCH_IN_PROGRESS', 'Match already started. Join the next round.');
    }
    if (room.players.length >= room.maxPlayers) {
      throw new AppError(409, 'ROOM_FULL', `This room has reached its limit of ${room.maxPlayers} players.`);
    }

    // Leave any previous lobby/finished room cleanly.
    const prevCode = this.userRoom.get(user.id);
    if (prevCode && prevCode !== code) {
      this.leaveRoom(prevCode, user.id, { now });
    }

    const player = {
      id: user.id,
      name: user.displayName,
      color: user.avatarColor,
      connected: true,
      seatOrder: room.seatCounter++,
      joinedAt: now,
      disconnectedAt: null,
    };
    room.players.push(player);
    room.expiresAt = now + this.cfg.roomTtlMs;
    this.userRoom.set(user.id, code);
    this.db.upsertRoomPlayer(code, user.id, player.seatOrder, true, now);
    this.db.saveRoom(room, now);
    this.#emit(room, 'room_updated');
    return room;
  }

  updateSetup(codeRaw, userId, setupInput, now = Date.now()) {
    const room = this.#requireRoom(codeRaw);
    this.#requireHost(room, userId);
    if (room.status !== 'lobby' && room.status !== 'finished') {
      throw new AppError(409, 'MATCH_ACTIVE', 'Game settings can only be changed between rounds.');
    }
    const setup = validateSetup(setupInput);
    room.setup = setup;
    room.expiresAt = now + this.cfg.roomTtlMs;
    this.db.saveRoom(room, now);
    this.#emit(room, 'room_updated');
    return room;
  }

  kickPlayer(codeRaw, hostId, targetUserId, now = Date.now()) {
    const room = this.#requireRoom(codeRaw);
    this.#requireHost(room, hostId);
    if (room.status !== 'lobby' && room.status !== 'finished') {
      throw new AppError(409, 'MATCH_ACTIVE', 'Players cannot be removed during a live match.');
    }
    if (targetUserId === hostId) {
      throw new AppError(400, 'CANNOT_KICK_HOST', 'Close the room instead of removing yourself.');
    }
    const idx = room.players.findIndex((p) => p.id === targetUserId);
    if (idx === -1) {
      throw new AppError(404, 'PLAYER_NOT_FOUND', 'Player is not in this room.');
    }
    const [removed] = room.players.splice(idx, 1);
    this.userRoom.delete(removed.id);
    this.db.removeRoomPlayer(room.code, removed.id);
    this.#emit(room, 'player_kicked', { targetUserId: removed.id });
    this.#emit(room, 'room_updated');
    return room;
  }

  closeRoom(codeRaw, userId, reason = 'closed', now = Date.now()) {
    const room = this.#requireRoom(codeRaw);
    this.#requireHost(room, userId);
    if (room.status === 'active' || room.status === 'countdown' || room.status === 'voting') {
      this.#persistCancelledMatch(room, now);
    }
    room.status = 'closed';
    room.match = null;
    room.voting = null;
    room.challenge = null;
    room.startsAt = null;
    for (const p of room.players) {
      if (this.userRoom.get(p.id) === room.code) {
        this.userRoom.delete(p.id);
      }
    }
    this.db.updateRoomStatus(room.code, 'closed', now);
    this.#emit(room, 'room_closed', { reason });
    return room;
  }

  leaveRoom(codeRaw, userId, { now = Date.now() } = {}) {
    const room = this.getRoom(codeRaw);
    if (!room) return null;
    const idx = room.players.findIndex((p) => p.id === userId);
    if (idx === -1) return room;

    const wasHost = room.hostUserId === userId;

    if (room.status === 'active' || room.status === 'countdown') {
      // During live match, mark disconnected; if player explicitly leaves, handle safely.
      room.players[idx].connected = false;
      room.players[idx].disconnectedAt = now;
      this.db.setRoomPlayerConnected(room.code, userId, false, now);
      if (this.userRoom.get(userId) === room.code) {
        this.userRoom.delete(userId);
      }
      // If active match drops below minimum connected players, cancel gracefully.
      const connectedPlayers = room.players.filter((p) => p.connected);
      if (connectedPlayers.length < minimumPlayersForMode(room.setup.mode)) {
        this.#persistCancelledMatch(room, now);
        room.status = 'lobby';
        room.match = null;
        room.challenge = null;
        room.startsAt = null;
        room.players = room.players.filter((p) => p.id !== userId);
        if (wasHost && room.players.length > 0) {
          room.hostUserId = room.players[0].id;
        } else if (room.players.length === 0) {
          room.status = 'closed';
        }
        this.db.updateRoomStatus(room.code, room.status, now);
        this.#emit(room, 'match_cancelled', {
          reason: wasHost ? 'host' : 'player',
        });
        this.#emit(room, 'room_updated');
        return room;
      }
      if (wasHost) {
        const nextHost = connectedPlayers[0];
        room.hostUserId = nextHost.id;
        this.db.saveRoom(room, now);
      }
      this.#emit(room, 'room_updated');
      return room;
    }

    room.players.splice(idx, 1);
    if (this.userRoom.get(userId) === room.code) {
      this.userRoom.delete(userId);
    }
    this.db.removeRoomPlayer(room.code, userId);

    if (room.players.length === 0) {
      room.status = 'closed';
      this.db.updateRoomStatus(room.code, 'closed', now);
      this.#emit(room, 'room_closed', { reason: wasHost ? 'host' : 'closed' });
      return room;
    }

    if (wasHost) {
      room.hostUserId = room.players[0].id;
      this.db.saveRoom(room, now);
    }
    this.#emit(room, 'room_updated');
    return room;
  }

  returnToLobby(codeRaw, userId, now = Date.now()) {
    const room = this.#requireRoom(codeRaw);
    if (!room.players.some((p) => p.id === userId)) {
      throw new AppError(403, 'NOT_IN_ROOM', 'Join the room first.');
    }
    if (room.status === 'finished') {
      room.status = 'lobby';
      room.match = null;
      room.voting = null;
      room.challenge = null;
      room.startsAt = null;
      room.processedActions.clear();
      this.db.updateRoomStatus(room.code, 'lobby', now);
      this.#emit(room, 'room_updated');
    }
    return room;
  }

  startMatch(codeRaw, hostId, now = Date.now()) {
    const room = this.#requireRoom(codeRaw);
    this.#requireHost(room, hostId);
    if (room.status !== 'lobby' && room.status !== 'finished') {
      throw new AppError(409, 'ALREADY_STARTED', 'A match is already underway.');
    }
    const min = minimumPlayersForMode(room.setup.mode);
    const connected = room.players.filter((p) => p.connected);
    if (connected.length < min) {
      throw new AppError(409, 'NOT_ENOUGH_PLAYERS', `At least ${min} connected players are needed for this mode.`);
    }

    room.status = 'countdown';
    room.match = null;
    room.voting = null;
    room.challenge = null;
    room.lastResult = null;
    room.processedActions.clear();
    room.startsAt = now + this.cfg.countdownMs;
    room.expiresAt = now + this.cfg.roomTtlMs;
    this.db.updateRoomStatus(room.code, 'countdown', now);
    this.#emit(room, 'countdown_started');
    return room;
  }

  transferBomb() {
    throw new AppError(
      403,
      'PROXIMITY_ONLY',
      'Bombs transfer automatically via Bluetooth proximity when phones get close.',
    );
  }

  /**
   * Accepts a BLE proximity scan or NFC tap report from a connected player in an active match.
   *
   * Security & Anti-Leak invariants:
   * - Client never chooses a transfer target or learns other players' tag mappings.
   * - Only raw opaque { tag, rssi, source } readings are accepted.
   * - NFC taps (`source: 'nfc'`) trigger an instant 1-hit transfer (still enforcing
   *   3-second pass-back cooldown and Double Bomb uniqueness).
   * - BLE readings (`source: 'ble'`) enforce ultra-tight -45 dBm near-touch threshold
   *   and consecutive hit filtering so merely standing nearby does NOT transfer.
   * - In Invisible Bomb mode, transfers happen silently with zero public leak.
   */
  #buildInvite(room, now = Date.now()) {
    if (!room || !room.inviteNonce) return null;
    if (room.status !== 'lobby' && room.status !== 'finished') return null;
    if (room.expiresAt <= now) return null;
    const sig = signRoomInvite(room.code, room.inviteNonce, this.inviteSecret);
    const params = new URLSearchParams({
      code: room.code,
      v: '1',
      n: room.inviteNonce,
      s: sig,
    });
    return {
      code: room.code,
      nonce: room.inviteNonce,
      sig,
      url: `hotpotato://join?${params.toString()}`,
    };
  }

  /**
   * Validates a signed QR room invitation (URI or structured fields) and joins
   * using the exact same authoritative `joinRoom` flow.
   */
  validateAndJoinByInvite(input = {}, user, { appVersion = this.cfg.appVersion, now = Date.now() } = {}) {
    let code = input.code ?? '';
    let nonce = input.nonce ?? '';
    let sig = input.sig ?? '';
    let inviteVersion = input.v ?? input.inviteVersion ?? '1';

    if (typeof input.invite === 'string' && input.invite.trim()) {
      const raw = input.invite.trim();
      try {
        const parsed = new URL(raw);
        if (parsed.protocol !== 'hotpotato:' || parsed.hostname !== 'join') {
          throw new AppError(400, 'INVALID_INVITE', 'This QR code is not a valid HOT POTATO room invite.');
        }
        code = parsed.searchParams.get('code') ?? '';
        inviteVersion = parsed.searchParams.get('v') ?? '1';
        nonce = parsed.searchParams.get('n') ?? '';
        sig = parsed.searchParams.get('s') ?? '';
      } catch (err) {
        if (err instanceof AppError) throw err;
        throw new AppError(400, 'INVALID_INVITE', 'Could not read this QR room invitation.');
      }
    }

    if (String(inviteVersion) !== '1') {
      throw new AppError(400, 'INVALID_INVITE', 'Unsupported room QR invitation version.');
    }
    const cleanCode = normalizeRoomCode(code);
    if (cleanCode.length !== 6 || !nonce || !sig) {
      throw new AppError(400, 'INVALID_INVITE', 'This QR code is incomplete or invalid.');
    }

    const room = this.rooms.get(cleanCode);
    if (!room) {
      const archived = this.db.getRoomRecord(cleanCode);
      if (archived) {
        if (archived.status === 'closed') {
          throw new AppError(410, 'ROOM_CLOSED', 'This room is no longer accepting players. Ask for a new QR code.');
        }
        if (archived.expires_at <= now) {
          throw new AppError(410, 'ROOM_EXPIRED', 'This QR invitation has expired. Ask the host for a fresh code.');
        }
      }
      throw new AppError(404, 'ROOM_NOT_FOUND', 'Room not found. The QR code may be outdated.');
    }
    if (room.status === 'closed') {
      throw new AppError(410, 'ROOM_CLOSED', 'This room is closed and no longer accepting players.');
    }
    if (room.expiresAt <= now) {
      room.status = 'closed';
      this.db.updateRoomStatus(room.code, 'closed', now);
      throw new AppError(410, 'ROOM_EXPIRED', 'This QR invitation has expired. Ask the host for a fresh code.');
    }
    if (room.inviteNonce !== String(nonce) || !verifyRoomInvite(cleanCode, String(nonce), String(sig), this.inviteSecret)) {
      throw new AppError(403, 'INVALID_INVITE_SIGNATURE', 'Invalid or tampered room QR invitation.');
    }

    return this.joinRoom(cleanCode, user, { appVersion, now });
  }

  reportProximity(codeRaw, reporterUserId, readings = [], now = Date.now()) {
    const room = this.#requireRoom(codeRaw);
    if (room.status !== 'active' || !room.match) {
      return { transferred: false, battleTriggered: false, room };
    }
    const match = room.match;
    if (now >= match.deadline) {
      return { transferred: false, battleTriggered: false, room };
    }
    const reporter = room.players.find((p) => p.id === reporterUserId);
    if (!reporter || !reporter.connected) {
      return { transferred: false, battleTriggered: false, room };
    }

    const safeReadings = Array.isArray(readings) ? readings.slice(0, 64) : [];

    for (const item of safeReadings) {
      const tag = typeof item?.tag === 'string' ? item.tag.toLowerCase() : '';
      const source = typeof item?.source === 'string' ? item.source.toLowerCase() : 'ble';
      // Supported radios: BLE, Wi-Fi Aware (NAN ranging), and Wi-Fi Direct (DNS-SD).
      // Manual transfer and NFC remain disabled.
      if (!tag) continue;
      if (source !== 'ble' && source !== 'wifi_aware' && source !== 'wifi_direct') continue;
      const targetUserId = match.userByBleTag.get(tag);
      if (!targetUserId || targetUserId === reporterUserId) continue;

      const key = `${reporterUserId}->${targetUserId}`;
      if (source === 'wifi_aware') {
        const distanceMm = Number(item?.distanceMm);
        const rssi = item?.rssi !== undefined ? Number(item.rssi) : null;
        if (Number.isFinite(distanceMm) && distanceMm >= 0 && distanceMm <= 50_000) {
          match.wifiAwareSightings.set(key, {
            distanceMm,
            rssi: Number.isFinite(rssi) && rssi >= -127 && rssi <= 20 ? rssi : null,
            at: now,
          });
        }
        if (Number.isFinite(rssi) && rssi >= -127 && rssi <= 20) {
          match.sightings.set(key, { rssi, at: now });
        }
        continue;
      }

      if (source === 'wifi_direct') {
        match.wifiDirectSightings.set(key, { at: now });
        continue;
      }

      const rssi = Number(item?.rssi);
      if (!Number.isFinite(rssi) || rssi < -127 || rssi > 20) continue;
      match.sightings.set(key, { rssi, at: now });
    }

    // Prune stale sightings across all radios to prevent ghost transfers.
    for (const [k, s] of match.sightings.entries()) {
      if (now - s.at > this.cfg.proximityReportMaxAgeMs) {
        match.sightings.delete(k);
      }
    }
    for (const [k, s] of match.wifiAwareSightings.entries()) {
      if (now - s.at > this.cfg.proximityReportMaxAgeMs) {
        match.wifiAwareSightings.delete(k);
      }
    }
    for (const [k, s] of match.wifiDirectSightings.entries()) {
      if (now - s.at > this.cfg.wifiHybridConfirmMs) {
        match.wifiDirectSightings.delete(k);
      }
    }

    const { transferred, battleTriggered } = this.#evaluateProximityTransfers(room, now);
    if (transferred) {
      this.#emit(room, 'match_updated');
    }
    return { transferred, battleTriggered, room };
  }

  #pairKey(userA, userB) {
    return userA < userB ? `${userA}|${userB}` : `${userB}|${userA}`;
  }

  #isBombOnCooldown(match, slotIdx, now) {
    const cooldown = match.cooldowns[slotIdx];
    return Boolean(cooldown && now < cooldown.until);
  }

  #isPairLocked(match, userA, userB, now) {
    const until = match.pairCooldowns.get(this.#pairKey(userA, userB));
    return Boolean(until && now < until);
  }

  #clearStreaksForTransfer(match, slotIdx, userA, userB) {
    const pairAB = `${userA}:${userB}`;
    const pairBA = `${userB}:${userA}`;
    for (const k of [...match.streaks.keys()]) {
      if (k.startsWith(`${slotIdx}:`) || k.endsWith(`:${pairAB}`) || k.endsWith(`:${pairBA}`)) {
        match.streaks.delete(k);
      }
    }
  }

  #applyTransfer(room, match, slotIdx, fromId, toId, now, via = 'ble') {
    match.holders[slotIdx] = toId;
    this.#recordBombReceipt(match, slotIdx, toId, fromId);

    const cooldownUntil = now + this.cfg.proximityCooldownMs;
    // Independent per-bomb cooldown: this bomb cannot transfer again to ANY player until cooldown expires.
    match.cooldowns[slotIdx] = {
      blockedUserId: fromId,
      until: cooldownUntil,
    };
    // First-tap anti-swap lock: conflicting reverse/simultaneous requests between this exact pair
    // cannot bounce another bomb back during this transfer's cooldown window.
    match.pairCooldowns.set(this.#pairKey(fromId, toId), cooldownUntil);

    // Mark encounter active so staying close does NOT trigger repeated transfers
    // until both phones physically separate below threshold - hysteresisDb.
    match.activeEncounters.add(this.#pairKey(fromId, toId));

    match.sightings.delete(`${fromId}->${toId}`);
    match.sightings.delete(`${toId}->${fromId}`);
    match.wifiAwareSightings.delete(`${fromId}->${toId}`);
    match.wifiAwareSightings.delete(`${toId}->${fromId}`);
    match.wifiDirectSightings.delete(`${fromId}->${toId}`);
    match.wifiDirectSightings.delete(`${toId}->${fromId}`);
    this.#clearStreaksForTransfer(match, slotIdx, fromId, toId);

    if (room.setup.mode === 'invisible') {
      // NEVER record public pass history OR emit transfer confirmation sound in Invisible Bomb mode.
      match.secretReceivedAt = now;
      return;
    }

    match.passed = via === 'ble'
      ? { index: slotIdx, from: fromId, to: toId, at: now }
      : { index: slotIdx, from: fromId, to: toId, at: now, via };

    // Transfer confirmation sound in Classic & Double Bomb modes
    // (delivered exclusively to sender + receiver sockets — zero third-party leak).
    const transferId = createId('txf');
    this.#emit(room, 'BOMB_TRANSFER_SUCCESS', {
      transferId,
      fromId,
      toId,
      slotIdx,
    });
  }

  #tryInstantNfcTransfer(room, userA, userB, now) {
    const match = room.match;
    const pA = room.players.find((p) => p.id === userA);
    const pB = room.players.find((p) => p.id === userB);
    if (!pA?.connected || !pB?.connected) return false;

    // First-tap priority: reject conflicting/simultaneous taps between a pair still in cooldown.
    if (this.#isPairLocked(match, userA, userB, now)) return false;

    const isDouble = room.setup.mode === 'double';
    const slotsA = [];
    const slotsB = [];
    for (let i = 0; i < match.holders.length; i += 1) {
      if (match.holders[i] === userA) slotsA.push(i);
      if (match.holders[i] === userB) slotsB.push(i);
    }
    // Neither has a bomb.
    if (slotsA.length === 0 && slotsB.length === 0) return false;
    // Outside Double Bomb mode, do not transfer when both players hold a bomb.
    if (!isDouble && slotsA.length > 0 && slotsB.length > 0) return false;

    let index = -1;
    let fromId = null;
    let toId = null;

    // One-way transfer: initiator's eligible bomb transfers first (never swapped!).
    if (slotsA.length > 0 && (slotsB.length === 0 || isDouble)) {
      const ready = slotsA.find((s) => !this.#isBombOnCooldown(match, s, now));
      if (ready !== undefined) {
        index = ready;
        fromId = userA;
        toId = userB;
      }
    } else if (slotsB.length > 0 && slotsA.length === 0) {
      const ready = slotsB.find((s) => !this.#isBombOnCooldown(match, s, now));
      if (ready !== undefined) {
        index = ready;
        fromId = userB;
        toId = userA;
      }
    }
    if (index === -1) return false;

    this.#applyTransfer(room, match, index, fromId, toId, now, 'nfc');
    return true;
  }

  #effectiveRssiDetails(match, userA, userB, now) {
    const maxAge = this.cfg.proximityReportMaxAgeMs;
    const ab = match.sightings.get(`${userA}->${userB}`);
    const ba = match.sightings.get(`${userB}->${userA}`);
    const freshAb = ab && now - ab.at <= maxAge ? ab.rssi : null;
    const freshBa = ba && now - ba.at <= maxAge ? ba.rssi : null;
    if (freshAb === null && freshBa === null) {
      return { value: null, bilateral: false, ab: null, ba: null };
    }
    if (freshAb !== null && freshBa !== null) {
      // Conservative consensus: average of both directions so a single noisy
      // multipath spike on one phone cannot cause a random cross-room transfer.
      return {
        value: Math.round((freshAb + freshBa) / 2),
        bilateral: true,
        ab: freshAb,
        ba: freshBa,
      };
    }
    return {
      value: freshAb ?? freshBa,
      bilateral: false,
      ab: freshAb,
      ba: freshBa,
    };
  }

  #effectiveRssi(match, userA, userB, now) {
    return this.#effectiveRssiDetails(match, userA, userB, now).value;
  }

  #effectiveWifiAwareDistanceMm(match, userA, userB, now) {
    const maxAge = this.cfg.proximityReportMaxAgeMs;
    const ab = match.wifiAwareSightings.get(`${userA}->${userB}`);
    const ba = match.wifiAwareSightings.get(`${userB}->${userA}`);
    const freshAb = ab && now - ab.at <= maxAge ? ab.distanceMm : null;
    const freshBa = ba && now - ba.at <= maxAge ? ba.distanceMm : null;
    if (freshAb === null && freshBa === null) return null;
    if (freshAb === null) return freshBa;
    if (freshBa === null) return freshAb;
    return Math.round((freshAb + freshBa) / 2);
  }

  #hasWifiDirectConfirm(match, userA, userB, now) {
    const maxAge = this.cfg.wifiHybridConfirmMs ?? 2500;
    const ab = match.wifiDirectSightings.get(`${userA}->${userB}`);
    const ba = match.wifiDirectSightings.get(`${userB}->${userA}`);
    return Boolean((ab && now - ab.at <= maxAge) || (ba && now - ba.at <= maxAge));
  }

  /**
   * Accurate ~15 cm proximity fusion:
   * 1. Wi-Fi Aware (`distanceMm <= wifiAwareMaxDistanceMm`) — blocked if BLE clearly shows
   *    the peer is far away (`rssi < wifiAwareBleGuardRssi`), preventing indoor RTT multipath glitches.
   * 2. BLE RSSI calibrated for ADVERTISE_TX_POWER_ULTRA_LOW:
   *    - Requires bilateral agreement (`A->B` AND `B->A` both >= threshold) when enabled,
   *      eliminating one-way multipath random transfers.
   *    - Requires `proximityConsecutiveHits` consecutive readings (never a single spike).
   *    - Wi-Fi Direct DNS-SD is a 20–50 m radio so it never loosens the RSSI threshold.
   */
  #evaluatePairProximity(match, userA, userB, now) {
    const rssiInfo = this.#effectiveRssiDetails(match, userA, userB, now);
    const rssi = rssiInfo.value;
    const threshold = this.cfg.proximityRssiThreshold;
    const maxDistMm = this.cfg.wifiAwareMaxDistanceMm ?? 250;
    const bleGuard = this.cfg.wifiAwareBleGuardRssi ?? -68;
    const distMm = this.#effectiveWifiAwareDistanceMm(match, userA, userB, now);

    // Wi-Fi Aware ranging is accepted ONLY if BLE does not contradict close proximity.
    if (distMm !== null && distMm <= maxDistMm && (rssi === null || rssi >= bleGuard)) {
      return { inRange: true, instant: true, score: 10000 - distMm, via: 'wifi_aware', rssi };
    }

    const requireBilateral = this.cfg.proximityRequireBilateral === true;
    const inBleRange =
      rssi !== null &&
      rssi >= threshold &&
      (!requireBilateral || (rssiInfo.bilateral && rssiInfo.ab >= threshold && rssiInfo.ba >= threshold));

    if (inBleRange) {
      const hasWifiDirect = this.#hasWifiDirectConfirm(match, userA, userB, now);
      return {
        inRange: true,
        instant: false,
        score: rssi,
        via: hasWifiDirect ? 'wifi_hybrid' : 'ble',
        rssi,
      };
    }

    return { inRange: false, instant: false, score: -Infinity, via: null, rssi };
  }

  #pruneSeparatedEncounters(match, now) {
    const exitThreshold = this.cfg.proximityRssiThreshold - (this.cfg.proximityHysteresisDb ?? 8);
    const exitDistMm = (this.cfg.wifiAwareMaxDistanceMm ?? 600) + (this.cfg.wifiAwareHysteresisMm ?? 350);
    const isSeparated = (pairKey) => {
      const [uA, uB] = pairKey.split('|');
      const distMm = this.#effectiveWifiAwareDistanceMm(match, uA, uB, now);
      if (distMm !== null && distMm <= exitDistMm) return false;
      const rssi = this.#effectiveRssi(match, uA, uB, now);
      return rssi === null || rssi < exitThreshold;
    };
    for (const pairKey of [...match.activeEncounters]) {
      if (isSeparated(pairKey)) {
        match.activeEncounters.delete(pairKey);
      }
    }
    for (const pairKey of [...match.battleEncounters]) {
      if (isSeparated(pairKey)) {
        match.battleEncounters.delete(pairKey);
      }
    }
    for (const pairKey of [...match.battleStreaks.keys()]) {
      if (isSeparated(pairKey)) {
        match.battleStreaks.delete(pairKey);
      }
    }
  }

  #evaluateProximityTransfers(room, now) {
    const match = room.match;
    if (!match || now >= match.deadline) {
      return { transferred: false, battleTriggered: false };
    }

    const requiredHits = this.cfg.proximityConsecutiveHits;
    const activeBattlePlayers =
      room.challenge && room.challenge.status === 'active'
        ? new Set(room.challenge.playerIds)
        : new Set();

    // Release encounters once devices physically separate so re-approaching works cleanly.
    this.#pruneSeparatedEncounters(match, now);

    let anyTransfer = false;
    let battleTriggered = false;

    const isDouble = room.setup.mode === 'double';
    const hasTwoDistinctHolders =
      isDouble &&
      match.holders.length === 2 &&
      match.holders[0] !== match.holders[1];

    // Change 2 (Situation B): Two different bomb holders approaching in Double Bomb mode
    // MUST trigger a synchronized Double Bomb Battle instead of a normal bomb transfer.
    if (hasTwoDistinctHolders) {
      const [holderA, holderB] = match.holders;
      const pA = room.players.find((p) => p.id === holderA);
      const pB = room.players.find((p) => p.id === holderB);
      const pairKey = this.#pairKey(holderA, holderB);
      const lockedInBattle = activeBattlePlayers.has(holderA) || activeBattlePlayers.has(holderB);
      const battleBlocked =
        lockedInBattle ||
        activeBattlePlayers.size > 0 ||
        match.battleEncounters.has(pairKey) ||
        match.activeEncounters.has(pairKey) ||
        this.#isPairLocked(match, holderA, holderB, now);

      if (pA?.connected && pB?.connected && !battleBlocked) {
        const prox = this.#evaluatePairProximity(match, holderA, holderB, now);
        if (prox.inRange) {
          const nextCount = (match.battleStreaks.get(pairKey) ?? 0) + 1;
          match.battleStreaks.set(pairKey, nextCount);
          if (prox.instant || nextCount >= requiredHits) {
            const challenge = createChallenge({
              playerIds: [holderA, holderB],
              previousType: room.lastChallengeType,
              now,
            });
            room.challenge = challenge;
            room.lastChallengeType = challenge.type;
            activeBattlePlayers.add(holderA);
            activeBattlePlayers.add(holderB);
            match.battleEncounters.add(pairKey);
            match.activeEncounters.add(pairKey);
            match.battleStreaks.delete(pairKey);
            match.sightings.delete(`${holderA}->${holderB}`);
            match.sightings.delete(`${holderB}->${holderA}`);
            match.wifiAwareSightings.delete(`${holderA}->${holderB}`);
            match.wifiAwareSightings.delete(`${holderB}->${holderA}`);
            match.wifiDirectSightings.delete(`${holderA}->${holderB}`);
            match.wifiDirectSightings.delete(`${holderB}->${holderA}`);
            this.#clearStreaksForTransfer(match, 0, holderA, holderB);
            this.#clearStreaksForTransfer(match, 1, holderA, holderB);
            this.#emit(room, 'challenge_state');
            battleTriggered = true;
          }
        } else {
          match.battleStreaks.delete(pairKey);
        }
      }
    }

    for (let index = 0; index < match.holders.length; index += 1) {
      const holderId = match.holders[index];
      const holder = room.players.find((p) => p.id === holderId);
      if (!holder || !holder.connected) continue;

      // Lock bomb ownership while this holder is competing in an active Double Bomb Battle.
      if (activeBattlePlayers.has(holderId)) {
        for (const k of [...match.streaks.keys()]) {
          if (k.startsWith(`${index}:`)) match.streaks.delete(k);
        }
        continue;
      }

      // Independent per-bomb cooldown: skip this bomb while its cooldown is active.
      // Other bombs continue evaluating independently.
      if (this.#isBombOnCooldown(match, index, now)) {
        for (const k of [...match.streaks.keys()]) {
          if (k.startsWith(`${index}:`)) match.streaks.delete(k);
        }
        continue;
      }

      let bestTargetId = null;
      let bestScore = -Infinity;
      let secondBestScore = -Infinity;
      let bestInstant = false;
      let bestVia = 'ble';

      for (const cand of room.players) {
        if (!cand.connected) continue;
        if (cand.id === holderId) continue;
        // Lock players currently competing in an active Double Bomb Battle.
        if (activeBattlePlayers.has(cand.id)) continue;
        // Never fall through to a normal bomb transfer between two bomb holders.
        if (match.holders.includes(cand.id)) continue;
        // Prevent conflicting reverse/swap transfer or repeated trigger in same encounter.
        const pKey = this.#pairKey(holderId, cand.id);
        if (this.#isPairLocked(match, holderId, cand.id, now)) continue;
        if (match.activeEncounters.has(pKey)) continue;

        const prox = this.#evaluatePairProximity(match, holderId, cand.id, now);
        if (prox.inRange) {
          if (prox.score > bestScore) {
            secondBestScore = bestScore;
            bestScore = prox.score;
            bestTargetId = cand.id;
            bestInstant = prox.instant;
            bestVia = prox.via ?? 'ble';
          } else if (prox.score > secondBestScore) {
            secondBestScore = prox.score;
          }
        }
      }

      // Ambiguity guard: in a crowded group, if two BLE candidates are nearly tied
      // (within proximityPeerMarginDb), wait instead of picking a random player!
      const marginDb = this.cfg.proximityPeerMarginDb ?? 4;
      const isAmbiguous =
        !bestInstant &&
        bestTargetId !== null &&
        Number.isFinite(secondBestScore) &&
        bestScore - secondBestScore < marginDb;

      if (!bestTargetId || isAmbiguous) {
        // Nobody clearly closest within ~15 cm; reset streak for this bomb.
        for (const k of [...match.streaks.keys()]) {
          if (k.startsWith(`${index}:`)) match.streaks.delete(k);
        }
        continue;
      }

      const streakKey = `${index}:${holderId}:${bestTargetId}`;
      const nextCount = (match.streaks.get(streakKey) ?? 0) + 1;
      for (const k of [...match.streaks.keys()]) {
        if (k.startsWith(`${index}:`) && k !== streakKey) match.streaks.delete(k);
      }
      match.streaks.set(streakKey, nextCount);

      if (bestInstant || nextCount >= requiredHits) {
        // Execute authoritative one-way automatic transfer via winning radio.
        this.#applyTransfer(room, match, index, holderId, bestTargetId, now, bestVia);
        anyTransfer = true;
      }
    }

    return { transferred: anyTransfer, battleTriggered };
  }

  markConnected(userId, connected, now = Date.now()) {
    const code = this.userRoom.get(userId);
    if (!code) return null;
    const room = this.rooms.get(code);
    if (!room || room.status === 'closed') return null;
    const player = room.players.find((p) => p.id === userId);
    if (!player) return null;
    if (player.connected === connected) return room;

    player.connected = connected;
    player.disconnectedAt = connected ? null : now;
    this.db.setRoomPlayerConnected(room.code, userId, connected, now);
    this.#emit(room, 'room_updated');
    return room;
  }

  tick(now = Date.now()) {
    for (const room of this.rooms.values()) {
      if (room.status === 'closed') continue;

      if (room.expiresAt <= now && room.status === 'lobby') {
        room.status = 'closed';
        for (const p of room.players) {
          if (this.userRoom.get(p.id) === room.code) this.userRoom.delete(p.id);
        }
        this.db.updateRoomStatus(room.code, 'closed', now);
        this.#emit(room, 'room_closed', { reason: 'expired' });
        continue;
      }

      // Handle prolonged player / host disconnection during lobby.
      for (const p of [...room.players]) {
        if (!p.connected && p.disconnectedAt !== null && now - p.disconnectedAt >= this.cfg.reconnectGraceMs) {
          if (room.status === 'lobby' || room.status === 'finished') {
            this.leaveRoom(room.code, p.id, { now });
          } else if (room.status === 'active' && room.hostUserId === p.id) {
            const nextConnected = room.players.find((cand) => cand.connected && cand.id !== p.id);
            if (nextConnected) {
              room.hostUserId = nextConnected.id;
              this.db.saveRoom(room, now);
              this.#emit(room, 'room_updated');
            }
          }
        }
      }

      if (room.status === 'countdown' && room.startsAt !== null) {
        const launchAt = room.startsAt + this.cfg.countdownGoDelayMs;
        if (now >= launchAt) {
          this.#launchActiveMatch(room, launchAt);
        }
        continue;
      }

      if (room.status === 'active' && room.match) {
        const match = room.match;

        // Auto-clear finished Double Bomb Battle results so stale win pop-ups never linger
        // or get re-broadcast on subsequent room_state updates.
        if (
          room.challenge &&
          room.challenge.status === 'finished' &&
          room.challenge.endedAt !== null &&
          now - room.challenge.endedAt >= (this.cfg.challengeResultTtlMs ?? 8000)
        ) {
          room.challenge = null;
        }

        // Check match explosion deadline.
        if (now >= match.deadline) {
          this.#finishMatch(room, now);
          continue;
        }
      }

      if (room.status === 'voting' && room.voting && now >= room.voting.deadline) {
        this.#completeVoting(room, now);
      }
    }
  }

  #launchActiveMatch(room, at) {
    const connected = room.players.filter((p) => p.connected);
    const min = minimumPlayersForMode(room.setup.mode);
    if (connected.length < min) {
      room.status = 'lobby';
      room.startsAt = null;
      this.db.updateRoomStatus(room.code, 'lobby', at);
      this.#emit(room, 'match_cancelled', { reason: 'player' });
      this.#emit(room, 'room_updated');
      return;
    }

    const holderCount = room.setup.mode === 'double' ? 2 : 1;
    const picked = pickDistinctRandom(connected, holderCount).map((p) => p.id);

    // Assign opaque ephemeral BLE beacon tags for EVERY player in the room.
    // Identical format regardless of bomb ownership — zero RF side-channel leaks!
    const roomTag = generateHexTag(4);
    const bleTagByUser = new Map();
    const userByBleTag = new Map();
    for (const p of room.players) {
      let tag = generateHexTag(4);
      while (userByBleTag.has(tag)) {
        tag = generateHexTag(4);
      }
      bleTagByUser.set(p.id, tag);
      userByBleTag.set(tag, p.id);
    }

    const bombHoldingSessions = Array.from({ length: holderCount }, () => new Map());
    const holdingSessions = new Map();
    for (const p of room.players) {
      holdingSessions.set(p.id, 0);
      for (const slotMap of bombHoldingSessions) {
        slotMap.set(p.id, 0);
      }
    }

    room.status = 'active';
    room.voting = null;
    room.challenge = null;
    room.match = {
      id: createId('mch'),
      startedAt: at,
      deadline: at + room.setup.duration * 1000,
      holders: picked,
      previousHolders: new Array(holderCount).fill(null),
      lastReceivedFrom: new Map(),
      holdingSessions,
      bombHoldingSessions,
      holdUntil: null,
      secretReceivedAt: at,
      retry: false,
      pending: null,
      passed: null,
      roomTag,
      bleTagByUser,
      userByBleTag,
      sightings: new Map(),
      wifiAwareSightings: new Map(),
      wifiDirectSightings: new Map(),
      streaks: new Map(),
      battleStreaks: new Map(),
      activeEncounters: new Set(),
      battleEncounters: new Set(),
      cooldowns: new Array(holderCount).fill(null),
      pairCooldowns: new Map(),
    };
    for (let i = 0; i < picked.length; i += 1) {
      this.#recordBombReceipt(room.match, i, picked[i], null);
    }
    this.db.updateRoomStatus(room.code, 'active', at);
    this.#emit(room, 'match_started');
  }

  #recordBombReceipt(match, index, toId, fromId = null) {
    if (fromId !== null) {
      match.previousHolders[index] = fromId;
      match.lastReceivedFrom.set(toId, fromId);
    }
    match.holdingSessions.set(toId, (match.holdingSessions.get(toId) ?? 0) + 1);
    const slotMap = match.bombHoldingSessions[index];
    slotMap.set(toId, (slotMap.get(toId) ?? 0) + 1);
  }

  /**
   * Classic / Invisible / Double-Bomb Scenario B Dare Giver selection algorithm.
   *
   * Priority 1: Eligible player (connected, excluding blasted player) with the
   *             uniquely highest number of bomb-holding sessions.
   * Priority 2: On tie, select Previous Bomb Holder (if eligible).
   * Fallback:   Randomly select an eligible player.
   */
  #selectClassicDareGiver(room, match, blastedUserId, preferredPrevHolders = []) {
    const eligible = room.players.filter((p) => p.id !== blastedUserId && p.connected);
    if (eligible.length === 0) {
      return { id: null, reason: 'none' };
    }

    let maxSessions = -1;
    let topPlayers = [];
    for (const p of eligible) {
      const count = match.holdingSessions.get(p.id) ?? 0;
      if (count > maxSessions) {
        maxSessions = count;
        topPlayers = [p];
      } else if (count === maxSessions) {
        topPlayers.push(p);
      }
    }

    if (topPlayers.length === 1) {
      return { id: topPlayers[0].id, reason: 'most_sessions' };
    }

    const eligibleIds = new Set(eligible.map((p) => p.id));
    for (const prevId of preferredPrevHolders) {
      if (prevId && prevId !== blastedUserId && eligibleIds.has(prevId)) {
        return { id: prevId, reason: 'previous_holder' };
      }
    }

    const fallback = pickRandom(eligible);
    return { id: fallback.id, reason: 'random_fallback' };
  }

  #finishMatch(room, now) {
    const match = room.match;
    const finalHolders = [...match.holders];
    const isDoubleDifferent =
      room.setup.mode === 'double' &&
      finalHolders.length === 2 &&
      finalHolders[0] !== finalHolders[1];

    if (isDoubleDifferent) {
      // Scenario A: Two different players hold the two bombs -> hidden anonymous voting (X vs Y).
      const ordered = pickDistinctRandom(finalHolders, 2);
      const eligibleVoters = room.players.filter((p) => !finalHolders.includes(p.id));
      room.voting = {
        matchId: match.id,
        startedAt: match.startedAt,
        endedAt: now,
        duration: room.setup.duration,
        candidateIds: { X: ordered[0], Y: ordered[1] },
        eligibleVoterIds: new Set(eligibleVoters.map((p) => p.id)),
        votes: new Map(),
        counts: { X: 0, Y: 0 },
        deadline: now + (this.cfg.votingDurationMs ?? 30_000),
        holdingSessions: Object.fromEntries(match.holdingSessions),
        bombHoldingSessions: match.bombHoldingSessions.map((m) => Object.fromEntries(m)),
      };
      room.status = 'voting';
      room.match = null;
      room.challenge = null;
      room.startsAt = null;

      if (eligibleVoters.length === 0) {
        this.#completeVoting(room, now);
        return;
      }
      this.#emit(room, 'voting_started');
      return;
    }

    // Classic, Invisible, or Double Bomb Scenario B (same player holds both bombs).
    const blastedUserId = finalHolders[0];
    const preferredPrev = [
      match.lastReceivedFrom.get(blastedUserId) ?? null,
      ...match.previousHolders,
    ];
    const dareGiver = this.#selectClassicDareGiver(room, match, blastedUserId, preferredPrev);

    const uniqueLosers = [...new Set(finalHolders)];
    const result = {
      matchId: match.id,
      roomCode: room.code,
      mode: room.setup.mode,
      duration: room.setup.duration,
      playerCount: room.players.length,
      startedAt: match.startedAt,
      endedAt: now,
      finalHolderIds: uniqueLosers,
      safeHolderId: null,
      dare: {
        giverId: dareGiver.id,
        receiverId: blastedUserId,
        reason: dareGiver.reason,
        holdingSessions: Object.fromEntries(match.holdingSessions),
        bombHoldingSessions: match.bombHoldingSessions.map((m) => Object.fromEntries(m)),
        votes: null,
      },
      players: room.players.map((p) => ({
        id: p.id,
        name: p.name,
        color: p.color,
        outcome: uniqueLosers.includes(p.id) ? 'lost' : 'won',
      })),
    };

    this.db.recordMatch({
      id: match.id,
      roomCode: room.code,
      hostUserId: room.hostUserId,
      mode: room.setup.mode,
      durationSec: room.setup.duration,
      status: 'finished',
      bombHolderIds: uniqueLosers,
      players: room.players,
      startedAt: match.startedAt,
      endedAt: now,
    });

    room.status = 'finished';
    room.lastResult = result;
    room.match = null;
    room.voting = null;
    room.challenge = null;
    room.startsAt = null;
    this.db.updateRoomStatus(room.code, 'finished', now);
    this.#emit(room, 'match_result');
  }

  castVote(codeRaw, voterUserId, choice, now = Date.now()) {
    const room = this.#requireRoom(codeRaw);
    if (room.status !== 'voting' || !room.voting) {
      throw new AppError(409, 'NOT_VOTING', 'Hidden voting is not active right now.');
    }
    const voting = room.voting;
    if (choice !== 'X' && choice !== 'Y') {
      throw new AppError(400, 'INVALID_VOTE', 'Vote for Candidate X or Candidate Y.');
    }
    if (!voting.eligibleVoterIds.has(voterUserId)) {
      throw new AppError(403, 'NOT_ELIGIBLE_VOTER', 'Only eligible non-holding players can vote.');
    }
    if (voting.votes.has(voterUserId)) {
      throw new AppError(409, 'ALREADY_VOTED', 'You have already cast your vote.');
    }

    voting.votes.set(voterUserId, choice);
    voting.counts[choice] += 1;

    const connectedEligibleCount = [...voting.eligibleVoterIds].filter((id) =>
      room.players.some((p) => p.id === id && p.connected),
    ).length;

    if (voting.votes.size >= voting.eligibleVoterIds.size ||
        (connectedEligibleCount > 0 && voting.votes.size >= connectedEligibleCount)) {
      this.#completeVoting(room, now);
      return { finalized: true, room };
    }

    this.#emit(room, 'room_updated');
    return { finalized: false, room };
  }

  finalizeVoting(codeRaw, hostId, now = Date.now()) {
    const room = this.#requireRoom(codeRaw);
    this.#requireHost(room, hostId);
    if (room.status !== 'voting' || !room.voting) {
      throw new AppError(409, 'NOT_VOTING', 'Hidden voting is not active right now.');
    }
    this.#completeVoting(room, now);
    return room;
  }

  #completeVoting(room, now = Date.now()) {
    if (room.status !== 'voting' || !room.voting) return;
    const voting = room.voting;
    const { X: idX, Y: idY } = voting.candidateIds;
    const { X: countX, Y: countY } = voting.counts;

    let dareGiverId;
    let dareReceiverId;
    let reason;

    if (countX > countY) {
      dareGiverId = idX;
      dareReceiverId = idY;
      reason = 'voting';
    } else if (countY > countX) {
      dareGiverId = idY;
      dareReceiverId = idX;
      reason = 'voting';
    } else {
      const loserCandidate = pickRandom(['X', 'Y']);
      dareReceiverId = loserCandidate === 'X' ? idX : idY;
      dareGiverId = loserCandidate === 'X' ? idY : idX;
      reason = 'voting_tie';
    }

    const finalHolders = [dareReceiverId];
    const result = {
      matchId: voting.matchId,
      roomCode: room.code,
      mode: room.setup.mode,
      duration: voting.duration,
      playerCount: room.players.length,
      startedAt: voting.startedAt,
      endedAt: voting.endedAt,
      finalHolderIds: finalHolders,
      safeHolderId: dareGiverId,
      dare: {
        giverId: dareGiverId,
        receiverId: dareReceiverId,
        reason,
        holdingSessions: voting.holdingSessions,
        bombHoldingSessions: voting.bombHoldingSessions,
        votes: {
          X: { playerId: idX, count: countX },
          Y: { playerId: idY, count: countY },
        },
      },
      players: room.players.map((p) => ({
        id: p.id,
        name: p.name,
        color: p.color,
        outcome: p.id === dareReceiverId ? 'lost' : 'won',
      })),
    };

    this.db.recordMatch({
      id: voting.matchId,
      roomCode: room.code,
      hostUserId: room.hostUserId,
      mode: room.setup.mode,
      durationSec: voting.duration,
      status: 'finished',
      bombHolderIds: finalHolders,
      players: room.players,
      startedAt: voting.startedAt,
      endedAt: now,
    });

    room.status = 'finished';
    room.lastResult = result;
    room.voting = null;
    room.challenge = null;
    room.match = null;
    room.startsAt = null;
    this.db.updateRoomStatus(room.code, 'finished', now);
    this.#emit(room, 'match_result');
  }

  #persistCancelledMatch(room, now) {
    if (!room.match) return;
    this.db.recordMatch({
      id: room.match.id,
      roomCode: room.code,
      hostUserId: room.hostUserId,
      mode: room.setup.mode,
      durationSec: room.setup.duration,
      status: 'cancelled',
      bombHolderIds: [],
      players: room.players,
      startedAt: room.match.startedAt,
      endedAt: now,
    });
  }

  /**
   * Produces a player-specific view of the room & match.
   * NEVER leaks secret bomb holders in 'invisible' mode!
   */
  serializeForPlayer(room, viewerUserId, now = Date.now()) {
    const isInvisible = room.setup.mode === 'invisible';
    let matchView = null;

    if (room.status === 'active' && room.match) {
      const m = room.match;
      const myBombSlots = [];
      for (let i = 0; i < m.holders.length; i += 1) {
        if (m.holders[i] === viewerUserId) myBombSlots.push(i);
      }
      let activeCooldownUntil = null;
      if (!isInvisible && myBombSlots.length > 0) {
        const allOnCooldown = myBombSlots.every((s) => this.#isBombOnCooldown(m, s, now));
        if (allOnCooldown) {
          activeCooldownUntil = Math.min(...myBombSlots.map((s) => m.cooldowns[s].until));
        }
      }
      const bleConfig = {
        roomTag: m.roomTag,
        myTag: m.bleTagByUser.get(viewerUserId) ?? null,
        rssiThreshold: this.cfg.proximityRssiThreshold,
        wifiAwareMaxDistanceMm: this.cfg.wifiAwareMaxDistanceMm,
        cooldownMs: this.cfg.proximityCooldownMs,
        cooldownUntil: activeCooldownUntil,
      };
      if (isInvisible) {
        const youHoldBomb = m.holders[0] === viewerUserId;
        matchView = {
          id: m.id,
          startedAt: m.startedAt,
          deadline: m.deadline,
          secretMode: true,
          youHoldBomb,
          // Strictly private fields: null for every non-holder (including host!).
          holdUntil: null,
          secretReceivedAt: youHoldBomb ? m.secretReceivedAt : null,
          retry: false,
          holders: null,
          pending: null,
          passed: null,
          ble: bleConfig,
        };
      } else {
        matchView = {
          id: m.id,
          startedAt: m.startedAt,
          deadline: m.deadline,
          secretMode: false,
          youHoldBomb: myBombSlots.length > 0,
          holdUntil: null,
          secretReceivedAt: null,
          retry: false,
          holders: [...m.holders],
          pending: null,
          passed: m.passed ? { ...m.passed } : null,
          ble: bleConfig,
        };
      }
    }

    let votingView = null;
    if (room.status === 'voting' && room.voting) {
      const v = room.voting;
      // STRICT ANONYMITY: NEVER expose candidateIds, names, or holder mapping before voting ends.
      votingView = {
        candidates: ['X', 'Y'],
        deadline: v.deadline,
        totalEligible: v.eligibleVoterIds.size,
        votesCast: v.votes.size,
        hasVoted: v.votes.has(viewerUserId),
        myVote: v.votes.get(viewerUserId) ?? null,
        canVote: v.eligibleVoterIds.has(viewerUserId) && !v.votes.has(viewerUserId),
        isHost: room.hostUserId === viewerUserId,
      };
    }

    return {
      serverTime: now,
      code: room.code,
      hostUserId: room.hostUserId,
      status: room.status,
      maxPlayers: room.maxPlayers,
      setup: { ...room.setup },
      startsAt: room.startsAt,
      invite: this.#buildInvite(room, now),
      players: room.players.map((p) => ({
        id: p.id,
        name: p.name,
        color: p.color,
        connected: p.connected,
        isHost: p.id === room.hostUserId,
      })),
      match: matchView,
      voting: votingView,
      challenge: this.#serializeVisibleChallenge(room, now),
      lastResult: room.status === 'finished' ? room.lastResult : null,
    };
  }

  startDoubleBombChallenge(
    codeRaw,
    requesterId,
    { playerIds = null, forcedType = null, reactionDelayMs = null } = {},
    now = Date.now(),
  ) {
    const room = this.#requireRoom(codeRaw);
    if (room.setup.mode !== 'double') {
      throw new AppError(400, 'NOT_DOUBLE_BOMB_MODE', 'Mini-game challenges are only available in Double Bomb mode.');
    }
    this.#requireHost(room, requesterId);

    const competitors = Array.isArray(playerIds) && playerIds.length === 2
      ? playerIds
      : (room.match && room.match.holders.length === 2 && room.match.holders[0] !== room.match.holders[1]
          ? [...room.match.holders]
          : null);
    if (!competitors || competitors.length !== 2 || competitors[0] === competitors[1]) {
      throw new AppError(400, 'INVALID_CHALLENGE_PLAYERS', 'Select two distinct competing players for the challenge.');
    }
    for (const id of competitors) {
      if (!room.players.some((p) => p.id === id)) {
        throw new AppError(400, 'PLAYER_NOT_IN_ROOM', 'Both competing players must belong to the room.');
      }
    }

    const challenge = createChallenge({
      playerIds: competitors,
      forcedType,
      previousType: room.lastChallengeType,
      now,
      reactionDelayMs,
    });
    room.challenge = challenge;
    room.lastChallengeType = challenge.type;
    this.#emit(room, 'challenge_state');
    return challenge;
  }

  submitChallengeAction(codeRaw, userId, action = {}, now = Date.now()) {
    const room = this.#requireRoom(codeRaw);
    if (!room.challenge) {
      throw new AppError(409, 'CHALLENGE_NOT_ACTIVE', 'No active challenge right now.');
    }
    const outcome = applyChallengeAction(room.challenge, userId, action, now);
    if (outcome.accepted) {
      this.#emit(room, outcome.finished ? 'challenge_result' : 'challenge_state');
    }
    return outcome;
  }

  #serializeVisibleChallenge(room, now = Date.now()) {
    const ch = room?.challenge;
    if (!ch || room.status !== 'active') return null;
    if (
      ch.status === 'finished' &&
      ch.endedAt !== null &&
      now - ch.endedAt >= (this.cfg.challengeResultTtlMs ?? 8000)
    ) {
      return null;
    }
    return serializeChallenge(ch, now);
  }

  getChallengeState(codeRaw, now = Date.now()) {
    const room = this.#requireRoom(codeRaw);
    return this.#serializeVisibleChallenge(room, now);
  }

  clearChallenge(codeRaw, hostId) {
    const room = this.#requireRoom(codeRaw);
    this.#requireHost(room, hostId);
    room.challenge = null;
    this.#emit(room, 'challenge_state');
    return room;
  }

  #requireRoom(codeRaw) {
    const room = this.getRoom(codeRaw);
    if (!room || room.status === 'closed') {
      throw new AppError(404, 'ROOM_NOT_FOUND', 'This room is no longer available.');
    }
    return room;
  }

  #requireHost(room, userId) {
    if (room.hostUserId !== userId) {
      throw new AppError(403, 'NOT_HOST', 'Only the room host can perform this action.');
    }
  }
}
