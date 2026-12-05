import { useMemo } from 'react';
import { collection } from 'firebase/firestore';
import { db } from '../firebase';
import { useLiveQuery } from './useLive';
import { toDate } from './usersData';

// ---------------------------------------------------------------------------
// Firestore shape: campusPaths/{id}
//   name, type: 'stairs' | 'footpath' | 'covered_walkway',
//   points: [{ lat, lng }, ...] (in walking order, at least 2),
//   lengthMeters (worked out from the points when saving),
//   active (only active shortcuts are used by the app), note (optional),
//   createdAt/By, updatedAt/By
// Walking shortcuts that Mapbox's map data is missing. The mobile app uses
// the active ones for its walking route options.
// ---------------------------------------------------------------------------

// `color` is the line on the admin maps; `chip` the list label's colours.
export const CAMPUS_PATH_TYPES = [
  { key: 'stairs', label: 'Stairs', icon: '🪜', color: '#f59e0b', chip: 'chip-warn' },
  { key: 'footpath', label: 'Footpath', icon: '🥾', color: '#16b97a', chip: 'chip-ok' },
  { key: 'covered_walkway', label: 'Covered walkway', icon: '☂️', color: '#3b82f6', chip: 'chip-student' },
];
const TYPE_BY_KEY = Object.fromEntries(CAMPUS_PATH_TYPES.map((t) => [t.key, t]));
export const pathTypeOf = (key) => TYPE_BY_KEY[key] ?? TYPE_BY_KEY.footpath;

/** Limits checked by the form and by firestore.rules. */
export const PATH_MIN_POINTS = 2;
export const PATH_MAX_POINTS = 500;
export const PATH_NAME_MAX = 80;
export const PATH_NOTE_MAX = 500;

const isCoord = (p) =>
  p != null &&
  typeof p.lat === 'number' &&
  typeof p.lng === 'number' &&
  Number.isFinite(p.lat) &&
  Number.isFinite(p.lng) &&
  Math.abs(p.lat) <= 90 &&
  Math.abs(p.lng) <= 180;

/** Distance in metres between two { lat, lng } points. */
export function pointDistance(a, b) {
  const R = 6371000;
  const toRad = (x) => (x * Math.PI) / 180;
  const dLat = toRad(b.lat - a.lat);
  const dLng = toRad(b.lng - a.lng);
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(toRad(a.lat)) * Math.cos(toRad(b.lat)) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(h));
}

/** Length of a path along its points, in metres. */
export function pathLength(points) {
  let total = 0;
  for (let i = 1; i < points.length; i++) total += pointDistance(points[i - 1], points[i]);
  return total;
}

// ---------------------------------------------------------------------------
// Connections. Shortcuts connect where they share a point with exactly the
// same coordinates (drawing snaps a point onto another shortcut's point), so
// nothing extra is stored: the points arrays say it all.
// ---------------------------------------------------------------------------

/** A new or dragged point joins another shortcut's point this close. */
export const SNAP_METERS = 5;

/** Same key for the same spot (saved points are rounded to 7 decimals). */
export const pointKey = (p) => `${p.lat.toFixed(7)},${p.lng.toFixed(7)}`;

const placeOf = (index, count) => (index === 0 ? 'start' : index === count - 1 ? 'end' : `point ${index + 1}`);

/**
 * The shortcuts [points] shares a point with, among [others]:
 * [{ id, name, active, at, on }], where `at` is the place on [points] and `on`
 * the place on the other shortcut ('start', 'end' or 'point 3').
 */
export function connectionsFor(points, others) {
  const where = new Map(points.map((p, i) => [pointKey(p), i]));
  const found = [];
  for (const other of others) {
    for (const [j, q] of other.points.entries()) {
      const i = where.get(pointKey(q));
      if (i === undefined) continue;
      found.push({ id: other.id, name: other.name, active: other.active, at: placeOf(i, points.length), on: placeOf(j, other.points.length) });
      break; // one entry per shortcut
    }
  }
  return found;
}

