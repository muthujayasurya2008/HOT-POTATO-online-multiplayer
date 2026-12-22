import assert from 'node:assert/strict';
import { describe, it, before, after } from 'node:test';
import { HotPotatoDb } from '../src/db.js';
import { GameEngine } from '../src/gameEngine.js';

function makeUser(id, name) {
  return { id, displayName: name, avatarColor: '#76e9c1' };
}

function setupActiveRoom(engine, mode, users, t0) {
  const room = engine.createRoom(users[0], { mode, duration: 60, privacy: 'Private' }, {}, t0);
  for (let i = 1; i < users.length; i += 1) {
    engine.joinRoom(room.code, users[i], { now: t0 });
  }
  engine.startMatch(room.code, users[0].id, t0);
  engine.tick(t0 + 100);
  assert.equal(room.status, 'active');
  return room;
}

describe('Hybrid Wi-Fi Aware + Wi-Fi Direct + BLE proximity fusion', () => {
  let db;
  let engine;

  before(() => {
    db = new HotPotatoDb(':memory:');
    engine = new GameEngine(db, {
      countdownMs: 50,
      countdownGoDelayMs: 0,
      proximityRssiThreshold: -55,
      proximityHysteresisDb: 8,
      proximityCooldownMs: 3000,
      proximityConsecutiveHits: 2,
      proximityReportMaxAgeMs: 1500,
      wifiAwareMaxDistanceMm: 600,
      wifiAwareHysteresisMm: 350,
      wifiHybridConfirmMs: 2500,
      wifiHybridRssiBonusDb: 4,
    });
    for (const u of ['a', 'b', 'c', 'd']) {
      db.db.prepare(
        `INSERT INTO users (id, username, display_name, password_hash, password_salt, avatar_color, created_at, updated_at)
         VALUES (?, ?, ?, 'h', 's', '#76e9c1', 0, 0)`,
      ).run(u, u, u.toUpperCase());
    }
  });

  after(() => {
    db.close();
  });

  it('Wi-Fi Aware hardware ranging triggers instant 1-hit transfer and selects the closest specific peer', () => {
    const users = [makeUser('a', 'A'), makeUser('b', 'B'), makeUser('c', 'C')];
    const t0 = 1_000_000;
    const room = setupActiveRoom(engine, 'classic', users, t0);
    const m = room.match;
    m.holders = ['a'];
    const tagB = m.bleTagByUser.get('b');
    const tagC = m.bleTagByUser.get('c');

    // Out-of-range Wi-Fi Aware reading (1200 mm > 600 mm) must NOT transfer.
    const far = engine.reportProximity(
      room.code,
      'a',
      [{ tag: tagB, source: 'wifi_aware', distanceMm: 1200, rssi: -68 }],
      t0 + 200,
    );
    assert.equal(far.transferred, false);
    assert.deepEqual(m.holders, ['a']);

    // Both B (520 mm) and C (280 mm) are within range simultaneously: closest (C) MUST win in 1 hit!
    const hit = engine.reportProximity(
      room.code,
      'a',
      [
        { tag: tagB, source: 'wifi_aware', distanceMm: 520, rssi: -50 },
        { tag: tagC, source: 'wifi_aware', distanceMm: 280, rssi: -56 },
      ],
      t0 + 300,
    );
    assert.equal(hit.transferred, true);
    assert.deepEqual(m.holders, ['c']);
    assert.equal(m.passed.via, 'wifi_aware');
  });

  it('Wi-Fi Direct + BLE hybrid confirmation triggers instant 1-hit transfer (faster than 2-hit BLE alone)', () => {
    const users = [makeUser('a', 'A'), makeUser('b', 'B'), makeUser('c', 'C')];
    const t0 = 2_000_000;
    const room = setupActiveRoom(engine, 'classic', users, t0);
    const m = room.match;
    m.holders = ['a'];
    const tagB = m.bleTagByUser.get('b');

    // Step 1: Silent Wi-Fi Direct DNS-SD confirms B is present (no transfer by itself).
    const direct = engine.reportProximity(
      room.code,
      'a',
      [{ tag: tagB, source: 'wifi_direct' }],
      t0 + 200,
    );
    assert.equal(direct.transferred, false);

    // Step 2: Single BLE reading at -58 dBm (within threshold -55 - 4 bonus = -59 dBm) fires immediately!
    const hybrid = engine.reportProximity(
      room.code,
      'a',
      [{ tag: tagB, source: 'ble', rssi: -58 }],
      t0 + 300,
    );
    assert.equal(hybrid.transferred, true);
    assert.deepEqual(m.holders, ['b']);
    assert.equal(m.passed.via, 'wifi_hybrid');
  });

  it('Wi-Fi Aware Situation B: two distinct Double Bomb holders trigger battle instantly without normal transfer', () => {
    const users = [makeUser('a', 'A'), makeUser('b', 'B'), makeUser('c', 'C')];
    const t0 = 3_000_000;
    const room = setupActiveRoom(engine, 'double', users, t0);
    const m = room.match;
    m.holders = ['a', 'b'];
    const tagB = m.bleTagByUser.get('b');

    const res = engine.reportProximity(
      room.code,
      'a',
      [{ tag: tagB, source: 'wifi_aware', distanceMm: 410 }],
      t0 + 200,
    );
    assert.equal(res.transferred, false);
    assert.equal(res.battleTriggered, true);
    assert.deepEqual(m.holders, ['a', 'b']);
    assert.equal(room.challenge.status, 'active');
  });

  it('Wi-Fi Aware hysteresis blocks repeat transfer while still close until devices separate beyond exit distance', () => {
    const users = [makeUser('a', 'A'), makeUser('b', 'B')];
    const t0 = 4_000_000;
    const room = setupActiveRoom(engine, 'classic', users, t0);
    const m = room.match;
    m.holders = ['a'];
    const tagA = m.bleTagByUser.get('a');
    const tagB = m.bleTagByUser.get('b');

    // Transfer A -> B via Wi-Fi Aware.
    const t1 = engine.reportProximity(
      room.code,
      'a',
      [{ tag: tagB, source: 'wifi_aware', distanceMm: 350 }],
      t0 + 200,
    );
    assert.equal(t1.transferred, true);
    assert.deepEqual(m.holders, ['b']);

    // Even after cooldown expires, staying at 800 mm (<= 600 + 350 = 950 mm exit) must NOT repeat!
    const stillClose = engine.reportProximity(
      room.code,
      'b',
      [{ tag: tagA, source: 'wifi_aware', distanceMm: 800 }],
      t0 + 4000,
    );
    assert.equal(stillClose.transferred, false);

    // Separate to 1400 mm (> 950 mm exit) to release encounter.
    engine.reportProximity(
      room.code,
      'b',
      [{ tag: tagA, source: 'wifi_aware', distanceMm: 1400 }],
      t0 + 4200,
    );

    // Re-approach to 300 mm -> transfers B -> A cleanly!
    const rePass = engine.reportProximity(
      room.code,
      'b',
      [{ tag: tagA, source: 'wifi_aware', distanceMm: 300 }],
      t0 + 4400,
    );
    assert.equal(rePass.transferred, true);
    assert.deepEqual(m.holders, ['a']);
  });
});
