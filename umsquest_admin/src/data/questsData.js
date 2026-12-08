import { useEffect, useMemo, useState } from 'react';
import { collection, doc, getDoc } from 'firebase/firestore';
import { db } from '../firebase';
import { useLiveQuery } from './useLive';
import { toDate } from './usersData';
import { distanceMeters } from './locationsData';
import { msOf } from './translations';

// ---------------------------------------------------------------------------
// Firestore shape: quests/{id}. Fields the mobile app already reads are kept
// exactly as they are (name, description, mode, frequency, difficulty,
// points, xpReward, estimatedMinutes, latitude, longitude, locationName,
// checkpoints, isStudentOnly, isActive, state, theme, badgeName).
// New fields from Quest Management:
//   status ('draft' | 'active' | 'inactive'), category, instructions,
//   locationId, coverThumb + hasCoverImage (full photo in questImages/{id}),
//   startAt, endAt, maxAttempts, timeLimitMinutes, gpsRadiusMeters,
//   photoRequirements, requireLocation, requiredCheckpoints,
//   orderedCheckpoints, quiz { questions[], passingScore, shuffleQuestions },
//   rulesVersion, createdAt/By, updatedAt/By.
// Bahasa Melayu (optional): translations.ms { name, description, instructions,
//   photoRequirements, locationName, checkpoints[{ id, name }],
//   quiz { questions[{ id, question, options[], explanation }] } } (translations.js).
// ---------------------------------------------------------------------------

export const QUEST_TYPES = [
  { key: 'gps', label: 'GPS Check-in', icon: '📍', blurb: 'Reach the spot' },
  { key: 'photo', label: 'Photo Challenge', icon: '📸', blurb: 'Take a photo there' },
  { key: 'explore', label: 'Exploration', icon: '🧭', blurb: 'Visit checkpoints' },
  { key: 'quiz', label: 'Quiz', icon: '❓', blurb: 'Answer questions' },
];
const TYPE_BY_KEY = Object.fromEntries(QUEST_TYPES.map((t) => [t.key, t]));
export const typeOf = (key) => TYPE_BY_KEY[key] ?? TYPE_BY_KEY.gps;

export const QUEST_CATEGORIES = [
  { key: 'nature', label: 'Nature', icon: '🌿' },
  { key: 'culture', label: 'Culture & Heritage', icon: '🕌' },
  { key: 'education', label: 'Education', icon: '🎓' },
  { key: 'landmark', label: 'Landmark', icon: '🏛️' },
  { key: 'sports', label: 'Sports & Wellness', icon: '🏃' },
  { key: 'food', label: 'Food & Social', icon: '🍜' },
  { key: 'eco', label: 'EcoCampus', icon: '♻️' },
];
const CATEGORY_BY_KEY = Object.fromEntries(QUEST_CATEGORIES.map((c) => [c.key, c]));
export const questCategoryOf = (key) => CATEGORY_BY_KEY[key] ?? CATEGORY_BY_KEY.landmark;

// `frequency` is what the app's Daily / Weekly / Special tabs already use.
export const REPEAT_RULES = [
  { key: 'special', label: 'One-time', hint: 'Special tab' },
  { key: 'daily', label: 'Repeats daily', hint: 'Daily tab' },
  { key: 'weekly', label: 'Repeats weekly', hint: 'Weekly tab' },
];
export const repeatLabel = (key) => REPEAT_RULES.find((r) => r.key === key)?.label ?? 'One-time';

export const DIFFICULTIES = [
  { key: 'easy', label: 'Easy' },
  { key: 'medium', label: 'Medium' },
  { key: 'hard', label: 'Hard' },
];

export const QUEST_STATUS_LABEL = { active: 'Published', draft: 'Draft', inactive: 'Inactive' };
export const DEFAULT_GPS_RADIUS = 100; // the app's existing check-in radius

