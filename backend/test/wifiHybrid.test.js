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
      proximityRssiThreshold: -56,
      proximityHysteresisDb: 10,
      proximityCooldownMs: 3000,
      proximityConsecutiveHits: 2,
      proximityPeerMarginDb: 4,
      proximityRequireBilateral: true,
      proximityReportMaxAgeMs: 1200,
      wifiAwareMaxDistanceMm: 250,
      wifiAwareHysteresisMm: 250,
      wifiAwareBleGuardRssi: -68,
      wifiHybridConfirmMs: 2500,
      wifiHybridRssiBonusDb: 0,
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

  it('Wi-Fi Aware hardware ranging triggers instant 1-hit transfer only when tightly within 250mm and not contradicted by weak BLE', () => {
    const users = [makeUser('a', 'A'), makeUser('b', 'B'), makeUser('c', 'C')];
    const t0 = 1_000_000;
    const room = setupActiveRoom(engine, 'classic', users, t0);
    const m = room.match;
    m.holders = ['a'];
    const tagB = m.bleTagByUser.get('b');
    const tagC = m.bleTagByUser.get('c');

    // Out-of-range Wi-Fi Aware reading (400 mm > 250 mm) must NOT transfer.
    const far = engine.reportProximity(
      room.code,
      'a',
      [{ tag: tagB, source: 'wifi_aware', distanceMm: 400, rssi: -52 }],
      t0 + 200,
    );
    assert.equal(far.transferred, false);

    // Noisy Wi-Fi Aware spike (180 mm) contradicted by weak BLE (-78 dBm < -68 guard) MUST BE BLOCKED!
    const guarded = engine.reportProximity(
      room.code,
      'a',
      [{ tag: tagB, source: 'wifi_aware', distanceMm: 180, rssi: -78 }],
      t0 + 250,
    );
    assert.equal(guarded.transferred, false);
    assert.deepEqual(m.holders, ['a']);

    // Both B (220 mm) and C (120 mm) tightly in range with valid BLE: closest (C) wins!
    const hit = engine.reportProximity(
      room.code,
      'a',
      [
        { tag: tagB, source: 'wifi_aware', distanceMm: 220, rssi: -50 },
        { tag: tagC, source: 'wifi_aware', distanceMm: 120, rssi: -48 },
      ],
      t0 + 300,
    );
    assert.equal(hit.transferred, true);
    assert.deepEqual(m.holders, ['c']);
    assert.equal(m.passed.via, 'wifi_aware');
  });

  it('Wi-Fi Direct NEVER loosens BLE threshold; bilateral BLE agreement is strictly required to stop random spikes', () => {
    const users = [makeUser('a', 'A'), makeUser('b', 'B'), makeUser('c', 'C')];
    const t0 = 2_000_000;
    const room = setupActiveRoom(engine, 'classic', users, t0);
    const m = room.match;
    m.holders = ['a'];
    const tagA = m.bleTagByUser.get('a');
    const tagB = m.bleTagByUser.get('b');
    const tagC = m.bleTagByUser.get('c');

    // Wi-Fi Direct confirms B is in the same room.
    engine.reportProximity(room.code, 'a', [{ tag: tagB, source: 'wifi_direct' }], t0 + 100);

    // One-way BLE reading at -58 dBm (previously triggered via Wi-Fi Direct bonus) MUST NOT transfer!
    const loose = engine.reportProximity(
      room.code,
      'a',
      [{ tag: tagB, source: 'ble', rssi: -58 }],
      t0 + 150,
    );
    assert.equal(loose.transferred, false);

    // Strong one-way spike (-40 dBm from A only, B has NOT reported A) MUST NOT transfer!
    const oneWay1 = engine.reportProximity(room.code, 'a', [{ tag: tagB, source: 'ble', rssi: -40 }], t0 + 200);
    const oneWay2 = engine.reportProximity(room.code, 'a', [{ tag: tagB, source: 'ble', rssi: -40 }], t0 + 250);
    assert.equal(oneWay1.transferred, false);
    assert.equal(oneWay2.transferred, false);
    assert.deepEqual(m.holders, ['a']);

    // Crowded ambiguity check: B (-44/-44) and C (-46/-46) are within 2 dB (< 4 dB margin) -> WAIT instead of picking randomly!
    engine.reportProximity(room.code, 'a', [{ tag: tagB, rssi: -44 }, { tag: tagC, rssi: -46 }], t0 + 300);
    engine.reportProximity(room.code, 'b', [{ tag: tagA, rssi: -44 }], t0 + 310);
    const ambiguous = engine.reportProximity(room.code, 'c', [{ tag: tagA, rssi: -46 }], t0 + 320);
    assert.equal(ambiguous.transferred, false);
    assert.deepEqual(m.holders, ['a']);

    // Now B clearly pulls closer (-42/-42 vs C -48/-48 = 6 dB margin >= 4 dB) -> 2 consecutive hits transfer specifically to B!
    const step1 = engine.reportProximity(room.code, 'a', [{ tag: tagB, rssi: -42 }, { tag: tagC, rssi: -48 }], t0 + 400);
    assert.equal(step1.transferred, false); // Hit 1 of 2
    const step2 = engine.reportProximity(room.code, 'b', [{ tag: tagA, rssi: -42 }], t0 + 410);
    assert.equal(step2.transferred, true); // Hit 2 of 2 -> transferred specifically to B!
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
      [{ tag: tagB, source: 'wifi_aware', distanceMm: 180, rssi: -50 }],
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
      [{ tag: tagB, source: 'wifi_aware', distanceMm: 180, rssi: -48 }],
      t0 + 200,
    );
    assert.equal(t1.transferred, true);
    assert.deepEqual(m.holders, ['b']);

    // Even after cooldown expires, staying at 420 mm (<= 250 + 250 = 500 mm exit) must NOT repeat!
    const stillClose = engine.reportProximity(
      room.code,
      'b',
      [{ tag: tagA, source: 'wifi_aware', distanceMm: 420, rssi: -58 }],
      t0 + 4000,
    );
    assert.equal(stillClose.transferred, false);

    // Separate to 900 mm (> 500 mm exit) to release encounter.
    engine.reportProximity(
      room.code,
      'b',
      [{ tag: tagA, source: 'wifi_aware', distanceMm: 900, rssi: -75 }],
      t0 + 4200,
    );

    // Re-approach to 150 mm -> transfers B -> A cleanly!
    const rePass = engine.reportProximity(
      room.code,
      'b',
      [{ tag: tagA, source: 'wifi_aware', distanceMm: 150, rssi: -46 }],
      t0 + 4400,
    );
    assert.equal(rePass.transferred, true);
    assert.deepEqual(m.holders, ['a']);
  });
});
