import crypto from 'node:crypto';
import { ROOM_CODE_ALPHABET } from './config.js';

const SCRYPT_KEYLEN = 64;
const SCRYPT_PARAMS = { N: 16384, r: 8, p: 1 };

export function createId(prefix = '') {
  const raw = crypto.randomUUID();
  return prefix ? `${prefix}_${raw}` : raw;
}

export function hashPassword(password, saltHex = crypto.randomBytes(16).toString('hex')) {
  const derived = crypto.scryptSync(password, saltHex, SCRYPT_KEYLEN, SCRYPT_PARAMS);
  return { hash: derived.toString('hex'), salt: saltHex };
}

export function verifyPassword(password, expectedHashHex, saltHex) {
  if (!password || !expectedHashHex || !saltHex) return false;
  const derived = crypto.scryptSync(password, saltHex, SCRYPT_KEYLEN, SCRYPT_PARAMS);
  const expected = Buffer.from(expectedHashHex, 'hex');
  if (derived.length !== expected.length) return false;
  return crypto.timingSafeEqual(derived, expected);
}

export function generateSessionToken() {
  return crypto.randomBytes(32).toString('base64url');
}

export function hashToken(token) {
  return crypto.createHash('sha256').update(token).digest('hex');
}

export function generateRoomCode(length = 6) {
  let code = '';
  for (let i = 0; i < length; i += 1) {
    code += ROOM_CODE_ALPHABET[crypto.randomInt(0, ROOM_CODE_ALPHABET.length)];
  }
  return code;
}

/** Generates an opaque lowercase hex tag (default 4 bytes = 8 hex chars) for BLE proximity frames. */
export function generateHexTag(bytes = 4) {
  return crypto.randomBytes(bytes).toString('hex');
}

/** Signs a room invitation code with HMAC-SHA256 (returns 16 lowercase hex chars). */
export function signRoomInvite(roomCode, nonce, secret) {
  return crypto
    .createHmac('sha256', secret)
    .update(`hotpotato:v1:${roomCode}:${nonce}`)
    .digest('hex')
    .slice(0, 16);
}

/** Constant-time verification of an HMAC-SHA256 room invite signature. */
export function verifyRoomInvite(roomCode, nonce, sig, secret) {
  if (!roomCode || !nonce || !sig || typeof sig !== 'string') return false;
  const expected = signRoomInvite(roomCode, nonce, secret);
  const a = Buffer.from(sig.toLowerCase(), 'utf8');
  const b = Buffer.from(expected, 'utf8');
  if (a.length !== b.length) return false;
  return crypto.timingSafeEqual(a, b);
}

export function pickRandom(items) {
  if (!items.length) return undefined;
  return items[crypto.randomInt(0, items.length)];
}

export function pickDistinctRandom(items, count) {
  if (items.length < count) {
    throw new Error(`Cannot pick ${count} distinct items from array of length ${items.length}`);
  }
  const pool = [...items];
  for (let i = pool.length - 1; i > 0; i -= 1) {
    const j = crypto.randomInt(0, i + 1);
    [pool[i], pool[j]] = [pool[j], pool[i]];
  }
  return pool.slice(0, count);
}