export function normalizeQuest(d) {
  const status = ['draft', 'active', 'inactive'].includes(d.status)
    ? d.status
    : d.isActive === false
      ? 'inactive'
      : 'active';
  const quiz = d.quiz && typeof d.quiz === 'object' ? d.quiz : null;
  return {
    requiresRewardId: d.requiresRewardId ?? null,
    id: d.id,
    name: d.name || 'Untitled quest',
    description: d.description ?? '',
    instructions: d.instructions ?? '',
    mode: TYPE_BY_KEY[d.mode] ? d.mode : 'gps',
    category: CATEGORY_BY_KEY[d.category] ? d.category : null,
    frequency: ['daily', 'weekly', 'special'].includes(d.frequency) ? d.frequency : 'special',
    difficulty: ['easy', 'medium', 'hard'].includes(d.difficulty) ? d.difficulty : 'easy',
    points: typeof d.points === 'number' ? d.points : 0,
    xpReward: typeof d.xpReward === 'number' ? d.xpReward : 0,
    estimatedMinutes: typeof d.estimatedMinutes === 'number' ? d.estimatedMinutes : 10,
    latitude: typeof d.latitude === 'number' && !(d.latitude === 0 && d.longitude === 0) ? d.latitude : null,
    longitude: typeof d.longitude === 'number' && !(d.latitude === 0 && d.longitude === 0) ? d.longitude : null,
    locationName: d.locationName ?? '',
    locationId: d.locationId ?? null,
    checkpoints: Array.isArray(d.checkpoints)
      ? d.checkpoints.map((c, i) => ({
          id: c.id ?? `cp${i + 1}`,
          name: c.name ?? `Checkpoint ${i + 1}`,
          latitude: typeof c.latitude === 'number' ? c.latitude : null,
          longitude: typeof c.longitude === 'number' ? c.longitude : null,
          locationId: c.locationId ?? null,
        }))
      : [],
    isStudentOnly: d.isStudentOnly === true,
    status,
    state: d.state ?? 'available',
    coverThumb: d.coverThumb ?? null,
    hasCoverImage: d.hasCoverImage === true,
    startAt: toDate(d.startAt),
    endAt: toDate(d.endAt),
    maxAttempts: typeof d.maxAttempts === 'number' ? d.maxAttempts : null,
    timeLimitMinutes: typeof d.timeLimitMinutes === 'number' ? d.timeLimitMinutes : null,
    gpsRadiusMeters: typeof d.gpsRadiusMeters === 'number' ? d.gpsRadiusMeters : DEFAULT_GPS_RADIUS,
    photoRequirements: d.photoRequirements ?? '',
    requireLocation: d.requireLocation !== false,
    requiredCheckpoints: typeof d.requiredCheckpoints === 'number' ? d.requiredCheckpoints : null,
    orderedCheckpoints: d.orderedCheckpoints === true,
    quiz: {
      questions: Array.isArray(quiz?.questions) ? quiz.questions : [],
      passingScore: typeof quiz?.passingScore === 'number' ? quiz.passingScore : 70,
      shuffleQuestions: quiz?.shuffleQuestions === true,
    },
    rulesVersion: typeof d.rulesVersion === 'number' ? d.rulesVersion : 1,
    badgeName: d.badgeName ?? null,
    ms: msOf(d),
    createdAt: toDate(d.createdAt),
    updatedAt: toDate(d.updatedAt),
  };
}

export function useQuestsLive() {
  const live = useLiveQuery(() => collection(db, 'quests'), []);
  const quests = useMemo(
    () => live.docs.map(normalizeQuest).sort((a, b) => a.name.localeCompare(b.name)),
    [live.docs],
  );
  return { quests, loading: live.loading, error: live.error };
}

/** Is the quest open to players right now (published and inside its dates)? */
export function availabilityOf(quest, now = new Date()) {
  if (quest.status !== 'active') return quest.status;
  if (quest.startAt && now < quest.startAt) return 'scheduled';
  if (quest.endAt && now > quest.endAt) return 'ended';
  return 'live';
}

