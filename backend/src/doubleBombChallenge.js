import crypto from 'node:crypto';
import { createId } from './crypto.js';
import { AppError } from './db.js';

export const CHALLENGE_TYPES = Object.freeze([
  'rapid_tap',
  'reaction',
  'math',
  'number_order',
]);

export const RAPID_TAP_TARGET = 15;
export const MATH_QUESTION_COUNT = 3;
export const NUMBER_ORDER_COUNT = 6;
export const REACTION_MIN_DELAY_MS = 1500;
export const REACTION_MAX_DELAY_MS = 4200;

/**
 * Picks a challenge type using CSPRNG (`crypto.randomInt`), avoiding repeating
 * `previousType` back-to-back whenever more than one option exists.
 */
export function selectRandomChallengeType(previousType = null) {
  const pool =
    previousType && CHALLENGE_TYPES.length > 1
      ? CHALLENGE_TYPES.filter((t) => t !== previousType)
      : [...CHALLENGE_TYPES];
  return pool[crypto.randomInt(0, pool.length)];
}

/**
 * Generates 3 math questions with clean integer answers.
 * `answer` is kept strictly server-side and stripped during serialization.
 */
export function generateMathQuestions(count = MATH_QUESTION_COUNT) {
  const questions = [];
  for (let i = 0; i < count; i += 1) {
    const opIdx = crypto.randomInt(0, 3);
    let a;
    let b;
    let op;
    let answer;
    if (opIdx === 0) {
      a = crypto.randomInt(5, 45);
      b = crypto.randomInt(5, 45);
      op = '+';
      answer = a + b;
    } else if (opIdx === 1) {
      a = crypto.randomInt(15, 60);
      b = crypto.randomInt(2, a - 1);
      op = '-';
      answer = a - b;
    } else {
      a = crypto.randomInt(2, 13);
      b = crypto.randomInt(2, 13);
      op = '×';
      answer = a * b;
    }
    questions.push({
      index: i,
      prompt: `${a} ${op} ${b} = ?`,
      answer,
    });
  }
  return questions;
}

/**
 * Generates unique random integers in a shuffled non-sorted order.
 * Both competing players receive the exact same `numbers` array.
 */
export function generateNumberOrderPuzzle(count = NUMBER_ORDER_COUNT) {
  const chosen = new Set();
  while (chosen.size < count) {
    chosen.add(crypto.randomInt(1, 100));
  }
  const sorted = [...chosen].sort((x, y) => x - y);
  const shuffled = [...sorted];

  // Fisher-Yates shuffle with CSPRNG; re-shuffle if accidentally already sorted.
  for (let attempt = 0; attempt < 10; attempt += 1) {
    for (let i = shuffled.length - 1; i > 0; i -= 1) {
      const j = crypto.randomInt(0, i + 1);
      [shuffled[i], shuffled[j]] = [shuffled[j], shuffled[i]];
    }
    const alreadySorted = shuffled.every((v, idx) => v === sorted[idx]);
    if (!alreadySorted) break;
  }

  return { numbers: shuffled, solution: sorted };
}

/**
 * Creates a synchronized server-authoritative Double Bomb Battle challenge state.
 * Note: This module only manages the 4 mini-games and their synchronized winner/loser
 * validation. It does NOT alter bomb transfer or battle trigger policies.
 */
export function createChallenge({
  playerIds,
  forcedType = null,
  previousType = null,
  now = Date.now(),
  reactionDelayMs = null,
}) {
  if (!Array.isArray(playerIds) || playerIds.length !== 2 || playerIds[0] === playerIds[1]) {
    throw new AppError(400, 'INVALID_CHALLENGE_PLAYERS', 'A Double Bomb challenge requires two distinct players.');
  }

  let type;
  if (forcedType !== null) {
    if (!CHALLENGE_TYPES.includes(forcedType)) {
      throw new AppError(400, 'INVALID_CHALLENGE_TYPE', `Unknown challenge type: ${forcedType}`);
    }
    type = forcedType;
  } else {
    type = selectRandomChallengeType(previousType);
  }

  const progress = {};
  for (const id of playerIds) {
    if (type === 'rapid_tap') {
      progress[id] = { taps: 0 };
    } else if (type === 'reaction') {
      progress[id] = { reactedAt: null, reactionMs: null, falseStarts: 0 };
    } else if (type === 'math') {
      progress[id] = { solved: 0, wrongAttempts: 0 };
    } else if (type === 'number_order') {
      progress[id] = { completed: false, wrongAttempts: 0 };
    }
  }

  let secret = {};
  let publicData = {};
  if (type === 'rapid_tap') {
    publicData = { targetTaps: RAPID_TAP_TARGET };
  } else if (type === 'reaction') {
    const delay =
      reactionDelayMs !== null
        ? Math.max(0, Number(reactionDelayMs))
        : crypto.randomInt(REACTION_MIN_DELAY_MS, REACTION_MAX_DELAY_MS + 1);
    publicData = { signalAt: now + delay };
  } else if (type === 'math') {
    const questions = generateMathQuestions(MATH_QUESTION_COUNT);
    secret = { answers: questions.map((q) => q.answer) };
    publicData = {
      questionCount: questions.length,
      questions: questions.map(({ index, prompt }) => ({ index, prompt })),
    };
  } else if (type === 'number_order') {
    const { numbers, solution } = generateNumberOrderPuzzle(NUMBER_ORDER_COUNT);
    secret = { solution };
    publicData = { numbers };
  }

  return {
    id: createId('chl'),
    type,
    playerIds: [...playerIds],
    status: 'active', // active | finished
    startedAt: now,
    endedAt: null,
    winnerId: null,
    loserId: null,
    publicData,
    secret,
    progress,
  };
}

