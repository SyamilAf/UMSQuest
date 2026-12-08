import { useEffect, useMemo, useState } from 'react';
import { collection, doc, onSnapshot } from 'firebase/firestore';
import { db } from '../firebase';
import { useLiveQuery } from './useLive';
import { toDate } from './usersData';
import { msOf } from './translations';

// Seasonal / time-limited leaderboards ("events").
//   leaderboardEvents/{id}        the event, written by the admin portal
//   leaderboardEventResults/{id}  its standings, calculated by the admin portal
//                                 from players' completion records (never sent
//                                 in by the app), final once the event ends

export const EVENT_TYPES = [
  { key: 'seasonal', label: 'Seasonal / Time-limited', icon: '🗓️', blurb: 'Weekly or monthly seasons, can repeat' },
  { key: 'custom', label: 'Custom competition', icon: '🎯', blurb: 'A one-off event on your own dates' },
];
export const ELIGIBILITY = [
  { key: 'all', label: 'All Users', short: 'All users' },
  { key: 'student', label: 'Students Only', short: 'Students only' },
  { key: 'external', label: 'External Users Only', short: 'External users only' },
];
export const SCORING = [
  { key: 'points', label: 'Points earned during event', short: 'Points earned', icon: '⭐', unit: 'points' },
  { key: 'quests', label: 'Number of quests completed', short: 'Quests completed', icon: '🎯', unit: 'quests' },
  { key: 'challenges', label: 'Points from selected challenges only', short: 'Selected challenges', icon: '🏁', unit: 'points' },
];
export const DURATIONS = [
  { key: 'weekly', label: 'Weekly' },
  { key: 'monthly', label: 'Monthly' },
  { key: 'custom', label: 'Custom start and end dates' },
];
export const EVENT_ICONS = ['🏆', '🗓️', '🌿', '♻️', '🏃', '📚', '🕌', '📸', '🧭', '🔥', '🎉', '⭐'];
export const PRIZE_TOP = [1, 3, 5, 10];

const byKey = (list) => Object.fromEntries(list.map((x) => [x.key, x]));
const SCORING_BY_KEY = byKey(SCORING);
const ELIGIBILITY_BY_KEY = byKey(ELIGIBILITY);
const TYPE_BY_KEY = byKey(EVENT_TYPES);
export const scoringOf = (k) => SCORING_BY_KEY[k] ?? SCORING_BY_KEY.points;
export const eligibilityOf = (k) => ELIGIBILITY_BY_KEY[k] ?? ELIGIBILITY_BY_KEY.all;
export const eventTypeOf = (k) => TYPE_BY_KEY[k] ?? TYPE_BY_KEY.seasonal;

/** The standings document keeps at most this many rows (Firestore's 1 MB limit). */
export const MAX_STORED_ROWS = 5000;

const DAY = 24 * 60 * 60 * 1000;

export function normalizeEvent(d) {
  return {
    id: d.id,
    name: d.name || 'Untitled leaderboard',
    description: d.description ?? '',
    icon: d.icon || '🏆',
    type: TYPE_BY_KEY[d.type] ? d.type : 'seasonal',
    eligibility: ELIGIBILITY_BY_KEY[d.eligibility] ? d.eligibility : 'all',
    scoring: SCORING_BY_KEY[d.scoring] ? d.scoring : 'points',
    questIds: Array.isArray(d.questIds) ? d.questIds : [],
    duration: ['weekly', 'monthly', 'custom'].includes(d.duration) ? d.duration : 'custom',
    startAt: toDate(d.startAt),
    endAt: toDate(d.endAt),
    autoRepeat: d.autoRepeat === true,
    season: typeof d.season === 'number' ? d.season : 1,
    seriesId: d.seriesId ?? d.id,
    nextEventId: d.nextEventId ?? null,
    prizeEnabled: d.prizeEnabled === true,
    prizeTopN: typeof d.prizeTopN === 'number' ? d.prizeTopN : 3,
    prizeKind: d.prizeKind === 'reward' ? 'reward' : 'badge',
    prizeBadgeId: d.prizeBadgeId ?? null,
    prizeRewardId: d.prizeRewardId ?? null,
    status: d.status === 'published' ? 'published' : 'draft',
    finalized: d.finalized === true,
    finalizedAt: toDate(d.finalizedAt),
    participants: typeof d.participants === 'number' ? d.participants : null,
    topScore: typeof d.topScore === 'number' ? d.topScore : null,
    leaderName: d.leaderName ?? null,
    calculatedAt: toDate(d.calculatedAt),
    createdAt: toDate(d.createdAt),
    ms: msOf(d), // Bahasa Melayu { name, description } (translations.js)
  };
}

