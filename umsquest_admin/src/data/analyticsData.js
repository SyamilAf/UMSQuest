import { useCallback, useEffect, useState } from 'react';
import { collection, getDocs } from 'firebase/firestore';
import { db } from '../firebase';

// Analytics & Reports. Everything is worked out in the browser from the
// real records: users, questProgress (every completion with its time and
// points snapshot, quiz tries and exploration starts), quests, locations
// and feedback. Nothing here is estimated or sample data.

const DAY = 24 * 60 * 60 * 1000;
const millis = (v) => (v?.toMillis ? v.toMillis() : v instanceof Date ? v.getTime() : typeof v === 'number' ? v : null);
const dayStart = (d) => new Date(d.getFullYear(), d.getMonth(), d.getDate());
const dayKey = (ms) => {
  const d = new Date(ms);
  return `${d.getFullYear()}-${d.getMonth() + 1}-${d.getDate()}`;
};

export const RANGE_PRESETS = [
  { value: '7', label: '7 days' },
  { value: '30', label: '30 days' },
  { value: '90', label: '90 days' },
  { value: 'month', label: 'This month' },
  { value: 'custom', label: 'Custom' },
];

/** { start, end } (end exclusive) for a preset, or for custom 'YYYY-MM-DD' dates. */
export function rangeFor(preset, from, to) {
  const today = dayStart(new Date());
  const tomorrow = new Date(today.getFullYear(), today.getMonth(), today.getDate() + 1);
  if (preset === 'month') return { start: new Date(today.getFullYear(), today.getMonth(), 1), end: tomorrow };
  if (preset === 'custom') {
    const s = from ? new Date(`${from}T00:00`) : null;
    const e = to ? new Date(`${to}T00:00`) : null;
    if (!s || !e || Number.isNaN(s.getTime()) || Number.isNaN(e.getTime()) || e < s) return null;
    return { start: s, end: new Date(e.getFullYear(), e.getMonth(), e.getDate() + 1) };
  }
  const days = Number(preset) || 30;
  return { start: new Date(today.getFullYear(), today.getMonth(), today.getDate() - (days - 1)), end: tomorrow };
}

export function rangeLabel(range) {
  if (!range) return '';
  const last = new Date(range.end.getTime() - DAY);
  const opts = { day: 'numeric', month: 'short', year: 'numeric' };
  return `${range.start.toLocaleDateString('en-MY', opts)} – ${last.toLocaleDateString('en-MY', opts)}`;
}

// ---------- loading (questProgress is read once and cached for 10 minutes) ----------
let progressCache = null;

export function useProgressRecords() {
  const [state, setState] = useState({ loading: true, error: null, records: [], loadedAt: null });
  const [reloadKey, setReloadKey] = useState(0);

  useEffect(() => {
    let cancelled = false;
    const fresh = progressCache && reloadKey === 0 && Date.now() - progressCache.at < 10 * 60 * 1000;
    if (fresh) {
      setState({ loading: false, error: null, records: progressCache.records, loadedAt: new Date(progressCache.at) });
      return undefined;
    }
    setState((s) => ({ ...s, loading: true, error: null }));
    getDocs(collection(db, 'questProgress'))
      .then((snap) => {
        const records = snap.docs.map((d) => d.data());
        progressCache = { at: Date.now(), records };
        if (!cancelled) setState({ loading: false, error: null, records, loadedAt: new Date() });
      })
      .catch((error) => {
        console.warn('[analytics]', error.code, error.message);
        if (!cancelled) setState((s) => ({ ...s, loading: false, error }));
      });
    return () => {
      cancelled = true;
    };
  }, [reloadKey]);

  const refresh = useCallback(() => setReloadKey((k) => k + 1), []);
  return { ...state, refresh };
}

const STOP = new Set(
  'the a an and or but to of in on at for with is it this that was were be been are i my me we our you your they them it\'s its not no can cant can\'t do does did dont don\'t when what which there here have has had from as by so if very just also too please would could should will app umsquest quest quests would like more some any get got one all out up about after before again then than every far away still really tried times kept saying being right now day even much many keep sometimes always never into because while where who how why'.split(
    ' ',
  ),
);