/** For each shortcut ID, the shortcuts it connects to (see connectionsFor). */
export function pathConnections(paths) {
  return Object.fromEntries(paths.map((p) => [p.id, connectionsFor(p.points, paths.filter((o) => o.id !== p.id))]));
}

/**
 * The points shared by two or more shortcuts (joins), and the ends that
 * aren't shared (loose ends): { joins: [{ lat, lng, ids }], ends: [{ lat, lng, id }] }.
 */
export function pathJoints(paths) {
  const byKey = new Map();
  for (const path of paths) {
    for (const p of path.points) {
      const key = pointKey(p);
      const spot = byKey.get(key) ?? { lat: p.lat, lng: p.lng, ids: new Set() };
      spot.ids.add(path.id);
      byKey.set(key, spot);
    }
  }
  const joins = [...byKey.values()].filter((s) => s.ids.size > 1).map((s) => ({ lat: s.lat, lng: s.lng, ids: [...s.ids] }));
  const ends = [];
  for (const path of paths) {
    if (path.points.length < 2) continue;
    for (const p of [path.points[0], path.points[path.points.length - 1]]) {
      if (byKey.get(pointKey(p)).ids.size === 1) ends.push({ lat: p.lat, lng: p.lng, id: path.id });
    }
  }
  return { joins, ends };
}

/** "85 m" or "1.2 km". */
export function formatPathLength(meters) {
  if (meters == null || !Number.isFinite(meters)) return '—';
  if (meters < 1000) return `${Math.round(meters)} m`;
  return `${(meters / 1000).toFixed(meters < 10000 ? 1 : 0)} km`;
}

export function normalizeCampusPath(d) {
  const points = Array.isArray(d.points) ? d.points.filter(isCoord).map((p) => ({ lat: p.lat, lng: p.lng })) : [];
  return {
    id: d.id,
    name: d.name || 'Untitled shortcut',
    type: TYPE_BY_KEY[d.type] ? d.type : 'footpath',
    points,
    lengthMeters: typeof d.lengthMeters === 'number' ? d.lengthMeters : pathLength(points),
    // Only an explicit true counts: the app ignores anything else.
    active: d.active === true,
    note: d.note ?? '',
    createdAt: toDate(d.createdAt),
    createdBy: d.createdBy ?? null,
    updatedAt: toDate(d.updatedAt),
    updatedBy: d.updatedBy ?? null,
  };
}

export function useCampusPaths() {
  const live = useLiveQuery(() => collection(db, 'campusPaths'), []);
  const paths = useMemo(
    () => live.docs.map(normalizeCampusPath).sort((a, b) => a.name.localeCompare(b.name)),
    [live.docs],
  );
  return { paths, loading: live.loading, error: live.error };
}

/**
 * Problems with a shortcut before it's saved, by field ({} when it's fine).
 * values: { name, type, points, note }
 */
export function validateCampusPath(values) {
  const errors = {};
  const name = (values.name ?? '').trim();
  if (!name) errors.name = 'Give the shortcut a name.';
  else if (name.length > PATH_NAME_MAX) errors.name = `Keep the name under ${PATH_NAME_MAX} characters.`;
  if (!TYPE_BY_KEY[values.type]) errors.type = 'Choose a type.';
  const points = Array.isArray(values.points) ? values.points : [];
  if (points.length < PATH_MIN_POINTS) errors.points = `Add at least ${PATH_MIN_POINTS} points on the map.`;
  else if (points.length > PATH_MAX_POINTS) errors.points = `A shortcut can have at most ${PATH_MAX_POINTS} points.`;
  else if (!points.every(isCoord)) errors.points = 'One of the points is not a valid position.';
  else if (pathLength(points) < 1) errors.points = 'The points are all in the same place.';
  if ((values.note ?? '').trim().length > PATH_NOTE_MAX) errors.note = `Keep the note under ${PATH_NOTE_MAX} characters.`;
  return errors;
}
