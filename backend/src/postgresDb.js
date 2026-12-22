import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import pg from 'pg';
import { AVATAR_COLORS, config } from './config.js';
import { createId, generateSessionToken, hashPassword, hashToken, pickRandom, verifyPassword } from './crypto.js';
import { AppError } from './db.js';

const { Pool } = pg;
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PG_SCHEMA_PATH = path.resolve(__dirname, '..', 'schema.postgres.sql');

function shouldUseSsl(connectionString) {
  if (process.env.PGSSLMODE === 'disable') return false;
  try {
    const u = new URL(connectionString);
    return u.hostname !== 'localhost' && u.hostname !== '127.0.0.1';
  } catch {
    return true;
  }
}

/**
 * PostgreSQL adapter (Neon / Supabase / Render Postgres).
 * Mirrors the HotPotatoDb interface so local SQLite and cloud Postgres
 * share identical game logic and API semantics.
 */
export class PostgresHotPotatoDb {
  constructor(connectionString) {
    this.pool = new Pool({
      connectionString,
      ssl: shouldUseSsl(connectionString) ? { rejectUnauthorized: false } : false,
      max: 10,
      idleTimeoutMillis: 30_000,
    });
    this.isAsync = true;
    this._lastSeenWriteByToken = new Map();
  }

  async init() {
    const schema = fs.readFileSync(PG_SCHEMA_PATH, 'utf8');
    await this.pool.query(schema);
  }