/**
 * The whole analysis for one date range.
 * users: from useUsers(); quests/locations: normalized; feedback: normalized.
 */
export function computeAnalytics({ range, users, records, quests, locations, feedback }) {
  const start = range.start.getTime();
  const end = range.end.getTime();
  const inRange = (ms) => ms != null && ms >= start && ms < end;
  const questsById = new Map(quests.map((q) => [q.id, q]));
  const usersById = new Map(users.map((u) => [u.id, u]));
  const players = users.filter((u) => u.accountStatus !== 'deleted');

  // ---- every completion and start ----
  const completions = []; // { at, userId, questId, points }
  const starts = []; // { at, userId, questId }
  const firstCompletion = new Map(); // userId -> earliest completion time ever
  for (const p of records) {
    if (!p.userId || !p.questId) continue;
    const quest = questsById.get(p.questId);
    const list =
      Array.isArray(p.completions) && p.completions.length > 0
        ? p.completions.map((c) => ({ at: millis(c.completedAt), points: Number(c.points) || 0 }))
        : p.isCompleted === true || p.completedAt
          ? [{ at: millis(p.completedAt), points: quest?.points ?? 0 }]
          : [];
    for (const c of list) {
      if (c.at == null) continue;
      completions.push({ at: c.at, userId: p.userId, questId: p.questId, points: c.points });
      const prev = firstCompletion.get(p.userId);
      if (prev == null || c.at < prev) firstCompletion.set(p.userId, c.at);
    }
    const s = millis(p.startedAt);
    if (s != null) starts.push({ at: s, userId: p.userId, questId: p.questId });
    if (Array.isArray(p.quizAttempts)) {
      for (const a of p.quizAttempts) {
        const at = millis(a?.startedAt);
        if (at != null) starts.push({ at, userId: p.userId, questId: p.questId, quiz: true, passed: a.passed === true, finished: a.finishedAt != null });
      }
    }
  }
  const periodCompletions = completions.filter((c) => inRange(c.at));
  const periodStarts = starts.filter((s) => inRange(s.at));

  // ---- user engagement ----
  // Three groups: students, external (registered visitors) and guests
  // ("Play as Guest", isGuest). Guests count in every activity figure; a guest
  // who has saved their account counts as external from then on.
  const groupOfUser = (u) => (u?.isGuest ? 'guest' : u?.userType === 'student' ? 'student' : 'external');
  const groupOf = (id) => groupOfUser(usersById.get(id));
  const countGroup = (list, group) => list.filter((u) => groupOfUser(u) === group).length;
  const activeIds = new Set(periodCompletions.map((c) => c.userId));
  const returningIds = [...activeIds].filter((id) => (firstCompletion.get(id) ?? Infinity) < start);
  const newAccounts = players.filter((u) => inRange(u.createdAt?.getTime()));
  const newUsers = newAccounts.filter((u) => !u.isGuest);
  const registeredUsers = players.filter((u) => !u.isGuest);

  // Guests who saved their account (linked Google or email) in the period,
  // out of every guest account that existed during it: started before the
  // period ended and not already saved before it began.
  const savedInPeriod = players.filter((u) => inRange(u.convertedFromGuestAt?.getTime()));
  const guestPool = players.filter((u) => {
    const created = u.createdAt?.getTime();
    if (created != null && created >= end) return false;
    if (u.isGuest) return true;
    const saved = u.convertedFromGuestAt?.getTime();
    return saved != null && saved >= start;
  });

  const engagement = {
    accounts: players.length,
    registered: registeredUsers.length,
    students: countGroup(players, 'student'),
    external: countGroup(players, 'external'),
    guests: countGroup(players, 'guest'),
    newUsers: newUsers.length,
    newStudents: countGroup(newAccounts, 'student'),
    newExternal: countGroup(newAccounts, 'external'),
    newGuests: countGroup(newAccounts, 'guest'),
    guestsSaved: savedInPeriod.length,
    guestPool: guestPool.length,
    active: activeIds.size,
    activeStudents: [...activeIds].filter((id) => groupOf(id) === 'student').length,
    activeExternal: [...activeIds].filter((id) => groupOf(id) === 'external').length,
    activeGuests: [...activeIds].filter((id) => groupOf(id) === 'guest').length,
    returning: returningIds.length,
    firstTime: activeIds.size - returningIds.length,
    seen: players.filter((u) => inRange(u.lastSignInAt?.getTime())).length,
    perActive: activeIds.size ? periodCompletions.length / activeIds.size : 0,
  };

  // ---- daily ----
  const daily = [];
  const byDay = new Map();
  for (let t = new Date(range.start); t.getTime() < end; t = new Date(t.getFullYear(), t.getMonth(), t.getDate() + 1)) {
    const row = { date: t, completions: 0, playersSet: new Set(), signups: 0, feedback: 0 };
    daily.push(row);
    byDay.set(dayKey(t.getTime()), row);
  }
  for (const c of periodCompletions) {
    const row = byDay.get(dayKey(c.at));
    if (row) {
      row.completions += 1;
      row.playersSet.add(c.userId);
    }
  }
  for (const u of newUsers) {
    // registered sign-ups only; guests are counted in "Joined in this period"
    const row = byDay.get(dayKey(u.createdAt.getTime()));
    if (row) row.signups += 1;
  }
  const periodFeedback = feedback.filter((f) => inRange(f.createdAt?.getTime()));
  for (const f of periodFeedback) {
    const row = byDay.get(dayKey(f.createdAt.getTime()));
    if (row) row.feedback += 1;
  }

  // ---- quest performance ----
  const perQuest = new Map();
  const statFor = (id) => {
    let s = perQuest.get(id);
    if (!s) {
      const q = questsById.get(id);
      s = {
        id,
        name: q?.name ?? 'Removed quest',
        mode: q?.mode ?? null,
        category: q?.category ?? null,
        status: q?.status ?? 'removed',
        isStudentOnly: q?.isStudentOnly ?? false,
        locationId: q?.locationId ?? null,
        completions: 0,
        points: 0,
        completers: new Set(),
        starters: new Set(),
        quizTries: 0,
        quizPasses: 0,
      };
      perQuest.set(id, s);
    }
    return s;
  };
  quests.filter((q) => q.status === 'active').forEach((q) => statFor(q.id));
  for (const c of periodCompletions) {
    const s = statFor(c.questId);
    s.completions += 1;
    s.points += c.points;
    s.completers.add(c.userId);
    s.starters.add(c.userId);
  }
  for (const st of periodStarts) {
    const s = statFor(st.questId);
    s.starters.add(st.userId);
    if (st.quiz && st.finished) {
      s.quizTries += 1;
      if (st.passed) s.quizPasses += 1;
    }
  }
  const questRows = [...perQuest.values()].map((s) => ({
    ...s,
    completers: s.completers.size,
    starters: s.starters.size,
    rate: s.starters.size ? Math.round((s.completers.size / s.starters.size) * 100) : null,
    // GPS and photo quests are only recorded once finished, so they have no separate "started".
    tracksStarts: s.mode === 'explore' || s.mode === 'quiz',
  }));
  const tracked = questRows.filter((q) => q.tracksStarts && q.starters > 0);
  const startersSum = tracked.reduce((s, q) => s + q.starters, 0);
  const completersSum = tracked.reduce((s, q) => s + q.completers, 0);
  const questPerf = {
    rows: questRows,
    completions: periodCompletions.length,
    points: periodCompletions.reduce((s, c) => s + c.points, 0),
    played: questRows.filter((q) => q.completions > 0 || q.starters > 0).length,
    activeQuests: quests.filter((q) => q.status === 'active').length,
    rate: startersSum ? Math.round((completersSum / startersSum) * 100) : null,
    top: [...questRows].filter((q) => q.completions > 0).sort((a, b) => b.completions - a.completions || b.completers - a.completers).slice(0, 5),
    low: [...questRows]
      .filter((q) => q.status === 'active')
      .sort((a, b) => a.completions - b.completions || (a.rate ?? 101) - (b.rate ?? 101) || a.name.localeCompare(b.name))
      .slice(0, 5),
  };

  // ---- location popularity (verified = GPS check-in, photo or exploration finished there) ----
  const perLocation = new Map(
    locations.map((l) => [l.id, { id: l.id, name: l.name, category: l.category, status: l.status, visits: 0, visitors: new Set(), quests: 0 }]),
  );
  for (const q of quests) {
    if (q.locationId && perLocation.has(q.locationId)) perLocation.get(q.locationId).quests += 1;
  }
  for (const c of periodCompletions) {
    const q = questsById.get(c.questId);
    if (!q?.locationId || q.mode === 'quiz') continue;
    const l = perLocation.get(q.locationId);
    if (!l) continue;
    l.visits += 1;
    l.visitors.add(c.userId);
  }
  const locationRows = [...perLocation.values()]
    .map((l) => ({ ...l, visitors: l.visitors.size }))
    .sort((a, b) => b.visits - a.visits || b.visitors - a.visitors || a.name.localeCompare(b.name));

  // ---- feedback analysis ----
  const rated = periodFeedback.filter((f) => f.rating != null);
  const resolved = periodFeedback.filter((f) => f.status === 'Resolved');
  const resolveTimes = resolved
    .map((f) => {
      const done = [...f.statusHistory].reverse().find((h) => h.status === 'Resolved')?.at;
      return done && f.createdAt ? done.getTime() - f.createdAt.getTime() : null;
    })
    .filter((ms) => ms != null && ms >= 0);
  const related = new Map();
  for (const f of periodFeedback) {
    for (const [key, name, kind] of [
      [f.relatedQuestId ?? f.relatedQuestName, f.relatedQuestName, 'quest'],
      [f.relatedLocationId ?? f.relatedLocationName, f.relatedLocationName, 'location'],
    ]) {
      if (!key) continue;
      const k = `${kind}:${key}`;
      const r = related.get(k) ?? { kind, id: kind === 'quest' ? f.relatedQuestId : f.relatedLocationId, name: name ?? 'Unknown', count: 0, open: 0 };
      r.count += 1;
      if (f.status !== 'Resolved') r.open += 1;
      related.set(k, r);
    }
  }
  const words = new Map();
  for (const f of periodFeedback) {
    if (!['bug', 'quest', 'location'].includes(f.type)) continue;
    const seen = new Set(
      `${f.title} ${f.message}`
        .toLowerCase()
        .replace(/[^a-z0-9\s'-]/g, ' ')
        .split(/\s+/)
        .map((w) => w.replace(/^['-]+|['-]+$/g, ''))
        .filter((w) => w.length > 2 && !STOP.has(w) && !/^\d+$/.test(w)),
    );
    seen.forEach((w) => words.set(w, (words.get(w) ?? 0) + 1));
  }
  const feedbackStats = {
    items: periodFeedback,
    total: periodFeedback.length,
    avg: rated.length ? rated.reduce((s, f) => s + f.rating, 0) / rated.length : null,
    ratings: rated.length,
    distribution: [5, 4, 3, 2, 1].map((n) => ({ stars: n, count: rated.filter((f) => f.rating === n).length })),
    byStatus: ['New', 'Reviewed', 'In Progress', 'Resolved'].map((s) => ({ status: s, count: periodFeedback.filter((f) => f.status === s).length })),
    resolvedPct: periodFeedback.length ? Math.round((resolved.length / periodFeedback.length) * 100) : null,
    avgResolveMs: resolveTimes.length ? resolveTimes.reduce((a, b) => a + b, 0) / resolveTimes.length : null,
    recurring: [...related.values()].filter((r) => r.count >= 2).sort((a, b) => b.count - a.count).slice(0, 6),
    words: [...words.entries()]
      .filter(([, n]) => n >= 2)
      .sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]))
      .slice(0, 12)
      .map(([word, count]) => ({ word, count })),
  };

  return {
    range,
    engagement,
    daily: daily.map((r) => ({ date: r.date, completions: r.completions, players: r.playersSet.size, signups: r.signups, feedback: r.feedback })),
    questPerf,
    locationRows,
    feedbackStats,
    activeIds,
    returningIds: new Set(returningIds),
    periodCompletions,
  };
}

export function durationText(ms) {
  if (ms == null) return '—';
  const hours = ms / (60 * 60 * 1000);
  if (hours < 1) return `${Math.max(1, Math.round(ms / 60000))} min`;
  if (hours < 48) return `${Math.round(hours)} h`;
  return `${Math.round(hours / 24)} days`;
}
