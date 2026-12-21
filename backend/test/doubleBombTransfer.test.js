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
      proximityRssiThreshold: -45,
      proximityCooldownMs: COOLDOWN_MS,
      proximityConsecutiveHits: 2,
      proximityReportMaxAgeMs: 2000,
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

  it('1-4. Player A taps Player B holding Bomb 2: one-way transfer, B holds both, A holds none, Bomb 2 never swaps', () => {
    const users = [makeUser('a', 'A'), makeUser('b', 'B'), makeUser('c', 'C')];
    const t0 = 1_000_000;
    const room = setupDoubleRoom(engine, users, t0);
    const m = room.match;
    const deadlineBefore = m.deadline;

    // Force A holds Bomb 1 (slot 0), B holds Bomb 2 (slot 1).
    m.holders = ['a', 'b'];
    const tagB = m.bleTagByUser.get('b');
    const tagA = m.bleTagByUser.get('a');

    // A taps B first.
    const r1 = engine.reportProximity(room.code, 'a', [{ tag: tagB, source: 'nfc' }], t0 + 200);
    assert.equal(r1.transferred, true);
    assert.deepEqual(m.holders, ['b', 'b']); // B holds both bombs; A holds none!
    assert.equal(m.deadline, deadlineBefore); // Explosion timer untouched!

    // Conflicting reverse tap from B -> A right after must NOT swap or reverse Bomb 2.
    const r2 = engine.reportProximity(room.code, 'b', [{ tag: tagA, source: 'nfc' }], t0 + 220);
    assert.equal(r2.transferred, false);
    assert.deepEqual(m.holders, ['b', 'b']);
    assert.equal(m.deadline, deadlineBefore);
  });

  it('5. Cooldown prevents immediate retransmission of transferred Bomb 1 to ANY player', () => {
    const users = [makeUser('a', 'A'), makeUser('b', 'B'), makeUser('c', 'C'), makeUser('d', 'D')];
    const t0 = 2_000_000;
    const room = setupDoubleRoom(engine, users, t0);
    const m = room.match;
    m.holders = ['a', 'c']; // Bomb 1 on A, Bomb 2 on C; D holds no bomb.
    const tagB = m.bleTagByUser.get('b');
    const tagD = m.bleTagByUser.get('d');

    // A transfers Bomb 1 -> B at t0 + 200.
    const r1 = engine.reportProximity(room.code, 'a', [{ tag: tagB, source: 'nfc' }], t0 + 200);
    assert.equal(r1.transferred, true);
    assert.deepEqual(m.holders, ['b', 'c']);

    // B immediately tries to retransmit Bomb 1 to free player D (NOT A!) via NFC during cooldown -> BLOCKED!
    const r2 = engine.reportProximity(room.code, 'b', [{ tag: tagD, source: 'nfc' }], t0 + 500);
    assert.equal(r2.transferred, false);
    assert.deepEqual(m.holders, ['b', 'c']);

    // Same block applies to BLE readings of Bomb 1 to free player D during cooldown.
    engine.reportProximity(room.code, 'b', [{ tag: tagD, rssi: -40 }], t0 + 600);
    const r3 = engine.reportProximity(room.code, 'b', [{ tag: tagD, rssi: -39 }], t0 + 700);
    assert.equal(r3.transferred, false);
    assert.deepEqual(m.holders, ['b', 'c']);
  });

  it('6. Other eligible bomb transfer (Bomb 2) continues working independently during Bomb 1 cooldown', () => {
    const users = [makeUser('a', 'A'), makeUser('b', 'B'), makeUser('c', 'C'), makeUser('d', 'D')];
    const t0 = 3_000_000;
    const room = setupDoubleRoom(engine, users, t0);
    const m = room.match;
    m.holders = ['a', 'b'];
    const tagB = m.bleTagByUser.get('b');
    const tagC = m.bleTagByUser.get('c');
    const deadlineBefore = m.deadline;

    // A taps B -> Bomb 1 transfers A -> B (now holders = [B, B], Bomb 1 on cooldown, Bomb 2 still ready!).
    const r1 = engine.reportProximity(room.code, 'a', [{ tag: tagB, source: 'nfc' }], t0 + 200);
    assert.equal(r1.transferred, true);
    assert.deepEqual(m.holders, ['b', 'b']);
    assert.equal(engine.serializeForPlayer(room, 'b', t0 + 250).match.ble.cooldownUntil, null);

    // During Bomb 1's cooldown, B taps C -> Bomb 1 stays on B, eligible Bomb 2 transfers B -> C!
    const r2 = engine.reportProximity(room.code, 'b', [{ tag: tagC, source: 'nfc' }], t0 + 400);
    assert.equal(r2.transferred, true);
    assert.deepEqual(m.holders, ['b', 'c']);
    assert.equal(m.deadline, deadlineBefore);

    // Now B only holds Bomb 1 (still on cooldown), so B's cooldownUntil is active.
    const viewB = engine.serializeForPlayer(room, 'b', t0 + 450);
    assert.ok(viewB.match.ble.cooldownUntil > t0 + 450);
  });

  it('7. Transferred bomb becomes eligible for transfer again once cooldown expires', () => {
    const users = [makeUser('a', 'A'), makeUser('b', 'B'), makeUser('c', 'C')];
    const t0 = 4_000_000;
    const room = setupDoubleRoom(engine, users, t0);
    const m = room.match;
    m.holders = ['a', 'c'];
    const tagB = m.bleTagByUser.get('b');
    const tagA = m.bleTagByUser.get('a');
    const deadlineBefore = m.deadline;

    // A transfers Bomb 1 -> B at t0 + 200 (cooldown expires at t0 + 3200).
    assert.equal(
      engine.reportProximity(room.code, 'a', [{ tag: tagB, source: 'nfc' }], t0 + 200).transferred,
      true,
    );
    assert.deepEqual(m.holders, ['b', 'c']);

    // Just before cooldown expires -> blocked.
    assert.equal(
      engine.reportProximity(room.code, 'b', [{ tag: tagA, source: 'nfc' }], t0 + 200 + COOLDOWN_MS - 1).transferred,
      false,
    );

    // At exact expiry -> allowed again!
    assert.equal(
      engine.reportProximity(room.code, 'b', [{ tag: tagA, source: 'nfc' }], t0 + 200 + COOLDOWN_MS).transferred,
      true,
    );
    assert.deepEqual(m.holders, ['a', 'c']);
    assert.equal(m.deadline, deadlineBefore);
  });

  it('8 & 9. Simultaneous NFC/BLE requests obey first-tap priority without duplication/reversal and keep all players consistent', () => {
    const users = [makeUser('a', 'A'), makeUser('b', 'B'), makeUser('c', 'C')];
    const t0 = 5_000_000;
    const room = setupDoubleRoom(engine, users, t0);
    const m = room.match;
    m.holders = ['a', 'b'];
    const tagA = m.bleTagByUser.get('a');
    const tagB = m.bleTagByUser.get('b');

    // Duplicate NFC readings in the same batch + simultaneous reverse tap from B.
    const rBatch = engine.reportProximity(
      room.code,
      'a',
      [
        { tag: tagB, source: 'nfc' },
        { tag: tagB, source: 'nfc' },
      ],
      t0 + 200,
    );
    const rReverse = engine.reportProximity(
      room.code,
      'b',
      [{ tag: tagA, source: 'nfc' }],
      t0 + 200,
    );

    // BLE simultaneous strong readings right after.
    engine.reportProximity(room.code, 'a', [{ tag: tagB, rssi: -38 }], t0 + 210);
    engine.reportProximity(room.code, 'b', [{ tag: tagA, rssi: -38 }], t0 + 210);
    const rBle = engine.reportProximity(room.code, 'b', [{ tag: tagA, rssi: -38 }], t0 + 220);

    assert.equal(rBatch.transferred, true);
    assert.equal(rReverse.transferred, false);
    assert.equal(rBle.transferred, false);
    assert.deepEqual(m.holders, ['b', 'b']);

    // Every connected player sees identical bomb ownership.
    for (const u of users) {
      const view = engine.serializeForPlayer(room, u.id, t0 + 250);
      assert.deepEqual(view.match.holders, ['b', 'b']);
    }
    assert.equal(engine.serializeForPlayer(room, 'a', t0 + 250).match.youHoldBomb, false);
    assert.equal(engine.serializeForPlayer(room, 'b', t0 + 250).match.youHoldBomb, true);
    assert.equal(engine.serializeForPlayer(room, 'c', t0 + 250).match.youHoldBomb, false);

    // Also verify simultaneous BLE-only collision: A holds 0, B holds 1, both hit threshold together.
    const room2 = setupDoubleRoom(engine, users, t0 + 10_000);
    const m2 = room2.match;
    m2.holders = ['a', 'b'];
    const tagA2 = m2.bleTagByUser.get('a');
    const tagB2 = m2.bleTagByUser.get('b');
    engine.reportProximity(room2.code, 'a', [{ tag: tagB2, rssi: -40 }], t0 + 10_200);
    engine.reportProximity(room2.code, 'b', [{ tag: tagA2, rssi: -40 }], t0 + 10_210);
    assert.deepEqual(m2.holders, ['b', 'b']); // One-way only — NO swap!
  });
});
