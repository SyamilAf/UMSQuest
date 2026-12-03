import { useCallback, useEffect, useMemo, useState } from 'react';
import { collection, getDocs } from 'firebase/firestore';
import { db } from '../firebase';
import { toDate, useUsers } from './usersData';

// The permanent leaderboards are built from leaderboardEntries: one small
// document per player that the app keeps up to date from that player's own
// completion records (see the app's LeaderboardService). Joined here with
// the users collection for account type, status, email and faculty.

export const BOARDS = [
  { key: 'general', label: 'General', title: 'General Leaderboard', scoreLabel: 'Total points' },
  { key: 'student', label: 'Student', title: 'Student Leaderboard', scoreLabel: 'Student points' },
];

export const PERIODS = [
  { key: 'all', label: 'All time' },
  { key: 'week', label: 'This week' },
  { key: 'month', label: 'This month' },
];

const pad = (n) => String(n).padStart(2, '0');
/** Same keys the app saves: the week's Monday ('2026-10-19') and the month ('2026-10'). */
export function periodKeys(now = new Date()) {
  const monday = new Date(now.getFullYear(), now.getMonth(), now.getDate() - ((now.getDay() + 6) % 7));
  return {
    week: `${monday.getFullYear()}-${pad(monday.getMonth() + 1)}-${pad(monday.getDate())}`,
    month: `${now.getFullYear()}-${pad(now.getMonth() + 1)}`,
  };
}

/** General leaderboard score for a period. Week/month points from an earlier period count as 0. */
export function periodScore(p, period, keys = periodKeys()) {
  if (period === 'week') return p.weekKey === keys.week ? p.weeklyPoints : 0;
  if (period === 'month') return p.monthKey === keys.month ? p.monthlyPoints : 0;
  return p.totalPoints;
}

const num = (v) => (typeof v === 'number' && Number.isFinite(v) ? v : 0);

/**
 * Sorts highest score first and gives each player a rank. Equal scores share
 * a rank (1, 2, 2, 4), so a tie never depends on who happened to load first.
 */
export function rankPlayers(players, scoreOf) {
  const sorted = players
    .map((p) => ({ ...p, score: scoreOf(p) }))
    .sort((a, b) => b.score - a.score || (b.quests ?? 0) - (a.quests ?? 0) || a.name.localeCompare(b.name));
  let rank = 0;
  return sorted.map((p, i) => {
    if (i === 0 || p.score !== sorted[i - 1].score) rank = i + 1;
    return { ...p, rank };
  });
}

export function boardStats(ranked) {
  const overall = ranked.reduce((sum, p) => sum + p.score, 0);
  return {
    ranked: ranked.length,
    top: ranked[0] ?? null,
    overall,
    average: ranked.length ? Math.round(overall / ranked.length) : 0,
  };
}

/** Read once, then again on Refresh (not streamed: the list can be large). */
function useEntries() {
  const [state, setState] = useState({ entries: [], loading: true, error: null, refreshedAt: null, refreshing: false });

  const load = useCallback(async () => {
    setState((s) => ({ ...s, refreshing: true }));
    try {
      const snap = await getDocs(collection(db, 'leaderboardEntries'));
      setState({
        entries: snap.docs.map((d) => ({ id: d.id, ...d.data() })),
        loading: false,
        error: null,
        refreshedAt: new Date(),
        refreshing: false,
      });
    } catch (error) {
      console.warn('[leaderboard]', error.code, error.message);
      setState((s) => ({ ...s, loading: false, error, refreshing: false }));
    }
  }, []);

  useEffect(() => {
    load();
  }, [load]);

  return { ...state, refresh: load };
}

/**
 * Both permanent leaderboards. Suspended, deleted, admin and guest accounts
 * are left out, the same as in the app.
 */
