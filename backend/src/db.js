import fs from 'node:fs';
import path from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import { AVATAR_COLORS, config } from './config.js';
import { createId, generateSessionToken, hashPassword, hashToken, pickRandom, verifyPassword } from './crypto.js';

export class HotPotatoDb {
  constructor(dbPath = config.dbPath, schemaPath = config.schemaPath) {
    if (dbPath !== ':memory:') {
      fs.mkdirSync(path.dirname(dbPath), { recursive: true });
    }
    this.db = new DatabaseSync(dbPath);
    const schema = fs.readFileSync(schemaPath, 'utf8');
    this.db.exec(schema);
    this.#prepareStatements();
  }

  #prepareStatements() {
    this.stmt = {
      insertUser: this.db.prepare(`
        INSERT INTO users (id, username, display_name, password_hash, password_salt, avatar_color, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
      `),
      getUserByUsername: this.db.prepare(`
        SELECT id, username, display_name, password_hash, password_salt, avatar_color, created_at, updated_at
        FROM users WHERE username = ?
      `),
      getUserById: this.db.prepare(`
        SELECT id, username, display_name, avatar_color, created_at, updated_at
        FROM users WHERE id = ?
      `),
      getUserAuthById: this.db.prepare(`
        SELECT id, username, display_name, password_hash, password_salt, avatar_color
        FROM users WHERE id = ?
      `),
      updatePassword: this.db.prepare(`
        UPDATE users SET password_hash = ?, password_salt = ?, updated_at = ? WHERE id = ?
      `),
      insertSession: this.db.prepare(`
        INSERT INTO sessions (token_hash, user_id, created_at, expires_at, last_seen_at)
        VALUES (?, ?, ?, ?, ?)
      `),
      getSessionUser: this.db.prepare(`
        SELECT s.token_hash, s.expires_at, u.id, u.username, u.display_name, u.avatar_color, u.created_at
        FROM sessions s
        JOIN users u ON u.id = s.user_id
        WHERE s.token_hash = ?
      `),
      touchSession: this.db.prepare(`UPDATE sessions SET last_seen_at = ? WHERE token_hash = ?`),
      deleteSession: this.db.prepare(`DELETE FROM sessions WHERE token_hash = ?`),
      deleteUserSessions: this.db.prepare(`DELETE FROM sessions WHERE user_id = ?`),
      purgeExpiredSessions: this.db.prepare(`DELETE FROM sessions WHERE expires_at <= ?`),

      upsertRoom: this.db.prepare(`
        INSERT INTO rooms (code, host_user_id, mode, duration_sec, privacy, max_players, status, app_version, created_at, updated_at, expires_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(code) DO UPDATE SET
          host_user_id = excluded.host_user_id,
          mode = excluded.mode,
          duration_sec = excluded.duration_sec,
          privacy = excluded.privacy,
          max_players = excluded.max_players,
          status = excluded.status,
          updated_at = excluded.updated_at,
          expires_at = excluded.expires_at
      `),
      getRoom: this.db.prepare(`SELECT * FROM rooms WHERE code = ?`),
      upsertRoomPlayer: this.db.prepare(`
        INSERT INTO room_players (room_code, user_id, seat_order, is_connected, joined_at, last_seen_at)
        VALUES (?, ?, ?, ?, ?, ?)
        ON CONFLICT(room_code, user_id) DO UPDATE SET
          is_connected = excluded.is_connected,
          last_seen_at = excluded.last_seen_at
      `),
      removeRoomPlayer: this.db.prepare(`DELETE FROM room_players WHERE room_code = ? AND user_id = ?`),
      setRoomPlayerConnected: this.db.prepare(`
        UPDATE room_players SET is_connected = ?, last_seen_at = ? WHERE room_code = ? AND user_id = ?
      `),
      updateRoomStatus: this.db.prepare(`UPDATE rooms SET status = ?, updated_at = ? WHERE code = ?`),

      insertMatch: this.db.prepare(`
        INSERT INTO matches (id, room_code, host_user_id, mode, duration_sec, player_count, status, bomb_holders_json, started_at, ended_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      `),
      insertMatchPlayer: this.db.prepare(`
        INSERT INTO match_players (match_id, user_id, display_name, avatar_color, outcome, was_host)
        VALUES (?, ?, ?, ?, ?, ?)
      `),
      getHistoryByUser: this.db.prepare(`
        SELECT m.id, m.room_code, m.mode, m.duration_sec, m.player_count, m.status,
               m.bomb_holders_json, m.started_at, m.ended_at,
               mp.outcome, mp.was_host
        FROM match_players mp
        JOIN matches m ON m.id = mp.match_id
        WHERE mp.user_id = ?
        ORDER BY m.ended_at DESC
        LIMIT ?
      `),
      getMatchPlayers: this.db.prepare(`
        SELECT user_id, display_name, avatar_color, outcome, was_host
        FROM match_players
        WHERE match_id = ?
        ORDER BY was_host DESC, display_name ASC
      `),
      getUserStats: this.db.prepare(`
        SELECT
          COUNT(*) AS total_matches,
          SUM(CASE WHEN outcome = 'won' THEN 1 ELSE 0 END) AS wins,
          SUM(CASE WHEN outcome = 'lost' THEN 1 ELSE 0 END) AS losses
        FROM match_players
        WHERE user_id = ? AND outcome IN ('won', 'lost')
      `),
    };
  }

  publicUser(row) {
    if (!row) return null;
    const stats = this.stmt.getUserStats.get(row.id);
    return {
      id: row.id,
      username: row.username,
      displayName: row.display_name,
      avatarColor: row.avatar_color,
      createdAt: row.created_at,
      stats: {
        totalMatches: Number(stats?.total_matches ?? 0),
        wins: Number(stats?.wins ?? 0),
        losses: Number(stats?.losses ?? 0),
      },
    };
  }

  registerUser({ username, password, now = Date.now() }) {
    const clean = String(username ?? '').trim();
    if (clean.length < 3 || clean.length > 24) {
      throw new AppError(400, 'INVALID_USERNAME', 'Use 3 to 24 characters for your username.');
    }
    if (!/^[A-Za-z0-9_.\- ]+$/.test(clean)) {
      throw new AppError(400, 'INVALID_USERNAME', 'Username can use letters, numbers, spaces, dots, hyphens or underscores.');
    }
    if (typeof password !== 'string' || password.length < 6 || password.length > 128) {
      throw new AppError(400, 'INVALID_PASSWORD', 'Use at least 6 characters for your password.');
    }
    if (this.stmt.getUserByUsername.get(clean)) {
      throw new AppError(409, 'USERNAME_TAKEN', 'That username is already taken.');
    }
    const id = createId('usr');
    const { hash, salt } = hashPassword(password);
    const color = pickRandom(AVATAR_COLORS);
    this.stmt.insertUser.run(id, clean, clean, hash, salt, color, now, now);
    const token = this.createSession(id, now);
    return { user: this.publicUser(this.stmt.getUserById.get(id)), token };
  }

  loginUser({ username, password, now = Date.now() }) {
    const clean = String(username ?? '').trim();
    if (!clean || typeof password !== 'string' || !password) {
      throw new AppError(400, 'MISSING_CREDENTIALS', 'Enter your username and password.');
    }
    const row = this.stmt.getUserByUsername.get(clean);
    if (!row || !verifyPassword(password, row.password_hash, row.password_salt)) {
      throw new AppError(401, 'INVALID_CREDENTIALS', 'Username or password is incorrect.');
    }
    const token = this.createSession(row.id, now);
    return { user: this.publicUser(row), token };
  }

  changePassword({ userId, currentPassword, newPassword, now = Date.now() }) {
    const row = this.stmt.getUserAuthById.get(userId);
    if (!row) throw new AppError(404, 'USER_NOT_FOUND', 'Account not found.');
    if (!verifyPassword(currentPassword, row.password_hash, row.password_salt)) {
      throw new AppError(401, 'INVALID_CURRENT_PASSWORD', 'Current password is incorrect.');
    }
    if (typeof newPassword !== 'string' || newPassword.length < 6 || newPassword.length > 128) {
      throw new AppError(400, 'INVALID_PASSWORD', 'Use at least 6 characters for your new password.');
    }
    const { hash, salt } = hashPassword(newPassword);
    this.stmt.updatePassword.run(hash, salt, now, userId);
    this.stmt.deleteUserSessions.run(userId);
    const token = this.createSession(userId, now);
    return { token };
  }

  createSession(userId, now = Date.now()) {
    const token = generateSessionToken();
    const tokenHash = hashToken(token);
    this.stmt.insertSession.run(tokenHash, userId, now, now + config.sessionTtlMs, now);
    return token;
  }

  authenticateToken(token, now = Date.now()) {
    if (!token || typeof token !== 'string') return null;
    const tokenHash = hashToken(token);
    const row = this.stmt.getSessionUser.get(tokenHash);
    if (!row) return null;
    if (row.expires_at <= now) {
      this.stmt.deleteSession.run(tokenHash);
      return null;
    }
    this.stmt.touchSession.run(now, tokenHash);
    return this.publicUser(row);
  }

  revokeToken(token) {
    if (!token) return;
    this.stmt.deleteSession.run(hashToken(token));
  }

  purgeExpiredSessions(now = Date.now()) {
    this.stmt.purgeExpiredSessions.run(now);
  }

  getUserById(userId) {
    return this.publicUser(this.stmt.getUserById.get(userId));
  }

  saveRoom(room, now = Date.now()) {
    this.stmt.upsertRoom.run(
      room.code,
      room.hostUserId,
      room.setup.mode,
      room.setup.duration,
      room.setup.privacy,
      room.maxPlayers,
      room.status,
      config.appVersion,
      room.createdAt,
      now,
      room.expiresAt,
    );
  }

  getRoomRecord(code) {
    return this.stmt.getRoom.get(code) ?? null;
  }

  upsertRoomPlayer(roomCode, userId, seatOrder, isConnected, now = Date.now()) {
    this.stmt.upsertRoomPlayer.run(roomCode, userId, seatOrder, isConnected ? 1 : 0, now, now);
  }

  removeRoomPlayer(roomCode, userId) {
    this.stmt.removeRoomPlayer.run(roomCode, userId);
  }

  setRoomPlayerConnected(roomCode, userId, isConnected, now = Date.now()) {
    this.stmt.setRoomPlayerConnected.run(isConnected ? 1 : 0, now, roomCode, userId);
  }

  updateRoomStatus(roomCode, status, now = Date.now()) {
    this.stmt.updateRoomStatus.run(status, now, roomCode);
  }

  recordMatch({ id, roomCode, hostUserId, mode, durationSec, status, bombHolderIds, players, startedAt, endedAt }) {
    this.db.exec('BEGIN');
    try {
      this.stmt.insertMatch.run(
        id,
        roomCode,
        hostUserId,
        mode,
        durationSec,
        players.length,
        status,
        JSON.stringify(bombHolderIds),
        startedAt,
        endedAt,
      );
      for (const p of players) {
        const outcome = status === 'cancelled'
          ? 'cancelled'
          : bombHolderIds.includes(p.id) ? 'lost' : 'won';
        this.stmt.insertMatchPlayer.run(
          id,
          p.id,
          p.name,
          p.color,
          outcome,
          p.id === hostUserId ? 1 : 0,
        );
      }
      this.db.exec('COMMIT');
    } catch (err) {
      this.db.exec('ROLLBACK');
      throw err;
    }
  }

  getMatchHistory(userId, limit = 50) {
    const safeLimit = Math.min(Math.max(1, Number(limit) || 50), 100);
    const rows = this.stmt.getHistoryByUser.all(userId, safeLimit);
    return rows.map((row) => {
      const holders = JSON.parse(row.bomb_holders_json || '[]');
      const participants = this.stmt.getMatchPlayers.all(row.id).map((p) => ({
        id: p.user_id,
        name: p.display_name,
        color: p.avatar_color,
        outcome: p.outcome,
        wasHost: Boolean(p.was_host),
      }));
      return {
        id: row.id,
        roomCode: row.room_code,
        mode: row.mode,
        durationSec: row.duration_sec,
        playerCount: row.player_count,
        status: row.status,
        outcome: row.outcome,
        wasHost: Boolean(row.was_host),
        bombHolderIds: holders,
        participants,
        startedAt: row.started_at,
        endedAt: row.ended_at,
      };
    });
  }

  close() {
    this.db.close();
  }
}

export class AppError extends Error {
  constructor(status, code, message) {
    super(message);
    this.status = status;
    this.code = code;
  }
}
