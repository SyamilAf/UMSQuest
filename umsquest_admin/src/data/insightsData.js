import { useCallback, useEffect, useState } from 'react';
import { Timestamp, collection, getDocs, query, where } from 'firebase/firestore';
import { db } from '../firebase';

const DAY = 24 * 60 * 60 * 1000;
const millis = (v) => (v?.toMillis ? v.toMillis() : v instanceof Date ? v.getTime() : null);
export const startOfDay = (d) => new Date(d.getFullYear(), d.getMonth(), d.getDate());
const dayKey = (d) => `${d.getFullYear()}-${d.getMonth() + 1}-${d.getDate()}`;

/**
 * Every quest completion with its time, from questProgress records whose
 * latest completion is on or after `since`. Each record keeps all of its
 * completions (with reward snapshots), so older completions are filtered
 * by their own time.
 */
export async function loadCompletionsSince(since) {
  const [progress, quests, locations] = await Promise.all([
    getDocs(query(collection(db, 'questProgress'), where('completedAt', '>=', Timestamp.fromDate(since)))),
    getDocs(collection(db, 'quests')),
    getDocs(collection(db, 'locations')),
  ]);
  const questsById = new Map(quests.docs.map((d) => [d.id, { id: d.id, ...d.data() }]));
  const locationsById = new Map(locations.docs.map((d) => [d.id, { id: d.id, ...d.data() }]));
  const from = since.getTime();
  const completions = [];
  for (const docSnap of progress.docs) {
    const p = docSnap.data();
    const quest = questsById.get(p.questId);
    const list =
      Array.isArray(p.completions) && p.completions.length > 0
        ? p.completions
        : p.completedAt
          ? [{ completedAt: p.completedAt, points: quest?.points ?? 0 }]
          : [];
    for (const c of list) {
      const at = millis(c.completedAt);
      if (at == null || at < from) continue;
      completions.push({
        at,
        userId: p.userId,
        questId: p.questId,
        questName: quest?.name ?? p.questName ?? 'Removed quest',
        locationId: quest?.locationId ?? null,
        locationName:
          (quest?.locationId && locationsById.get(quest.locationId)?.name) || quest?.locationName || null,
        points: Number(c.points) || 0,
        studentQuest: p.isStudentOnly ?? quest?.isStudentOnly ?? false,
      });
    }
  }
  return { completions, questsById, locationsById, recordsRead: progress.size };
}

/** Top entries of a count map, highest first. */
function top(map, n) {
  return [...map.values()].sort((a, b) => b.count - a.count || a.name.localeCompare(b.name)).slice(0, n);
}

/**
 * Quest activity for the last `days` days (today included), compared with the
 * `days` before that: completions and active players per day, totals, and the
 * most completed quests and busiest locations.
 */
export function useQuestActivity(days) {
  const [state, setState] = useState({ loading: true, error: null, data: null, refreshedAt: null });
  const [reloadKey, setReloadKey] = useState(0);

  useEffect(() => {
    let cancelled = false;
    setState((s) => ({ ...s, loading: true, error: null }));
    const today = startOfDay(new Date());
    const start = new Date(today.getFullYear(), today.getMonth(), today.getDate() - (days - 1));
    const prevStart = new Date(start.getFullYear(), start.getMonth(), start.getDate() - days);

    loadCompletionsSince(prevStart)
      .then(({ completions }) => {
        if (cancelled) return;
        const startMs = start.getTime();
        const current = completions.filter((c) => c.at >= startMs);
        const previous = completions.filter((c) => c.at < startMs);

        const daily = [];
        const byDay = new Map();
        for (let i = 0; i < days; i++) {
          const d = new Date(start.getFullYear(), start.getMonth(), start.getDate() + i);
          const row = { date: d, completions: 0, players: new Set() };
          daily.push(row);
          byDay.set(dayKey(d), row);
        }
        const quests = new Map();
        const locations = new Map();
        for (const c of current) {
          const row = byDay.get(dayKey(new Date(c.at)));
          if (row) {
            row.completions += 1;
            row.players.add(c.userId);
          }
          const q = quests.get(c.questId) ?? { id: c.questId, name: c.questName, count: 0, players: new Set() };
          q.count += 1;
          q.players.add(c.userId);
          quests.set(c.questId, q);
          if (c.locationId || c.locationName) {
            const key = c.locationId ?? `name:${c.locationName}`;
            const l = locations.get(key) ?? { id: c.locationId, name: c.locationName ?? 'Unknown', count: 0, players: new Set() };
            l.count += 1;
            l.players.add(c.userId);
            locations.set(key, l);
          }
        }

        setState({
          loading: false,
          error: null,
          refreshedAt: new Date(),
          data: {
            start,
            daily: daily.map((r) => ({ date: r.date, completions: r.completions, players: r.players.size })),
            total: current.length,
            players: new Set(current.map((c) => c.userId)).size,
            points: current.reduce((s, c) => s + c.points, 0),
            prevTotal: previous.length,
            prevPlayers: new Set(previous.map((c) => c.userId)).size,
            topQuests: top(quests, 5).map((q) => ({ ...q, players: q.players.size })),
            topLocations: top(locations, 5).map((l) => ({ ...l, players: l.players.size })),
          },
        });
      })
      .catch((error) => {
        console.warn('[quest activity]', error.code, error.message);
        if (!cancelled) setState({ loading: false, error, data: null, refreshedAt: null });
      });
    return () => {
      cancelled = true;
    };
  }, [days, reloadKey]);

  const refresh = useCallback(() => setReloadKey((k) => k + 1), []);
  return { ...state, refresh };
}

/** % change, or null when there's nothing to compare with. */
export function change(now, before) {
  if (!before) return null;
  return Math.round(((now - before) / before) * 100);
}

export { DAY };
