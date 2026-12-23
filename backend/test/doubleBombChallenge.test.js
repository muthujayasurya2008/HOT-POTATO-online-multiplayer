import assert from 'node:assert/strict';
import { describe, it, before, after } from 'node:test';
import { HotPotatoDb } from '../src/db.js';
import { GameEngine } from '../src/gameEngine.js';
import {
  CHALLENGE_TYPES,
  RAPID_TAP_TARGET,
  selectRandomChallengeType,
} from '../src/doubleBombChallenge.js';

function makeUser(id, name) {
  return { id, displayName: name, avatarColor: '#ff627a' };
}

function setupRoom(engine, mode, users, t0) {
  const room = engine.createRoom(users[0], { mode, duration: 60, privacy: 'Private' }, {}, t0);
  for (let i = 1; i < users.length; i += 1) {
    engine.joinRoom(room.code, users[i], { now: t0 });
  }
  engine.startMatch(room.code, users[0].id, t0);
  engine.tick(t0 + 100);
  return room;
}

describe('Double Bomb 4 Mini-Games & Universal BOMB_TRANSFER_SUCCESS', () => {
  let db;
  let engine;
  let events;

  before(() => {
    db = new HotPotatoDb(':memory:');
    engine = new GameEngine(db, {
      countdownMs: 50,
      countdownGoDelayMs: 0,
      proximityRssiThreshold: -45,
      proximityCooldownMs: 500,
      proximityConsecutiveHits: 2,
      proximityRequireBilateral: false,
      challengeResultTtlMs: 500,
    });
    events = [];
    engine.setEventListener((ev) => events.push(ev));

    for (const u of ['p1', 'p2', 'p3']) {
      db.db.prepare(
        `INSERT INTO users (id, username, display_name, password_hash, password_salt, avatar_color, created_at, updated_at)
         VALUES (?, ?, ?, 'h', 's', '#ff627a', 0, 0)`,
      ).run(u, u, u.toUpperCase());
    }
  });

  after(() => {
    db.close();
  });

  it('random challenge selection covers all 4 types and avoids repeating the previous challenge', () => {
    const seen = new Set();
    let prev = null;
    for (let i = 0; i < 80; i += 1) {
      const next = selectRandomChallengeType(prev);
      assert.ok(CHALLENGE_TYPES.includes(next));
      if (prev !== null) {
        assert.notEqual(next, prev, 'Should not repeat the exact same challenge back-to-back');
      }
      seen.add(next);
      prev = next;
    }
    assert.equal(seen.size, 4, `Expected all 4 challenge types to be selected, saw: ${[...seen]}`);
  });

  it('Challenge 1: Rapid Tap requires 15 valid taps and rejects non-participants / post-finish taps', () => {
    const users = [makeUser('p1', 'P1'), makeUser('p2', 'P2'), makeUser('p3', 'P3')];
    const room = setupRoom(engine, 'double', users, 1_000_000);
    const challenge = engine.startDoubleBombChallenge(room.code, 'p1', {
      playerIds: ['p1', 'p2'],
      forcedType: 'rapid_tap',
    });
    assert.equal(challenge.type, 'rapid_tap');
    assert.equal(challenge.publicData.targetTaps, RAPID_TAP_TARGET);

    // Non-participant rejected.
    assert.throws(
      () => engine.submitChallengeAction(room.code, 'p3', { kind: 'tap' }),
      /not competing/,
    );

    // P2 does 5 taps, P1 does 15 taps -> P1 wins.
    for (let i = 0; i < 5; i += 1) {
      engine.submitChallengeAction(room.code, 'p2', { kind: 'tap' });
    }
    for (let i = 0; i < 14; i += 1) {
      const res = engine.submitChallengeAction(room.code, 'p1', { kind: 'tap' });
      assert.equal(res.accepted, true);
      assert.equal(res.finished, false);
    }
    const win = engine.submitChallengeAction(room.code, 'p1', { kind: 'tap' });
    assert.equal(win.finished, true);
    assert.equal(challenge.winnerId, 'p1');
    assert.equal(challenge.loserId, 'p2');

    // Taps after completion rejected.
    assert.throws(
      () => engine.submitChallengeAction(room.code, 'p2', { kind: 'tap' }),
      /No active challenge/,
    );
  });

  it('Challenge 2: Reaction Challenge rejects taps before signal and picks first valid tap after signal', () => {
    const users = [makeUser('p1', 'P1'), makeUser('p2', 'P2'), makeUser('p3', 'P3')];
    const t0 = 2_000_000;
    const room = setupRoom(engine, 'double', users, t0);
    const challenge = engine.startDoubleBombChallenge(
      room.code,
      'p1',
      { playerIds: ['p1', 'p2'], forcedType: 'reaction', reactionDelayMs: 2000 },
      t0 + 100,
    );
    const signalAt = challenge.publicData.signalAt;
    assert.equal(signalAt, t0 + 2100);

    // Early tap before signal must NOT count!
    const early = engine.submitChallengeAction(room.code, 'p1', { kind: 'react' }, signalAt - 500);
    assert.equal(early.accepted, false);
    assert.equal(early.finished, false);
    assert.equal(early.reason, 'false_start');
    assert.equal(challenge.progress.p1.falseStarts, 1);
    assert.equal(challenge.status, 'active');

    // Valid tap after signal by P2 wins immediately.
    const valid = engine.submitChallengeAction(room.code, 'p2', { kind: 'react' }, signalAt + 180);
    assert.equal(valid.accepted, true);
    assert.equal(valid.finished, true);
    assert.equal(challenge.winnerId, 'p2');
    assert.equal(challenge.loserId, 'p1');
    assert.equal(challenge.progress.p2.reactionMs, 180);
  });

  it('Challenge 3: Math Challenge hides answers, rejects wrong answers, and shares identical 3 questions', () => {
    const users = [makeUser('p1', 'P1'), makeUser('p2', 'P2'), makeUser('p3', 'P3')];
    const room = setupRoom(engine, 'double', users, 3_000_000);
    const challenge = engine.startDoubleBombChallenge(room.code, 'p1', {
      playerIds: ['p1', 'p2'],
      forcedType: 'math',
    });

    // Both players see identical serialized challenge with ZERO secret answers.
    const viewP1 = engine.serializeForPlayer(room, 'p1').challenge;
    const viewP2 = engine.serializeForPlayer(room, 'p2').challenge;
    assert.deepEqual(viewP1.data.questions, viewP2.data.questions);
    assert.equal(viewP1.data.questions.length, 3);
    assert.equal('answer' in viewP1.data.questions[0], false);
    assert.equal('secret' in viewP1, false);

    // Wrong answer rejected.
    const wrong = engine.submitChallengeAction(room.code, 'p1', {
      kind: 'answer',
      questionIndex: 0,
      answer: challenge.secret.answers[0] + 1,
    });
    assert.equal(wrong.accepted, false);
    assert.equal(wrong.reason, 'wrong_answer');

    // Out-of-order question rejected.
    const ooo = engine.submitChallengeAction(room.code, 'p1', {
      kind: 'answer',
      questionIndex: 1,
      answer: challenge.secret.answers[1],
    });
    assert.equal(ooo.accepted, false);
    assert.equal(ooo.reason, 'out_of_order_question');

    // Correct sequence by P2 wins.
    for (let i = 0; i < 3; i += 1) {
      const r = engine.submitChallengeAction(room.code, 'p2', {
        kind: 'answer',
        questionIndex: i,
        answer: challenge.secret.answers[i],
      });
      assert.equal(r.accepted, true);
      assert.equal(r.finished, i === 2);
    }
    assert.equal(challenge.winnerId, 'p2');
  });

  it('Challenge 4: Number Order shares identical shuffled numbers, hides solution, rejects wrong order', () => {
    const users = [makeUser('p1', 'P1'), makeUser('p2', 'P2'), makeUser('p3', 'P3')];
    const room = setupRoom(engine, 'double', users, 4_000_000);
    const challenge = engine.startDoubleBombChallenge(room.code, 'p1', {
      playerIds: ['p1', 'p2'],
      forcedType: 'number_order',
    });

    const viewP1 = engine.serializeForPlayer(room, 'p1').challenge;
    const viewP2 = engine.serializeForPlayer(room, 'p2').challenge;
    assert.deepEqual(viewP1.data.numbers, viewP2.data.numbers);
    assert.equal(viewP1.data.numbers.length, 6);
    assert.equal('solution' in viewP1.data, false);

    // Wrong order rejected.
    const reversed = [...challenge.secret.solution].reverse();
    const bad = engine.submitChallengeAction(room.code, 'p1', {
      kind: 'submit_order',
      sequence: reversed,
    });
    assert.equal(bad.accepted, false);
    assert.equal(bad.reason, 'wrong_order');

    // Wrong length rejected.
    const short = engine.submitChallengeAction(room.code, 'p1', {
      kind: 'submit_order',
      sequence: challenge.secret.solution.slice(0, 4),
    });
    assert.equal(short.accepted, false);

    // Exact ascending order wins.
    const ok = engine.submitChallengeAction(room.code, 'p2', {
      kind: 'submit_order',
      sequence: [...challenge.secret.solution],
    });
    assert.equal(ok.accepted, true);
    assert.equal(ok.finished, true);
    assert.equal(challenge.winnerId, 'p2');
  });

  it('BOMB_TRANSFER_SUCCESS fires in Classic & Double Bomb on success only, and is SILENT in Invisible Mode', () => {
    const users = [makeUser('p1', 'P1'), makeUser('p2', 'P2'), makeUser('p3', 'P3')];

    for (const mode of ['classic', 'double', 'invisible']) {
      events.length = 0;
      const t0 = 5_000_000 + ['classic', 'double', 'invisible'].indexOf(mode) * 100_000;
      const room = setupRoom(engine, mode, users, t0);
      const m = room.match;

      // Ensure p1 holds a bomb and p3 does NOT hold a bomb.
      if (mode === 'double') {
        m.holders = ['p1', 'p2'];
      } else {
        m.holders = ['p1'];
      }
      const tagP3 = m.bleTagByUser.get('p3');

      // Failed transfer (too far BLE reading) must NOT emit BOMB_TRANSFER_SUCCESS.
      engine.reportProximity(room.code, 'p1', [{ tag: tagP3, rssi: -80 }], t0 + 200);
      assert.equal(events.filter((e) => e.type === 'BOMB_TRANSFER_SUCCESS').length, 0);

      // Successful BLE transfer emits 1 event in Classic/Double, and 0 events in Invisible Mode.
      engine.reportProximity(room.code, 'p1', [{ tag: tagP3, rssi: -40 }], t0 + 300);
      const r = engine.reportProximity(room.code, 'p1', [{ tag: tagP3, rssi: -39 }], t0 + 400);
      assert.equal(r.transferred, true);
      const txEvents = events.filter((e) => e.type === 'BOMB_TRANSFER_SUCCESS');
      if (mode === 'invisible') {
        assert.equal(txEvents.length, 0, 'Invisible Mode MUST NOT emit BOMB_TRANSFER_SUCCESS');
        continue;
      }
      assert.equal(txEvents.length, 1, `Expected 1 BOMB_TRANSFER_SUCCESS in ${mode} mode`);
      assert.equal(txEvents[0].fromId, 'p1');
      assert.equal(txEvents[0].toId, 'p3');
      assert.ok(typeof txEvents[0].transferId === 'string' && txEvents[0].transferId.length > 4);

      // Conflicting BLE proximity during cooldown fails -> NO extra BOMB_TRANSFER_SUCCESS event.
      const tagP1 = m.bleTagByUser.get('p1');
      engine.reportProximity(room.code, 'p3', [{ tag: tagP1, rssi: -40 }], t0 + 450);
      const blocked = engine.reportProximity(room.code, 'p3', [{ tag: tagP1, rssi: -40 }], t0 + 500);
      assert.equal(blocked.transferred, false);
      assert.equal(events.filter((e) => e.type === 'BOMB_TRANSFER_SUCCESS').length, 1);
    }
  });

  it('auto-expires finished Double Bomb Battle result and clears it on match finish/voting/close', () => {
    const users = [makeUser('p1', 'P1'), makeUser('p2', 'P2'), makeUser('p3', 'P3')];
    const t0 = 6_000_000;
    const room = setupRoom(engine, 'double', users, t0);
    const challenge = engine.startDoubleBombChallenge(room.code, 'p1', {
      playerIds: ['p1', 'p2'],
      forcedType: 'rapid_tap',
    }, t0 + 100);

    // Finish battle at t0 + 200.
    for (let i = 0; i < RAPID_TAP_TARGET; i += 1) {
      engine.submitChallengeAction(room.code, 'p1', { kind: 'tap' }, t0 + 200);
    }
    assert.equal(challenge.status, 'finished');
    // Immediately after finish, visible in serializeForPlayer so clients receive result once.
    assert.equal(engine.serializeForPlayer(room, 'p1', t0 + 300).challenge.status, 'finished');

    // After challengeResultTtlMs (500ms in test), serialized challenge is null and tick clears it.
    assert.equal(engine.serializeForPlayer(room, 'p1', t0 + 750).challenge, null);
    engine.tick(t0 + 750);
    assert.equal(room.challenge, null);

    // Start a second battle, finish it, then end match immediately (before TTL) -> MUST clear on voting/finish.
    const ch2 = engine.startDoubleBombChallenge(room.code, 'p1', {
      playerIds: ['p1', 'p2'],
      forcedType: 'rapid_tap',
    }, t0 + 1000);
    for (let i = 0; i < RAPID_TAP_TARGET; i += 1) {
      engine.submitChallengeAction(room.code, 'p2', { kind: 'tap' }, t0 + 1050);
    }
    assert.equal(ch2.status, 'finished');
    room.match.holders = ['p1', 'p2'];
    engine.tick(room.match.deadline + 10);
    assert.equal(room.status, 'voting');
    assert.equal(room.challenge, null);
    assert.equal(engine.serializeForPlayer(room, 'p1', room.match?.deadline ?? t0 + 70_000).challenge, null);
  });
});