/**
 * Validates and applies one player's action on the authoritative challenge state.
 * Returns `{ accepted, finished, challenge, reason }`.
 */
export function applyChallengeAction(challenge, userId, action = {}, now = Date.now()) {
  if (!challenge || challenge.status !== 'active') {
    throw new AppError(409, 'CHALLENGE_NOT_ACTIVE', 'No active challenge right now.');
  }
  if (!challenge.playerIds.includes(userId)) {
    throw new AppError(403, 'NOT_CHALLENGE_PLAYER', 'You are not competing in this challenge.');
  }

  const opponentId = challenge.playerIds.find((id) => id !== userId);
  const p = challenge.progress[userId];

  const finishWithWinner = (winnerId) => {
    challenge.status = 'finished';
    challenge.endedAt = now;
    challenge.winnerId = winnerId;
    challenge.loserId = challenge.playerIds.find((id) => id !== winnerId);
  };

  if (challenge.type === 'rapid_tap') {
    if (action.kind !== 'tap') {
      return { accepted: false, finished: false, reason: 'invalid_action', challenge };
    }
    p.taps += 1;
    if (p.taps >= challenge.publicData.targetTaps) {
      finishWithWinner(userId);
      return { accepted: true, finished: true, reason: 'completed', challenge };
    }
    return { accepted: true, finished: false, reason: 'tap_counted', challenge };
  }

  if (challenge.type === 'reaction') {
    if (action.kind !== 'react') {
      return { accepted: false, finished: false, reason: 'invalid_action', challenge };
    }
    const signalAt = challenge.publicData.signalAt;
    if (now < signalAt) {
      // Tap before the signal MUST NOT count!
      p.falseStarts += 1;
      return { accepted: false, finished: false, reason: 'false_start', challenge };
    }
    const reactionMs = Math.max(0, now - signalAt);
    p.reactedAt = now;
    p.reactionMs = reactionMs;
    finishWithWinner(userId);
    return { accepted: true, finished: true, reason: 'fastest_reaction', challenge };
  }

  if (challenge.type === 'math') {
    if (action.kind !== 'answer') {
      return { accepted: false, finished: false, reason: 'invalid_action', challenge };
    }
    const qIndex = Number(action.questionIndex);
    if (!Number.isInteger(qIndex) || qIndex !== p.solved || qIndex >= challenge.secret.answers.length) {
      return { accepted: false, finished: false, reason: 'out_of_order_question', challenge };
    }
    const submitted = Number(action.answer);
    if (!Number.isFinite(submitted) || submitted !== challenge.secret.answers[qIndex]) {
      p.wrongAttempts += 1;
      return { accepted: false, finished: false, reason: 'wrong_answer', challenge };
    }
    p.solved += 1;
    if (p.solved >= challenge.secret.answers.length) {
      finishWithWinner(userId);
      return { accepted: true, finished: true, reason: 'all_correct', challenge };
    }
    return { accepted: true, finished: false, reason: 'correct_answer', challenge };
  }

  if (challenge.type === 'number_order') {
    if (action.kind !== 'submit_order') {
      return { accepted: false, finished: false, reason: 'invalid_action', challenge };
    }
    const seq = action.sequence;
    const solution = challenge.secret.solution;
    if (!Array.isArray(seq) || seq.length !== solution.length) {
      p.wrongAttempts += 1;
      return { accepted: false, finished: false, reason: 'invalid_sequence', challenge };
    }
    const exactMatch = solution.every((expected, idx) => Number(seq[idx]) === expected);
    if (!exactMatch) {
      p.wrongAttempts += 1;
      return { accepted: false, finished: false, reason: 'wrong_order', challenge };
    }
    p.completed = true;
    finishWithWinner(userId);
    return { accepted: true, finished: true, reason: 'correct_order', challenge };
  }

  void opponentId;
  return { accepted: false, finished: false, reason: 'unknown_type', challenge };
}

/**
 * Serializes a challenge safely for clients — never leaks secret answers/solutions
 * while the challenge is active.
 */
export function serializeChallenge(challenge, now = Date.now()) {
  if (!challenge) return null;
  return {
    serverTime: now,
    id: challenge.id,
    type: challenge.type,
    playerIds: [...challenge.playerIds],
    status: challenge.status,
    startedAt: challenge.startedAt,
    endedAt: challenge.endedAt,
    winnerId: challenge.winnerId,
    loserId: challenge.loserId,
    data: challenge.publicData,
    progress: Object.fromEntries(
      Object.entries(challenge.progress).map(([id, st]) => [id, { ...st }]),
    ),
  };
}