/** draft · upcoming · live · ended (results pending) · finished (final results saved) */
export function phaseOf(e, now = Date.now()) {
  if (e.status === 'draft') return 'draft';
  if (e.finalized) return 'finished';
  if (e.startAt && now < e.startAt.getTime()) return 'upcoming';
  if (e.endAt && now >= e.endAt.getTime()) return 'ended';
  return 'live';
}

export const PHASES = {
  draft: { label: 'Draft', chip: 'chip-muted' },
  upcoming: { label: 'Upcoming', chip: 'chip-student' },
  live: { label: 'Live', chip: 'chip-ok' },
  ended: { label: 'Ended · results pending', chip: 'chip-warn' },
  finished: { label: 'Ended', chip: 'chip-external' },
};

// ---------- dates (all in the admin's local time, Malaysia) ----------
const pad = (n) => String(n).padStart(2, '0');
export const toDateInput = (d) => (d ? `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}` : '');
export const toMonthInput = (d) => (d ? `${d.getFullYear()}-${pad(d.getMonth() + 1)}` : '');
export const toDateTimeInput = (d) => (d ? `${toDateInput(d)}T${pad(d.getHours())}:${pad(d.getMinutes())}` : '');

export function parseDateInput(v) {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(v ?? '');
  return m ? new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3])) : null;
}
export function parseDateTimeInput(v) {
  const m = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})$/.exec(v ?? '');
  return m ? new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]), Number(m[4]), Number(m[5])) : null;
}

/** Monday 00:00 of the week containing d. */
export function mondayOf(d) {
  const day = (d.getDay() + 6) % 7;
  return new Date(d.getFullYear(), d.getMonth(), d.getDate() - day);
}
export function weekRange(start) {
  return [start, new Date(start.getFullYear(), start.getMonth(), start.getDate() + 7)];
}
export function monthRange(v) {
  const m = /^(\d{4})-(\d{2})$/.exec(v ?? '');
  if (!m) return [null, null];
  const y = Number(m[1]);
  const mo = Number(m[2]) - 1;
  return [new Date(y, mo, 1), new Date(y, mo + 1, 1)];
}

/** The season after this one, for events that repeat automatically. */
export function nextPeriod(e) {
  if (e.duration === 'weekly') return weekRange(e.endAt);
  if (e.duration === 'monthly') return [e.endAt, new Date(e.endAt.getFullYear(), e.endAt.getMonth() + 1, 1)];
  return null;
}

const dayFmt = { weekday: 'short', day: 'numeric', month: 'short' };
const timeFmt = { hour: 'numeric', minute: '2-digit' };

/** "Mon 26 Oct – Sun 1 Nov 2026". End is exclusive, so shows the minute before. */
export function rangeText(start, end) {
  if (!start || !end) return '—';
  const last = new Date(end.getTime() - 60 * 1000);
  const midnight = (d) => d.getHours() === 0 && d.getMinutes() === 0;
  const allDay = midnight(start) && midnight(end);
  const sameYear = start.getFullYear() === last.getFullYear();
  const a = start.toLocaleDateString('en-MY', { ...dayFmt, ...(sameYear ? {} : { year: 'numeric' }) });
  const b = last.toLocaleDateString('en-MY', { ...dayFmt, year: 'numeric' });
  if (allDay) return a === b.replace(/ \d{4}$/, '') ? b : `${a} – ${b}`;
  return `${a}, ${start.toLocaleTimeString('en-MY', timeFmt)} – ${b}, ${last.toLocaleTimeString('en-MY', timeFmt)}`;
}

export function lengthText(start, end) {
  if (!start || !end) return '';
  const days = Math.round((end - start) / DAY);
  if (days >= 1) return days === 1 ? '1 day' : `${days} days`;
  const hours = Math.round((end - start) / (60 * 60 * 1000));
  return hours === 1 ? '1 hour' : `${hours} hours`;
}