  async #publicUser(row) {
    if (!row) return null;
    const statsRes = await this.pool.query(
      `SELECT
         COUNT(*)::int AS total_matches,
         COALESCE(SUM(CASE WHEN outcome = 'won' THEN 1 ELSE 0 END), 0)::int AS wins,
         COALESCE(SUM(CASE WHEN outcome = 'lost' THEN 1 ELSE 0 END), 0)::int AS losses
       FROM match_players
       WHERE user_id = $1 AND outcome IN ('won', 'lost')`,
      [row.id],
    );
    const stats = statsRes.rows[0] ?? {};
    return {
      id: row.id,
      username: row.username,
      displayName: row.display_name,
      avatarColor: row.avatar_color,
      createdAt: Number(row.created_at),
      stats: {
        totalMatches: Number(stats.total_matches ?? 0),
        wins: Number(stats.wins ?? 0),
        losses: Number(stats.losses ?? 0),
      },
    };
  }

  async registerUser({ username, password, now = Date.now() }) {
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
    const existing = await this.pool.query(
      'SELECT 1 FROM users WHERE LOWER(username) = LOWER($1)',
      [clean],
    );
    if (existing.rowCount > 0) {
      throw new AppError(409, 'USERNAME_TAKEN', 'That username is already taken.');
    }
    const id = createId('usr');
    const { hash, salt } = hashPassword(password);
    const color = pickRandom(AVATAR_COLORS);
    await this.pool.query(
      `INSERT INTO users (id, username, display_name, password_hash, password_salt, avatar_color, created_at, updated_at)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8)`,
      [id, clean, clean, hash, salt, color, now, now],
    );
    const token = await this.createSession(id, now);
    const userRow = (await this.pool.query(
      'SELECT id, username, display_name, avatar_color, created_at FROM users WHERE id = $1',
      [id],
    )).rows[0];
    return { user: await this.#publicUser(userRow), token };
  }

  async loginUser({ username, password, now = Date.now() }) {
    const clean = String(username ?? '').trim();
    if (!clean || typeof password !== 'string' || !password) {
      throw new AppError(400, 'MISSING_CREDENTIALS', 'Enter your username and password.');
    }
    const res = await this.pool.query(
      `SELECT id, username, display_name, password_hash, password_salt, avatar_color, created_at
       FROM users WHERE LOWER(username) = LOWER($1)`,
      [clean],
    );
    const row = res.rows[0];
    if (!row || !verifyPassword(password, row.password_hash, row.password_salt)) {
      throw new AppError(401, 'INVALID_CREDENTIALS', 'Username or password is incorrect.');
    }
    const token = await this.createSession(row.id, now);
    return { user: await this.#publicUser(row), token };
  }

  async changePassword({ userId, currentPassword, newPassword, now = Date.now() }) {
    const res = await this.pool.query(
      `SELECT id, password_hash, password_salt FROM users WHERE id = $1`,
      [userId],
    );
    const row = res.rows[0];
    if (!row) throw new AppError(404, 'USER_NOT_FOUND', 'Account not found.');
    if (!verifyPassword(currentPassword, row.password_hash, row.password_salt)) {
      throw new AppError(401, 'INVALID_CURRENT_PASSWORD', 'Current password is incorrect.');
    }
    if (typeof newPassword !== 'string' || newPassword.length < 6 || newPassword.length > 128) {
      throw new AppError(400, 'INVALID_PASSWORD', 'Use at least 6 characters for your new password.');
    }
    const { hash, salt } = hashPassword(newPassword);
    await this.pool.query(
      'UPDATE users SET password_hash = $1, password_salt = $2, updated_at = $3 WHERE id = $4',
      [hash, salt, now, userId],
    );
    await this.pool.query('DELETE FROM sessions WHERE user_id = $1', [userId]);
    const token = await this.createSession(userId, now);
    return { token };
  }

  async createSession(userId, now = Date.now()) {
    const token = generateSessionToken();
    const tokenHash = hashToken(token);
    await this.pool.query(
      `INSERT INTO sessions (token_hash, user_id, created_at, expires_at, last_seen_at)
       VALUES ($1, $2, $3, $4, $5)`,
      [tokenHash, userId, now, now + config.sessionTtlMs, now],
    );
    return token;
  }

  async authenticateToken(token, now = Date.now()) {
    if (!token || typeof token !== 'string') return null;
    const tokenHash = hashToken(token);
    const res = await this.pool.query(
      `SELECT s.token_hash, s.expires_at, u.id, u.username, u.display_name, u.avatar_color, u.created_at
       FROM sessions s
       JOIN users u ON u.id = s.user_id
       WHERE s.token_hash = $1`,
      [tokenHash],
    );
    const row = res.rows[0];
    if (!row) return null;
    if (Number(row.expires_at) <= now) {
      await this.pool.query('DELETE FROM sessions WHERE token_hash = $1', [tokenHash]);
      return null;
    }
    // Throttle last_seen_at writes to once per minute per session to avoid DB write storms.
    const lastWrite = this._lastSeenWriteByToken.get(tokenHash) ?? 0;
    if (now - lastWrite >= 60_000) {
      this._lastSeenWriteByToken.set(tokenHash, now);
      if (this._lastSeenWriteByToken.size > 2000) {
        this._lastSeenWriteByToken.clear();
      }
      this.pool.query('UPDATE sessions SET last_seen_at = $1 WHERE token_hash = $2', [now, tokenHash]).catch(() => {});
    }
    return this.#publicUser(row);
  }

  async revokeToken(token) {
    if (!token) return;
    await this.pool.query('DELETE FROM sessions WHERE token_hash = $1', [hashToken(token)]);
  }

  purgeExpiredSessions(now = Date.now()) {
    this.pool.query('DELETE FROM sessions WHERE expires_at <= $1', [now]).catch(() => {});
  }

  async getUserById(userId) {
    const res = await this.pool.query(
      'SELECT id, username, display_name, avatar_color, created_at FROM users WHERE id = $1',
      [userId],
    );
    return this.#publicUser(res.rows[0]);
  }

  // Write-through persistence hooks called by synchronous GameEngine.
  saveRoom(room, now = Date.now()) {
    this.pool.query(
      `INSERT INTO rooms (code, host_user_id, mode, duration_sec, privacy, max_players, status, app_version, created_at, updated_at, expires_at)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)
       ON CONFLICT(code) DO UPDATE SET
         host_user_id = EXCLUDED.host_user_id,
         mode = EXCLUDED.mode,
         duration_sec = EXCLUDED.duration_sec,
         privacy = EXCLUDED.privacy,
         max_players = EXCLUDED.max_players,
         status = EXCLUDED.status,
         updated_at = EXCLUDED.updated_at,
         expires_at = EXCLUDED.expires_at`,
      [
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
      ],
    ).catch((err) => console.error('[hot-potato] pg saveRoom error:', err.message));
  }

  getRoomRecord() {
    // Live rooms are tracked authoritatively in memory; returning null avoids blocking hot paths.
    return null;
  }

  upsertRoomPlayer(roomCode, userId, seatOrder, isConnected, now = Date.now()) {
    this.pool.query(
      `INSERT INTO room_players (room_code, user_id, seat_order, is_connected, joined_at, last_seen_at)
       VALUES ($1, $2, $3, $4, $5, $6)
       ON CONFLICT(room_code, user_id) DO UPDATE SET
         is_connected = EXCLUDED.is_connected,
         last_seen_at = EXCLUDED.last_seen_at`,
      [roomCode, userId, seatOrder, isConnected ? 1 : 0, now, now],
    ).catch((err) => console.error('[hot-potato] pg upsertRoomPlayer error:', err.message));
  }

  removeRoomPlayer(roomCode, userId) {
    this.pool.query(
      'DELETE FROM room_players WHERE room_code = $1 AND user_id = $2',
      [roomCode, userId],
    ).catch((err) => console.error('[hot-potato] pg removeRoomPlayer error:', err.message));
  }

  setRoomPlayerConnected(roomCode, userId, isConnected, now = Date.now()) {
    this.pool.query(
      'UPDATE room_players SET is_connected = $1, last_seen_at = $2 WHERE room_code = $3 AND user_id = $4',
      [isConnected ? 1 : 0, now, roomCode, userId],
    ).catch((err) => console.error('[hot-potato] pg setRoomPlayerConnected error:', err.message));
  }

  updateRoomStatus(roomCode, status, now = Date.now()) {
    this.pool.query(
      'UPDATE rooms SET status = $1, updated_at = $2 WHERE code = $3',
      [status, now, roomCode],
    ).catch((err) => console.error('[hot-potato] pg updateRoomStatus error:', err.message));
  }

  recordMatch({ id, roomCode, hostUserId, mode, durationSec, status, bombHolderIds, players, startedAt, endedAt }) {
    (async () => {
      const client = await this.pool.connect();
      try {
        await client.query('BEGIN');
        await client.query(
          `INSERT INTO matches (id, room_code, host_user_id, mode, duration_sec, player_count, status, bomb_holders_json, started_at, ended_at)
           VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)`,
          [id, roomCode, hostUserId, mode, durationSec, players.length, status, JSON.stringify(bombHolderIds), startedAt, endedAt],
        );
        for (const p of players) {
          const outcome = status === 'cancelled'
            ? 'cancelled'
            : bombHolderIds.includes(p.id) ? 'lost' : 'won';
          await client.query(
            `INSERT INTO match_players (match_id, user_id, display_name, avatar_color, outcome, was_host)
             VALUES ($1, $2, $3, $4, $5, $6)`,
            [id, p.id, p.name, p.color, outcome, p.id === hostUserId ? 1 : 0],
          );
        }
        await client.query('COMMIT');
      } catch (err) {
        await client.query('ROLLBACK').catch(() => {});
        console.error('[hot-potato] pg recordMatch error:', err.message);
      } finally {
        client.release();
      }
    })();
  }

  async getMatchHistory(userId, limit = 50) {
    const safeLimit = Math.min(Math.max(1, Number(limit) || 50), 100);
    const res = await this.pool.query(
      `SELECT m.id, m.room_code, m.mode, m.duration_sec, m.player_count, m.status,
              m.bomb_holders_json, m.started_at, m.ended_at,
              mp.outcome, mp.was_host
       FROM match_players mp
       JOIN matches m ON m.id = mp.match_id
       WHERE mp.user_id = $1
       ORDER BY m.ended_at DESC
       LIMIT $2`,
      [userId, safeLimit],
    );

    const out = [];
    for (const row of res.rows) {
      const pRes = await this.pool.query(
        `SELECT user_id, display_name, avatar_color, outcome, was_host
         FROM match_players
         WHERE match_id = $1
         ORDER BY was_host DESC, display_name ASC`,
        [row.id],
      );
      out.push({
        id: row.id,
        roomCode: row.room_code,
        mode: row.mode,
        durationSec: Number(row.duration_sec),
        playerCount: Number(row.player_count),
        status: row.status,
        outcome: row.outcome,
        wasHost: Boolean(row.was_host),
        bombHolderIds: JSON.parse(row.bomb_holders_json || '[]'),
        participants: pRes.rows.map((p) => ({
          id: p.user_id,
          name: p.display_name,
          color: p.avatar_color,
          outcome: p.outcome,
          wasHost: Boolean(p.was_host),
        })),
        startedAt: Number(row.started_at),
        endedAt: Number(row.ended_at),
      });
    }
    return out;
  }

  async close() {
    await this.pool.end();
  }
}
