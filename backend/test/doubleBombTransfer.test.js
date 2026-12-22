import assert from 'node:assert/strict';
import { describe, it, before, after } from 'node:test';
import { HotPotatoDb } from '../src/db.js';
import { GameEngine } from '../src/gameEngine.js';

function makeUser(id, name) {
  return { id, displayName: name, avatarColor: '#ff627a' };
}

function setupDoubleRoom(engine, users, t0) {
  const room = engine.createRoom(users[0], { mode: 'double', duration: 60, privacy: 'Private' }, {}, t0);
  for (let i = 1; i < users.length; i += 1) {
    engine.joinRoom(room.code, users[i], { now: t0 });
  }
  engine.startMatch(room.code, users[0].id, t0);
  engine.tick(t0 + 100);
  assert.equal(room.status, 'active');
  return room;
}

describe('Double Bomb one-way transfer with independent per-bomb cooldown', () => {
  let db;
  let engine;

  const COOLDOWN_MS = 3000;

  before(() => {
    db = new HotPotatoDb(':memory:');
    engine = new GameEngine(db, {
      countdownMs: 50,
      countdownGoDelayMs: 0,
      proximityRssiThreshold: -55,
      proximityHysteresisDb: 8,
      proximityCooldownMs: COOLDOWN_MS,
      proximityConsecutiveHits: 2,
      proximityRequireBilateral: false,
      proximityReportMaxAgeMs: 1500,
    });
    for (const u of ['a', 'b', 'c', 'd']) {
      db.db.prepare(
        `INSERT INTO users (id, username, display_name, password_hash, password_salt, avatar_color, created_at, updated_at)
         VALUES (?, ?, ?, 'h', 's', '#ff627a', 0, 0)`,
      ).run(u, u, u.toUpperCase());
    }
  });

  after(() => {
    db.close();
  });

  it('1-2. Situation B: Two different bomb holders approaching trigger Double Bomb Battle (NO normal transfer, bombs locked)', () => {
    const users = [makeUser('a', 'A'), makeUser('b', 'B'), makeUser('c', 'C')];
    const t0 = 1_000_000;
    const room = setupDoubleRoom(engine, users, t0);
    const m = room.match;
    const deadlineBefore = m.deadline;

    // Force A holds Bomb 1 (slot 0), B holds Bomb 2 (slot 1).
    m.holders = ['a', 'b'];
    const tagA = m.bleTagByUser.get('a');
    const tagB = m.bleTagByUser.get('b');
    const tagC = m.bleTagByUser.get('c');

    // First hit starts battle streak without transferring or starting battle yet.
    const r1 = engine.reportProximity(room.code, 'a', [{ tag: tagB, rssi: -45 }], t0 + 200);
    assert.equal(r1.transferred, false);
    assert.equal(r1.battleTriggered, false);
    assert.deepEqual(m.holders, ['a', 'b']);

    // Second consecutive hit triggers Double Bomb Battle instead of normal bomb transfer!
    const r2 = engine.reportProximity(room.code, 'b', [{ tag: tagA, rssi: -44 }], t0 + 300);
    assert.equal(r2.transferred, false);
    assert.equal(r2.battleTriggered, true);
    assert.deepEqual(m.holders, ['a', 'b']); // Ownership unchanged!
    assert.ok(room.challenge && room.challenge.status === 'active');
    assert.deepEqual(room.challenge.playerIds, ['a', 'b']);
    assert.equal(m.deadline, deadlineBefore);

    // Repeated BLE events during active battle must NOT transfer bombs or create duplicate battles.
    const battleId = room.challenge.id;
    engine.reportProximity(room.code, 'a', [{ tag: tagB, rssi: -40 }, { tag: tagC, rssi: -40 }], t0 + 350);
    const r3 = engine.reportProximity(room.code, 'a', [{ tag: tagB, rssi: -40 }, { tag: tagC, rssi: -40 }], t0 + 400);
    assert.equal(r3.transferred, false);
    assert.equal(r3.battleTriggered, false);
    assert.equal(room.challenge.id, battleId);
    assert.deepEqual(m.holders, ['a', 'b']);
  });

  it('3. NFC reports are ignored — transfer is strictly BLE-only automatic', () => {
    const users = [makeUser('a', 'A'), makeUser('b', 'B'), makeUser('c', 'C')];
    const t0 = 1_500_000;
    const room = setupDoubleRoom(engine, users, t0);
    const m = room.match;
    m.holders = ['a', 'c'];
    const tagB = m.bleTagByUser.get('b');

    const r = engine.reportProximity(room.code, 'a', [{ tag: tagB, source: 'nfc' }], t0 + 200);
    assert.equal(r.transferred, false);
    assert.equal(r.battleTriggered, false);
    assert.deepEqual(m.holders, ['a', 'c']);
  });

  it('4. Situation A & Cooldown: One-way BLE transfer blocks immediate retransmission of Bomb 1 to ANY player', () => {
    const users = [makeUser('a', 'A'), makeUser('b', 'B'), makeUser('c', 'C'), makeUser('d', 'D')];
    const t0 = 2_000_000;
    const room = setupDoubleRoom(engine, users, t0);
    const m = room.match;
    m.holders = ['a', 'c']; // Bomb 1 on A, Bomb 2 on C; B and D hold no bomb.
    const tagB = m.bleTagByUser.get('b');
    const tagD = m.bleTagByUser.get('d');

    // A approaches B via BLE (2 hits) -> Bomb 1 transfers A -> B.
    engine.reportProximity(room.code, 'a', [{ tag: tagB, rssi: -45 }], t0 + 200);
    const r1 = engine.reportProximity(room.code, 'a', [{ tag: tagB, rssi: -44 }], t0 + 300);
    assert.equal(r1.transferred, true);
    assert.deepEqual(m.holders, ['b', 'c']);

    // B immediately approaches free player D during Bomb 1 cooldown -> BLOCKED!
    engine.reportProximity(room.code, 'b', [{ tag: tagD, rssi: -40 }], t0 + 500);
    const r2 = engine.reportProximity(room.code, 'b', [{ tag: tagD, rssi: -39 }], t0 + 600);
    assert.equal(r2.transferred, false);
    assert.deepEqual(m.holders, ['b', 'c']);
  });

  it('5. Situation C: One player holding both bombs transfers one eligible bomb at a time with independent cooldown', () => {
    const users = [makeUser('a', 'A'), makeUser('b', 'B'), makeUser('c', 'C'), makeUser('d', 'D')];
    const t0 = 3_000_000;
    const room = setupDoubleRoom(engine, users, t0);
    const m = room.match;
    m.holders = ['b', 'b']; // Player B already holds both bombs.
    const tagC = m.bleTagByUser.get('c');
    const tagD = m.bleTagByUser.get('d');
    const deadlineBefore = m.deadline;

    // B approaches C -> Bomb 0 transfers B -> C (one-way, B keeps Bomb 1).
    engine.reportProximity(room.code, 'b', [{ tag: tagC, rssi: -42 }], t0 + 200);
    const r1 = engine.reportProximity(room.code, 'b', [{ tag: tagC, rssi: -40 }], t0 + 300);
    assert.equal(r1.transferred, true);
    assert.deepEqual(m.holders, ['c', 'b']);
    assert.equal(m.deadline, deadlineBefore);

    // During Bomb 0's cooldown, B's eligible Bomb 1 still transfers to free player D!
    engine.reportProximity(room.code, 'b', [{ tag: tagD, rssi: -42 }], t0 + 400);
    const r2 = engine.reportProximity(room.code, 'b', [{ tag: tagD, rssi: -41 }], t0 + 500);
    assert.equal(r2.transferred, true);
    assert.deepEqual(m.holders, ['c', 'd']);
    assert.equal(m.deadline, deadlineBefore);
  });

  it('6. Transferred bomb becomes eligible again after cooldown expiry AND separation', () => {
    const users = [makeUser('a', 'A'), makeUser('b', 'B'), makeUser('c', 'C')];
    const t0 = 4_000_000;
    const room = setupDoubleRoom(engine, users, t0);
    const m = room.match;
    m.holders = ['a', 'c'];
    const tagB = m.bleTagByUser.get('b');
    const tagA = m.bleTagByUser.get('a');
    const deadlineBefore = m.deadline;

    // A transfers Bomb 1 -> B at t0 + 300 (cooldown expires at t0 + 3300).
    engine.reportProximity(room.code, 'a', [{ tag: tagB, rssi: -44 }], t0 + 200);
    assert.equal(
      engine.reportProximity(room.code, 'a', [{ tag: tagB, rssi: -44 }], t0 + 300).transferred,
      true,
    );
    assert.deepEqual(m.holders, ['b', 'c']);

    // Staying close after cooldown must NOT repeat transfer until devices separate.
    engine.reportProximity(room.code, 'b', [{ tag: tagA, rssi: -44 }], t0 + 300 + COOLDOWN_MS + 100);
    const stillClose = engine.reportProximity(room.code, 'b', [{ tag: tagA, rssi: -44 }], t0 + 300 + COOLDOWN_MS + 200);
    assert.equal(stillClose.transferred, false);

    // Separate below exit threshold (-55 - 8 = -63 dBm) to release encounter.
    engine.reportProximity(room.code, 'b', [{ tag: tagA, rssi: -75 }], t0 + 300 + COOLDOWN_MS + 300);

    // Re-approach after separation -> transfer allowed again!
    engine.reportProximity(room.code, 'b', [{ tag: tagA, rssi: -44 }], t0 + 300 + COOLDOWN_MS + 400);
    const reTransfer = engine.reportProximity(room.code, 'b', [{ tag: tagA, rssi: -43 }], t0 + 300 + COOLDOWN_MS + 500);
    assert.equal(reTransfer.transferred, true);
    assert.deepEqual(m.holders, ['a', 'c']);
    assert.equal(m.deadline, deadlineBefore);
  });

  it('7. Consistent ownership across all clients after simultaneous BLE reports in Situation B', () => {
    const users = [makeUser('a', 'A'), makeUser('b', 'B'), makeUser('c', 'C')];
    const t0 = 5_000_000;
    const room = setupDoubleRoom(engine, users, t0);
    const m = room.match;
    m.holders = ['a', 'b'];
    const tagA = m.bleTagByUser.get('a');
    const tagB = m.bleTagByUser.get('b');

    // Simultaneous BLE readings between A and B trigger ONE battle and zero transfers.
    engine.reportProximity(room.code, 'a', [{ tag: tagB, rssi: -40 }], t0 + 200);
    const res = engine.reportProximity(room.code, 'b', [{ tag: tagA, rssi: -40 }], t0 + 210);
    assert.equal(res.battleTriggered, true);
    assert.equal(res.transferred, false);
    assert.deepEqual(m.holders, ['a', 'b']);

    for (const u of users) {
      const view = engine.serializeForPlayer(room, u.id, t0 + 250);
      assert.deepEqual(view.match.holders, ['a', 'b']);
      assert.equal(view.challenge.status, 'active');
    }
  });
});