/** "ends in 3 days", "starts tomorrow", "ended 2 days ago" */
export function whenText(e, now = Date.now()) {
  const phase = phaseOf(e, now);
  const rel = (ms) => {
    const abs = Math.abs(ms);
    if (abs < 60 * 60 * 1000) return `${Math.max(1, Math.round(abs / 60000))} min`;
    if (abs < DAY) return `${Math.round(abs / (60 * 60 * 1000))} h`;
    const days = Math.round(abs / DAY);
    return days === 1 ? '1 day' : `${days} days`;
  };
  if (phase === 'upcoming') return `starts in ${rel(e.startAt - now)}`;
  if (phase === 'live') return `ends in ${rel(e.endAt - now)}`;
  if (phase === 'ended' || phase === 'finished') return `ended ${rel(now - e.endAt)} ago`;
  return '';
}

export function prizeText(e, { badges = {}, rewards = {} } = {}) {
  if (!e.prizeEnabled) return null;
  const who = e.prizeTopN === 1 ? 'The winner' : `Top ${e.prizeTopN}`;
  const what =
    e.prizeKind === 'badge'
      ? `the “${badges[e.prizeBadgeId]?.name ?? 'chosen'}” badge`
      : `the “${rewards[e.prizeRewardId]?.name ?? 'chosen'}” reward`;
  return `${who} ${e.prizeTopN === 1 ? 'gets' : 'get'} ${what}`;
}

// ---------- live data ----------
export function useEventsLive() {
  const live = useLiveQuery(() => collection(db, 'leaderboardEvents'), []);
  const events = useMemo(
    () =>
      live.docs
        .map(normalizeEvent)
        .sort((a, b) => (b.startAt?.getTime() ?? 0) - (a.startAt?.getTime() ?? 0)),
    [live.docs],
  );
  return { events, loading: live.loading, error: live.error };
}

/** The calculated standings for one event, live. */
export function useEventResults(eventId) {
  const [state, setState] = useState({ loading: true, error: null, results: null });
  useEffect(() => {
    if (!eventId) return undefined;
    setState({ loading: true, error: null, results: null });
    return onSnapshot(
      doc(db, 'leaderboardEventResults', eventId),
      (snap) => {
        const d = snap.exists() ? snap.data() : null;
        setState({
          loading: false,
          error: null,
          results: d && {
            final: d.final === true,
            calculatedAt: toDate(d.calculatedAt),
            participants: d.participants ?? 0,
            totalScore: d.totalScore ?? 0,
            truncated: d.truncated === true,
            rows: (Array.isArray(d.rows) ? d.rows : []).map((r) => ({ ...r, reachedAt: toDate(r.reachedAt) })),
            prizes: Array.isArray(d.prizes) ? d.prizes : [],
            prizesAwardedAt: toDate(d.prizesAwardedAt),
          },
        });
      },
      (error) => {
        console.warn('[event results]', error.code, error.message);
        setState({ loading: false, error, results: null });
      },
    );
  }, [eventId]);
  return state;
}

/** What still needs doing before the event can be published, or null. */
export function eventIssue(e, { now = Date.now(), questIds, badgeIds, rewardIds } = {}) {
  if (!e.startAt || !e.endAt) return 'Set the dates.';
  if (e.endAt <= e.startAt) return 'The end must be after the start.';
  if (e.status !== 'published' && e.endAt.getTime() <= now) return 'The end date has already passed.';
  if (e.scoring === 'challenges') {
    const valid = questIds ? e.questIds.filter((id) => questIds.has(id)) : e.questIds;
    if (valid.length === 0) return 'Choose at least one challenge.';
  }
  if (e.prizeEnabled) {
    if (e.prizeKind === 'badge' && (!e.prizeBadgeId || (badgeIds && !badgeIds.has(e.prizeBadgeId)))) return 'Choose the prize badge.';
    if (e.prizeKind === 'reward' && (!e.prizeRewardId || (rewardIds && !rewardIds.has(e.prizeRewardId)))) return 'Choose the prize reward.';
  }
  return null;
}
