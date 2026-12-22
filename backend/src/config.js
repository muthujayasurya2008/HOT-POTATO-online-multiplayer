import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));

function intEnv(name, fallback, min = 1, max = Number.MAX_SAFE_INTEGER) {
  const raw = process.env[name];
  if (raw === undefined || raw === '') return fallback;
  const parsed = Number.parseInt(raw, 10);
  if (!Number.isFinite(parsed) || parsed < min || parsed > max) {
    throw new Error(`Invalid numeric env ${name}=${raw}`);
  }
  return parsed;
}

export const config = Object.freeze({
  host: process.env.HOST ?? '0.0.0.0',
  port: intEnv('PORT', 8787, 1, 65535),
  dbPath: process.env.DB_PATH ?? path.resolve(__dirname, '..', 'data', 'hot_potato.sqlite'),
  schemaPath: path.resolve(__dirname, '..', 'schema.sql'),
  appVersion: process.env.APP_VERSION ?? '1.0.0',
  maxPlayersDefault: intEnv('MAX_PLAYERS', 32, 2, 500),
  minDurationSec: 15,
  maxDurationSec: 1800,
  roomTtlMs: intEnv('ROOM_TTL_MS', 2 * 60 * 60 * 1000, 60_000),
  sessionTtlMs: intEnv('SESSION_TTL_MS', 30 * 24 * 60 * 60 * 1000, 60_000),
  countdownMs: intEnv('COUNTDOWN_MS', 3000, 500, 15_000),
  countdownGoDelayMs: intEnv('COUNTDOWN_GO_DELAY_MS', 600, 0, 5000),
  invisibleHoldMs: intEnv('INVISIBLE_HOLD_MS', 10_000, 500, 60_000),
  // Calibrated for ADVERTISE_TX_POWER_LOW (reliable touch / nearby ~15–30 cm transfer across Android phones).
  // Uses conservative average when both phones report, while allowing single-sided reports so
  // angled phones or asymmetric antennas never deadlock a real close-range transfer.
  // Calibrated for ADVERTISE_TX_POWER_LOW (~20 cm radius transfer across Android phones).
  proximityRssiThreshold: intEnv('PROXIMITY_RSSI_THRESHOLD', -58, -100, -10),
  proximityHysteresisDb: intEnv('PROXIMITY_HYSTERESIS_DB', 6, 2, 25),
  proximityCooldownMs: intEnv('PROXIMITY_COOLDOWN_MS', 2000, 500, 30_000),
  proximityReportMaxAgeMs: intEnv('PROXIMITY_REPORT_MAX_AGE_MS', 1500, 250, 10_000),
  // 1-hit instant transfer on first close reading (zero extra round-trip wait).
  proximityConsecutiveHits: intEnv('PROXIMITY_CONSECUTIVE_HITS', 1, 1, 10),
  proximityPeerMarginDb: intEnv('PROXIMITY_PEER_MARGIN_DB', 3, 0, 20),
  proximityRequireBilateral: process.env.PROXIMITY_REQUIRE_BILATERAL === 'true',
  // Wi-Fi Aware RTT ranging is used strictly when tightly within range AND NOT contradicted by weak BLE.
  // Wi-Fi Direct DNS-SD is a 20–50 m radio and must NEVER relax the distance threshold.
  wifiAwareMaxDistanceMm: intEnv('WIFI_AWARE_MAX_DISTANCE_MM', 250, 100, 5000),
  wifiAwareHysteresisMm: intEnv('WIFI_AWARE_HYSTERESIS_MM', 250, 100, 2000),
  wifiAwareBleGuardRssi: intEnv('WIFI_AWARE_BLE_GUARD_RSSI', -68, -100, -20),
  wifiHybridConfirmMs: intEnv('WIFI_HYBRID_CONFIRM_MS', 2500, 500, 10_000),
  wifiHybridRssiBonusDb: intEnv('WIFI_HYBRID_RSSI_BONUS_DB', 0, 0, 15),
  // Automatically clear finished Double Bomb Battle result from room state so it cannot reappear.
  challengeResultTtlMs: intEnv('CHALLENGE_RESULT_TTL_MS', 8000, 500, 60_000),
  inviteSecret: process.env.INVITE_SECRET ?? null,
  passConfirmMs: intEnv('PASS_CONFIRM_MS', 0, 0, 5000),
  reconnectGraceMs: intEnv('RECONNECT_GRACE_MS', 20_000, 500, 300_000),
  tickIntervalMs: intEnv('TICK_INTERVAL_MS', 100, 25, 1000),
  rateLimitWindowMs: 60_000,
  rateLimitAuthMax: intEnv('RATE_LIMIT_AUTH_MAX', 40, 5, 10_000),
  corsOrigins: process.env.CORS_ORIGINS ?? '*',
});

export const ROOM_CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
export const AVATAR_COLORS = Object.freeze([
  '#ff627a',
  '#c4a8ff',
  '#ff9b48',
  '#76e9c1',
  '#5bc0ff',
  '#ffd166',
  '#ff7ab6',
  '#9ef01a',
]);

export const MODES = Object.freeze(['classic', 'double', 'invisible']);
export const PRIVACY_OPTIONS = Object.freeze(['Private', 'Nearby']);
