-- HOT POTATO Authoritative Multiplayer Database Schema
-- Primary engine: SQLite (via Node 22/24 built-in node:sqlite)
-- Portable to PostgreSQL / Supabase with minimal type adjustments
-- (INTEGER timestamps -> BIGINT, TEXT COLLATE NOCASE -> CITEXT).

PRAGMA foreign_keys = ON;
PRAGMA journal_mode = WAL;

-- Registered user accounts. Passwords are NEVER stored in plaintext;
-- only per-user salted scrypt hashes are persisted.
CREATE TABLE IF NOT EXISTS users (
  id             TEXT PRIMARY KEY,
  username       TEXT NOT NULL UNIQUE COLLATE NOCASE,
  display_name   TEXT NOT NULL,
  password_hash  TEXT NOT NULL,
  password_salt  TEXT NOT NULL,
  avatar_color   TEXT NOT NULL DEFAULT '#ff627a',
  created_at     INTEGER NOT NULL,
  updated_at     INTEGER NOT NULL
);

-- Server-side opaque bearer sessions stored as SHA-256 token hashes.
-- Raw tokens are only returned once at login/register time.
CREATE TABLE IF NOT EXISTS sessions (
  token_hash     TEXT PRIMARY KEY,
  user_id        TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at     INTEGER NOT NULL,
  expires_at     INTEGER NOT NULL,
  last_seen_at   INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_sessions_user_id ON sessions(user_id);
CREATE INDEX IF NOT EXISTS idx_sessions_expires_at ON sessions(expires_at);

-- Persistent room metadata. Live connection state and secret bomb holders
-- are kept strictly server-side and filtered per player on broadcast.
CREATE TABLE IF NOT EXISTS rooms (
  code           TEXT PRIMARY KEY,
  host_user_id   TEXT NOT NULL REFERENCES users(id),
  mode           TEXT NOT NULL CHECK (mode IN ('classic', 'double', 'invisible')),
  duration_sec   INTEGER NOT NULL CHECK (duration_sec BETWEEN 15 AND 1800),
  privacy        TEXT NOT NULL CHECK (privacy IN ('Private', 'Nearby')),
  max_players    INTEGER NOT NULL DEFAULT 32 CHECK (max_players BETWEEN 2 AND 500),
  status         TEXT NOT NULL CHECK (status IN ('lobby', 'countdown', 'active', 'finished', 'closed')),
  app_version    TEXT NOT NULL DEFAULT '1.0.0',
  created_at     INTEGER NOT NULL,
  updated_at     INTEGER NOT NULL,
  expires_at     INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_rooms_status ON rooms(status);
CREATE INDEX IF NOT EXISTS idx_rooms_expires_at ON rooms(expires_at);

-- Room membership & live connection tracking.
CREATE TABLE IF NOT EXISTS room_players (
  room_code      TEXT NOT NULL REFERENCES rooms(code) ON DELETE CASCADE,
  user_id        TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  seat_order     INTEGER NOT NULL,
  is_connected   INTEGER NOT NULL DEFAULT 1,
  joined_at      INTEGER NOT NULL,
  last_seen_at   INTEGER NOT NULL,
  PRIMARY KEY (room_code, user_id)
);

CREATE INDEX IF NOT EXISTS idx_room_players_user ON room_players(user_id);

-- Completed or cancelled match archive.
-- NOTE: In 'invisible' mode, bomb_holders_json is ONLY exposed to clients
-- after status = 'finished'.
CREATE TABLE IF NOT EXISTS matches (
  id                 TEXT PRIMARY KEY,
  room_code          TEXT NOT NULL,
  host_user_id       TEXT NOT NULL REFERENCES users(id),
  mode               TEXT NOT NULL CHECK (mode IN ('classic', 'double', 'invisible')),
  duration_sec       INTEGER NOT NULL,
  player_count       INTEGER NOT NULL,
  status             TEXT NOT NULL CHECK (status IN ('finished', 'cancelled')),
  bomb_holders_json  TEXT NOT NULL DEFAULT '[]',
  started_at         INTEGER NOT NULL,
  ended_at           INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_matches_room_code ON matches(room_code);
CREATE INDEX IF NOT EXISTS idx_matches_ended_at ON matches(ended_at DESC);

-- Per-player match history & win/loss outcome.
CREATE TABLE IF NOT EXISTS match_players (
  match_id       TEXT NOT NULL REFERENCES matches(id) ON DELETE CASCADE,
  user_id        TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  display_name   TEXT NOT NULL,
  avatar_color   TEXT NOT NULL,
  outcome        TEXT NOT NULL CHECK (outcome IN ('won', 'lost', 'cancelled')),
  was_host       INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (match_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_match_players_user_id ON match_players(user_id);
