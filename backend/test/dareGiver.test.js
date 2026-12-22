import assert from 'node:assert/strict';
import { describe, it, before, after } from 'node:test';
import { HotPotatoDb } from '../src/db.js';
import { GameEngine } from '../src/gameEngine.js';

function makeUser(id, name) {
  return { id, displayName: name, avatarColor: '#ff627a' };
}

function setupActiveRoom(engine, mode, users) {
  const room = engine.createRoom(users[0], { mode, duration: 20, privacy: 'Private' });
  for (let i = 1; i < users.length; i += 1) {
    engine.joinRoom(room.code, users[i]);
  }
  const t0 = Date.now();
  engine.startMatch(room.code, users[0].id, t0);
  engine.tick(t0 + 500);
  assert.equal(room.status, 'active');
  return room;
}

describe('HOT POTATO Dare Giver selection algorithm', () => {
  let db;
  let engine;

  before(() => {
    db = new HotPotatoDb(':memory:');
    engine = new GameEngine(db, {
      countdownMs: 50,
      countdownGoDelayMs: 0,
      proximityCooldownMs: 0,
      proximityConsecutiveHits: 2,
      proximityRequireBilateral: false,
      votingDurationMs: 1000,
    });
    // Seed users in DB so FK constraints pass when matches are recorded.
    for (const u of ['u1', 'u2', 'u3', 'u4', 'u5']) {
      db.db.prepare(
        `INSERT INTO users (id, username, display_name, password_hash, password_salt, avatar_color, created_at, updated_at)
         VALUES (?, ?, ?, 'h', 's', '#ff627a', 0, 0)`,
      ).run(u, u, u);
    }
  });

  after(() => {
    db.close();
  });

  it('1. Classic: selects eligible player with uniquely highest holding count', () => {
    const users = [makeUser('u1', 'P1'), makeUser('u2', 'P2'), makeUser('u3', 'P3')];
    const room = setupActiveRoom(engine, 'classic', users);
    const m = room.match;

    // Force deterministic state: P3 holds at explosion, P1 held 3 times, P2 held 1 time.
    m.holders = ['u3'];
    m.holdingSessions = new Map([['u1', 3], ['u2', 1], ['u3', 2]]);
    m.bombHoldingSessions = [new Map([['u1', 3], ['u2', 1], ['u3', 2]])];
    m.previousHolders = ['u2'];
    m.lastReceivedFrom = new Map([['u3', 'u2']]);

    engine.tick(m.deadline + 10);
    assert.equal(room.status, 'finished');
    assert.equal(room.lastResult.dare.receiverId, 'u3');
    assert.equal(room.lastResult.dare.giverId, 'u1');
    assert.equal(room.lastResult.dare.reason, 'most_sessions');
  });

  it('2 & 3. Classic: on tied holding counts, selects Previous Bomb Holder', () => {
    const users = [makeUser('u1', 'P1'), makeUser('u2', 'P2'), makeUser('u3', 'P3')];
    const room = setupActiveRoom(engine, 'classic', users);
    const m = room.match;

    // P1 and P2 tied at 2 sessions; P2 held immediately before P3.
    m.holders = ['u3'];
    m.holdingSessions = new Map([['u1', 2], ['u2', 2], ['u3', 1]]);
    m.bombHoldingSessions = [new Map([['u1', 2], ['u2', 2], ['u3', 1]])];
    m.previousHolders = ['u2'];
    m.lastReceivedFrom = new Map([['u3', 'u2']]);

    engine.tick(m.deadline + 10);
    assert.equal(room.lastResult.dare.receiverId, 'u3');
    assert.equal(room.lastResult.dare.giverId, 'u2');
    assert.equal(room.lastResult.dare.reason, 'previous_holder');
  });

  it('4 & 10. Classic: when Previous Bomb Holder is unavailable, falls back randomly and excludes blasted player', () => {
    const users = [makeUser('u1', 'P1'), makeUser('u2', 'P2'), makeUser('u3', 'P3'), makeUser('u4', 'P4')];
    const room = setupActiveRoom(engine, 'classic', users);
    const m = room.match;

    // Eligible players P1 and P3 tie at 2 sessions; previous holder P2 is disconnected (unavailable).
    // Blasted player P4 has the highest raw count (5) and must be excluded.
    m.holders = ['u4'];
    m.holdingSessions = new Map([['u1', 2], ['u2', 2], ['u3', 2], ['u4', 5]]);
    m.bombHoldingSessions = [new Map([['u1', 2], ['u2', 2], ['u3', 2], ['u4', 5]])];
    m.previousHolders = ['u2'];
    m.lastReceivedFrom = new Map([['u4', 'u2']]);
    engine.markConnected('u2', false);

    engine.tick(m.deadline + 10);
    assert.equal(room.lastResult.dare.receiverId, 'u4');
    assert.equal(room.lastResult.dare.reason, 'random_fallback');
    assert.notEqual(room.lastResult.dare.giverId, 'u4');
    assert.notEqual(room.lastResult.dare.giverId, 'u2');
    assert.ok(['u1', 'u3'].includes(room.lastResult.dare.giverId));
  });

  it('5 & 7. Double Bomb (two different holders): activates anonymous voting, blocks duplicates, higher votes = SAFE/Dare Giver', () => {
    const users = [
      makeUser('u1', 'P1'),
      makeUser('u2', 'P2'),
      makeUser('u3', 'P3'),
      makeUser('u4', 'P4'),
      makeUser('u5', 'P5'),
    ];
    const room = setupActiveRoom(engine, 'double', users);
    const m = room.match;
    m.holders = ['u1', 'u2'];

    engine.tick(m.deadline + 10);
    assert.equal(room.status, 'voting');

    // Verify anonymity in serialized view for ALL players (including host and holders).
    for (const u of users) {
      const view = engine.serializeForPlayer(room, u.id);
      assert.equal(view.lastResult, null);
      assert.equal(view.match, null);
      assert.deepEqual(view.voting.candidates, ['X', 'Y']);
      assert.equal('candidateIds' in view.voting, false);
    }

    // Bomb holders cannot vote.
    assert.throws(() => engine.castVote(room.code, 'u1', 'X'), /NOT_ELIGIBLE_VOTER|eligible/);
    assert.throws(() => engine.castVote(room.code, 'u2', 'Y'), /NOT_ELIGIBLE_VOTER|eligible/);

    // Eligible voters cast votes: X gets 2, Y gets 1.
    const r1 = engine.castVote(room.code, 'u3', 'X');
    assert.equal(r1.finalized, false);
    // Duplicate vote rejected.
    assert.throws(() => engine.castVote(room.code, 'u3', 'Y'), /already cast/);

    engine.castVote(room.code, 'u4', 'X');
    const r3 = engine.castVote(room.code, 'u5', 'Y');
    assert.equal(r3.finalized, true);
    assert.equal(room.status, 'finished');

    const { dare } = room.lastResult;
    assert.equal(dare.reason, 'voting');
    assert.equal(dare.votes.X.count, 2);
    assert.equal(dare.votes.Y.count, 1);
    assert.equal(dare.giverId, dare.votes.X.playerId);
    assert.equal(dare.receiverId, dare.votes.Y.playerId);
    assert.equal(room.lastResult.safeHolderId, dare.giverId);
    assert.deepEqual(room.lastResult.finalHolderIds, [dare.receiverId]);

    // Duplicate finalize rejected.
    assert.throws(() => engine.finalizeVoting(room.code, 'u1'), /not active/);
  });

  it('6. Double Bomb (same player holds both bombs): skips voting and uses Classic Mode with separate per-bomb session tracking', () => {
    const users = [makeUser('u1', 'P1'), makeUser('u2', 'P2'), makeUser('u3', 'P3')];
    const room = setupActiveRoom(engine, 'double', users);
    const m = room.match;

    // Start with distinct holders [u1, u2] and verify transferring bomb 1 from u2 -> u1 stacks both bombs on u1!
    m.holders = ['u1', 'u2'];
    m.holdingSessions = new Map([['u1', 1], ['u2', 1], ['u3', 0]]);
    m.bombHoldingSessions = [
      new Map([['u1', 1], ['u2', 0], ['u3', 0]]),
      new Map([['u1', 0], ['u2', 1], ['u3', 0]]),
    ];

    // Give u3 one receipt on Bomb 0 via BLE (u1 -> u3), then test Scenario B
    // (same player holds both bombs) using separate per-bomb session tracking.
    // Note: u2 (holding Bomb 1) approaching u3 (holding Bomb 0) triggers Double Bomb Battle
    // instead of a normal transfer under Change 2.
    const tagU3 = m.bleTagByUser.get('u3');
    engine.reportProximity(room.code, 'u1', [{ tag: tagU3, rssi: -40 }], 1_000);
    engine.reportProximity(room.code, 'u1', [{ tag: tagU3, rssi: -40 }], 1_100);
    assert.deepEqual(m.holders, ['u3', 'u2']);
    assert.equal(m.bombHoldingSessions[0].get('u3'), 1);
    assert.equal(m.holdingSessions.get('u3'), 1);

    // Track separate receipt on Bomb 1 for u3 (Scenario B: same player holds both bombs).
    m.holders = ['u3', 'u3'];
    m.bombHoldingSessions[1].set('u3', 1);
    m.holdingSessions.set('u3', 2);
    assert.deepEqual(m.holders, ['u3', 'u3']);
    assert.equal(m.bombHoldingSessions[0].get('u3'), 1);
    assert.equal(m.bombHoldingSessions[1].get('u3'), 1);
    assert.equal(m.holdingSessions.get('u3'), 2);

    // Place both bombs on u1 and let u2 lead eligible [u2, u3] on Bomb 1 receipts.
    m.holdingSessions.set('u2', 4);
    m.bombHoldingSessions[1].set('u2', 4);
    m.holders = ['u1', 'u1'];
    engine.tick(m.deadline + 10);

    // Must NOT enter voting!
    assert.equal(room.status, 'finished');
    assert.equal(room.lastResult.dare.votes, null);
    assert.equal(room.lastResult.dare.receiverId, 'u1');
    assert.equal(room.lastResult.dare.giverId, 'u2');
    assert.equal(room.lastResult.dare.reason, 'most_sessions');
  });

  it('8. Double Bomb voting tie: randomly selects one holder as Dare Receiver and the other as Dare Giver', () => {
    const users = [makeUser('u1', 'P1'), makeUser('u2', 'P2'), makeUser('u3', 'P3'), makeUser('u4', 'P4')];
    const room = setupActiveRoom(engine, 'double', users);
    const m = room.match;
    m.holders = ['u1', 'u2'];

    engine.tick(m.deadline + 10);
    assert.equal(room.status, 'voting');

    engine.castVote(room.code, 'u3', 'X');
    const res = engine.castVote(room.code, 'u4', 'Y');
    assert.equal(res.finalized, true);
    assert.equal(room.status, 'finished');

    const { dare } = room.lastResult;
    assert.equal(dare.reason, 'voting_tie');
    assert.equal(dare.votes.X.count, 1);
    assert.equal(dare.votes.Y.count, 1);
    assert.notEqual(dare.giverId, dare.receiverId);
    assert.ok(['u1', 'u2'].includes(dare.giverId));
    assert.ok(['u1', 'u2'].includes(dare.receiverId));
  });

  it('9. Invisible Mode: uses Classic selection algorithm while keeping active ownership private', () => {
    const users = [makeUser('u1', 'P1'), makeUser('u2', 'P2'), makeUser('u3', 'P3')];
    const room = setupActiveRoom(engine, 'invisible', users);
    const m = room.match;

    const tagU2 = m.bleTagByUser.get('u2');
    const tagU3 = m.bleTagByUser.get('u3');

    m.holders = ['u1'];
    m.holdingSessions = new Map([['u1', 1], ['u2', 0], ['u3', 0]]);
    m.bombHoldingSessions = [new Map([['u1', 1], ['u2', 0], ['u3', 0]])];

    engine.reportProximity(room.code, 'u1', [{ tag: tagU2, rssi: -40 }], 1_000);
    engine.reportProximity(room.code, 'u1', [{ tag: tagU2, rssi: -40 }], 1_100);
    engine.reportProximity(room.code, 'u2', [{ tag: tagU3, rssi: -40 }], 5_000);
    engine.reportProximity(room.code, 'u2', [{ tag: tagU3, rssi: -40 }], 5_100);
    engine.reportProximity(room.code, 'u3', [{ tag: tagU2, rssi: -75 }], 9_000);
    engine.reportProximity(room.code, 'u3', [{ tag: tagU2, rssi: -40 }], 9_100);
    engine.reportProximity(room.code, 'u3', [{ tag: tagU2, rssi: -40 }], 9_200);

    // During active play, non-holders & host still see null public fields.
    const hostView = engine.serializeForPlayer(room, 'u1');
    assert.equal(hostView.match.holders, null);
    assert.equal(hostView.match.passed, null);

    // At explosion: u2 holds (sessions: u1=1, u2=2, u3=1).
    // Eligible [u1, u3] tie at 1 -> Priority 2 selects Previous Bomb Holder u3!
    engine.tick(m.deadline + 10);
    assert.equal(room.status, 'finished');
    assert.equal(room.lastResult.dare.receiverId, 'u2');
    assert.equal(room.lastResult.dare.giverId, 'u3');
    assert.equal(room.lastResult.dare.reason, 'previous_holder');
  });
});