export function useLeaderboards(period = 'all') {
  const { users, loading: usersLoading, error: usersError } = useUsers();
  const entries = useEntries();

  const players = useMemo(() => {
    const byId = new Map(users.map((u) => [u.id, u]));
    const list = [];
    for (const e of entries.entries) {
      const u = byId.get(e.id);
      if (!u || u.accountStatus !== 'active') continue;
      if (u.isGuest) continue; // guests are ranked once they save their account
      list.push({
        id: e.id,
        name: u.displayName || e.displayName || 'Explorer',
        email: u.email,
        userType: u.userType,
        studentId: u.studentId,
        faculty: u.faculty,
        photoBase64: u.photoBase64 ?? e.photoBase64 ?? null,
        totalPoints: num(e.totalPoints),
        studentPoints: num(e.studentPoints),
        weeklyPoints: num(e.weeklyPoints),
        monthlyPoints: num(e.monthlyPoints),
        weekKey: e.weekKey ?? null,
        monthKey: e.monthKey ?? null,
        level: num(e.level) || 1,
        // Written by app versions from Leaderboard Stage 1 onwards.
        quests: typeof e.questsCompleted === 'number' ? e.questsCompleted : null,
        updatedAt: toDate(e.updatedAt),
      });
    }
    return list;
  }, [users, entries.entries]);

  const general = useMemo(() => {
    if (period === 'all') return rankPlayers(players, (p) => p.totalPoints);
    const keys = periodKeys();
    return rankPlayers(
      players.filter((p) => periodScore(p, period, keys) > 0),
      (p) => periodScore(p, period, keys),
    );
  }, [players, period]);
  // Ranks on the all-time board, for the player details.
  const generalAllTime = useMemo(
    () => (period === 'all' ? general : rankPlayers(players, (p) => p.totalPoints)),
    [players, period, general],
  );
  const student = useMemo(
    () => rankPlayers(players.filter((p) => p.userType === 'student'), (p) => p.studentPoints),
    [players],
  );

  return {
    general,
    generalAllTime,
    student,
    loading: usersLoading || entries.loading,
    error: usersError || entries.error,
    refreshedAt: entries.refreshedAt,
    refreshing: entries.refreshing,
    refresh: entries.refresh,
  };
}

/**
 * Every completion behind a player's points, from their questProgress
 * records -- the same snapshots the app adds up, so these always match what
 * the player earned even if a quest was edited later.
 *
 * completedQuests: from useUserDetails(); quests: raw quest docs by ID.
 */
export function pointsHistory(completedQuests, quests) {
  const byQuest = [];
  const timeline = [];
  for (const q of completedQuests) {
    const quest = quests[q.questId];
    const name = quest?.name || quest?.title || q.questName || 'Removed quest';
    const studentQuest = q.isStudentOnly ?? quest?.isStudentOnly ?? false;
    // Records from before snapshots: one completion at the quest's points.
    const list = q.completions?.length
      ? q.completions.map((c) => ({ at: toDate(c.completedAt), points: num(c.points), xp: num(c.xp) }))
      : quest
        ? [{ at: q.at, points: num(quest.points), xp: num(quest.xpReward), legacy: true }]
        : [];
    if (list.length === 0) continue;

    const completions = list.map((c) => ({ ...c, questId: q.questId, name, mode: quest?.mode ?? null, studentQuest }));
    completions.sort((a, b) => (b.at?.getTime() ?? 0) - (a.at?.getTime() ?? 0));
    timeline.push(...completions);
    byQuest.push({
      questId: q.questId,
      name,
      mode: quest?.mode ?? null,
      studentQuest,
      removed: !quest,
      count: completions.length,
      points: completions.reduce((s, c) => s + c.points, 0),
      last: completions[0].at,
      completions,
    });
  }
  byQuest.sort((a, b) => b.points - a.points || (b.last?.getTime() ?? 0) - (a.last?.getTime() ?? 0));
  timeline.sort((a, b) => (b.at?.getTime() ?? 0) - (a.at?.getTime() ?? 0));
  const total = timeline.reduce((s, c) => s + c.points, 0);
  const studentTotal = timeline.reduce((s, c) => s + (c.studentQuest ? c.points : 0), 0);
  return { byQuest, timeline, total, studentTotal };
}