/**
 * Every player's progress record, live (small docs: one per player per quest).
 * Used for participation and completion statistics.
 */
/**
 * Live per-quest statistics from questProgress.
 *   participants -- players who started (one progress doc each)
 *   completers   -- players who completed it at least once
 *   completions  -- every completion, including daily/weekly repeats
 *   quizTries / quizPasses / quizScoreSum -- finished quiz tries
 * The app saves each completion in `completions` with a reward snapshot;
 * records from before that count as one completion.
 */
export function useQuestProgress() {
  const live = useLiveQuery(() => collection(db, 'questProgress'), []);
  const byQuest = useMemo(() => {
    const map = {};
    for (const p of live.docs) {
      if (!p.questId) continue;
      const s = (map[p.questId] ??= { ...EMPTY_STATS, recent: [] });
      s.participants += 1;
      if (Array.isArray(p.quizAttempts)) {
        for (const a of p.quizAttempts) {
          if (!a?.finishedAt) continue;
          s.quizTries += 1;
          if (a.passed) s.quizPasses += 1;
          s.quizScoreSum += Number(a.score) || 0;
        }
      }
      const list = Array.isArray(p.completions) ? p.completions : [];
      const times = list.length
        ? list.map((c) => toDate(c?.completedAt))
        : p.isCompleted === true || p.completedAt != null
          ? [toDate(p.completedAt)]
          : [];
      if (!times.length) continue;
      s.completers += 1;
      s.completions += times.length;
      for (const at of times) {
        if (at && (!s.lastCompletedAt || at > s.lastCompletedAt)) s.lastCompletedAt = at;
        s.recent.push({ userId: p.userId, at });
      }
    }
    for (const s of Object.values(map)) {
      s.recent.sort((a, b) => (b.at?.getTime() ?? 0) - (a.at?.getTime() ?? 0));
      s.recent = s.recent.slice(0, 5);
    }
    return map;
  }, [live.docs]);
  const totalCompletions = useMemo(
    () => Object.values(byQuest).reduce((sum, s) => sum + s.completions, 0),
    [byQuest],
  );
  return { byQuest, totalCompletions, loading: live.loading, error: live.error };
}

export const EMPTY_STATS = {
  participants: 0,
  completers: 0,
  completions: 0,
  quizTries: 0,
  quizPasses: 0,
  quizScoreSum: 0,
  lastCompletedAt: null,
  recent: [],
};

/**
 * For quests created before Quest Management (no locationId): the location
 * they belong to, matched by locationName or by being within 100 m.
 */
export function suggestLocationFor(quest, locations) {
  if (quest.locationId) return null;
  const name = quest.locationName.trim().toLowerCase();
  if (name) {
    const byName = locations.find((l) => l.name.trim().toLowerCase() === name);
    if (byName) return byName;
  }
  if (quest.latitude == null) return null;
  let best = null;
  let bestDistance = 101;
  for (const l of locations) {
    if (l.latitude == null) continue;
    const d = distanceMeters(quest, l);
    if (d < bestDistance) {
      best = l;
      bestDistance = d;
    }
  }
  return best;
}

/** Full-size cover photo for one quest (questImages/{id}), only fetched when needed. */
export function useQuestImage(questId, hasCoverImage) {
  const [state, setState] = useState({ image: null, loading: false });
  useEffect(() => {
    if (!questId || !hasCoverImage) {
      setState({ image: null, loading: false });
      return undefined;
    }
    let cancelled = false;
    setState({ image: null, loading: true });
    getDoc(doc(db, 'questImages', questId))
      .then((snap) => !cancelled && setState({ image: snap.exists() ? snap.data().image ?? null : null, loading: false }))
      .catch(() => !cancelled && setState({ image: null, loading: false }));
    return () => {
      cancelled = true;
    };
  }, [questId, hasCoverImage]);
  return state;
}
