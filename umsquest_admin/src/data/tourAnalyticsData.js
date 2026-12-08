import { useCallback, useEffect, useState } from 'react';
import { collection, getDocs } from 'firebase/firestore';
import { db } from '../firebase';

// ---------------------------------------------------------------------------
// Campus Tours analytics, from tourProgress (written by the app, one record
// per tour a player starts):
//   userId, tourId (a curated tour's id, or 'custom' for a personal tour),
//   plannedStopIds[], visitedStopIds[], skippedStopIds[],
//   startedAt, completedAt, distanceMeters,
//   status: 'in_progress' | 'completed' | 'abandoned'
// A stop visit has no time of its own, so stop visits count towards the
// period in which their tour was started.
// ---------------------------------------------------------------------------

export const CUSTOM_TOUR = 'custom';

const millis = (v) => (v?.toMillis ? v.toMillis() : v instanceof Date ? v.getTime() : typeof v === 'number' ? v : null);
const ids = (v) => (Array.isArray(v) ? [...new Set(v.filter((x) => typeof x === 'string'))] : []);

export function normalizeTourProgress(d) {
  const completedAt = millis(d.completedAt);
  return {
    id: d.id,
    userId: d.userId ?? null,
    tourId: typeof d.tourId === 'string' && d.tourId ? d.tourId : CUSTOM_TOUR,
    plannedStopIds: ids(d.plannedStopIds),
    visitedStopIds: ids(d.visitedStopIds),
    skippedStopIds: ids(d.skippedStopIds),
    startedAt: millis(d.startedAt),
    completedAt,
    distanceMeters: typeof d.distanceMeters === 'number' && d.distanceMeters >= 0 ? d.distanceMeters : null,
    status: d.status === 'completed' || (d.status == null && completedAt != null) ? 'completed' : d.status ?? 'in_progress',
  };
}

// ---------- loading (read once and cached for 10 minutes, like questProgress) ----------
let cache = null;

/**
 * Every tourProgress record. blocked: true when the rules for tourProgress
 * aren't published yet (the rest of Insights still works).
 */
export function useTourProgressRecords() {
  const [state, setState] = useState({ loading: true, error: null, blocked: false, records: [] });
  const [reloadKey, setReloadKey] = useState(0);

  useEffect(() => {
    let cancelled = false;
    if (reloadKey === 0 && cache && Date.now() - cache.at < 10 * 60 * 1000) {
      setState({ loading: false, error: null, blocked: false, records: cache.records });
      return undefined;
    }
    setState((s) => ({ ...s, loading: true, error: null }));
    getDocs(collection(db, 'tourProgress'))
      .then((snap) => {
        const records = snap.docs.map((d) => normalizeTourProgress({ id: d.id, ...d.data() }));
        cache = { at: Date.now(), records };
        if (!cancelled) setState({ loading: false, error: null, blocked: false, records });
      })
      .catch((error) => {
        console.warn('[tour analytics]', error.code, error.message);
        if (!cancelled) setState({ loading: false, error, blocked: error?.code === 'permission-denied', records: [] });
      });
    return () => {
      cancelled = true;
    };
  }, [reloadKey]);

  const refresh = useCallback(() => setReloadKey((k) => k + 1), []);
  return { ...state, refresh };
}

/**
 * Tour figures for one date range.
 * tours: normalized curated tours; locations: normalized locations.
 */
export function computeTourAnalytics({ range, records, tours, locations }) {
  const start = range.start.getTime();
  const end = range.end.getTime();
  const inRange = (ms) => ms != null && ms >= start && ms < end;
  const tourName = new Map(tours.map((t) => [t.id, t.name]));

  const started = records.filter((r) => r.userId && inRange(r.startedAt));
  const completed = records.filter((r) => r.userId && r.status === 'completed' && inRange(r.completedAt));
  const finishedOfStarted = started.filter((r) => r.status === 'completed').length;

  // ---- by tour: each curated tour, then personal tours ----
  const perTour = new Map();
  const rowFor = (tourId) => {
    let row = perTour.get(tourId);
    if (!row) {
      row = {
        id: tourId,
        name: tourId === CUSTOM_TOUR ? 'Personal tours' : tourName.get(tourId) ?? 'Deleted tour',
        personal: tourId === CUSTOM_TOUR,
        curated: tourName.has(tourId),
        started: 0,
        completed: 0,
        players: new Set(),
      };
      perTour.set(tourId, row);
    }
    return row;
  };
  for (const r of started) {
    const row = rowFor(r.tourId);
    row.started += 1;
    row.players.add(r.userId);
  }
  for (const r of completed) rowFor(r.tourId).completed += 1;
  const tourRows = [...perTour.values()]
    .map((r) => ({ ...r, players: r.players.size }))
    .sort((a, b) => b.started - a.started || b.completed - a.completed || a.name.localeCompare(b.name));

  // ---- most visited tour stops (on tours started in the period) ----
  const locationById = new Map(locations.map((l) => [l.id, l]));
  const perStop = new Map();
  const stopFor = (id) => {
    let s = perStop.get(id);
    if (!s) {
      const l = locationById.get(id);
      s = { id, name: l?.name ?? 'Deleted location', category: l?.category, exists: !!l, visits: 0, visitors: new Set(), skips: 0 };
      perStop.set(id, s);
    }
    return s;
  };
  for (const r of started) {
    for (const id of r.visitedStopIds) {
      const s = stopFor(id);
      s.visits += 1;
      s.visitors.add(r.userId);
    }
    for (const id of r.skippedStopIds) stopFor(id).skips += 1;
  }
  const stopRows = [...perStop.values()]
    .map((s) => ({ ...s, visitors: s.visitors.size }))
    .sort((a, b) => b.visits - a.visits || b.visitors - a.visitors || a.name.localeCompare(b.name));

  const distance = completed.reduce((sum, r) => sum + (r.distanceMeters ?? 0), 0);

  return {
    started: started.length,
    starters: new Set(started.map((r) => r.userId)).size,
    completed: completed.length,
    completers: new Set(completed.map((r) => r.userId)).size,
    rate: started.length ? Math.round((finishedOfStarted / started.length) * 100) : null,
    distance,
    tourRows,
    stopRows,
    startedRecords: started,
  };
}

/** "850 m" or "12.4 km". */
export function formatDistance(meters) {
  if (!Number.isFinite(meters)) return '—';
  if (meters < 1000) return `${Math.round(meters)} m`;
  return `${(meters / 1000).toFixed(meters < 100000 ? 1 : 0)} km`;
}
