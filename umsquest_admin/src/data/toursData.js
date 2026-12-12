import { useEffect, useMemo, useState } from 'react';
import { collection, doc, getDoc } from 'firebase/firestore';
import { db } from '../firebase';
import { useLiveQuery } from './useLive';
import { toDate } from './usersData';
import { msOf } from './translations';
import { TOUR_INTERESTS, closedNow } from './locationsData';

// ---------------------------------------------------------------------------
// Firestore shape: tours/{id}  (curated, themed sets of stops)
//   name, description (English; Malay in translations.ms { name, description }),
//   theme: a TOUR_THEMES key,
//   stopIds: string[] of location IDs. This is a SET: the app orders the stops
//            from each visitor's position, so it's saved sorted by ID and the
//            order means nothing,
//   startLocationId, endLocationId: a location ID or null (e.g. end at
//            EcoCampus to return a rented bike),
//   travelMode: 'walking' | 'cycling' (the suggested mode),
//   active: bool, displayOrder: number (lower first),
//   coverThumb (small base64 JPEG), hasCoverImage,
//   createdAt/By, updatedAt/By
// Full-size cover: tourImages/{id}.image (base64 JPEG), loaded on demand.
// Stops come from locations with touristHighlight (see locationsData.js).
// ---------------------------------------------------------------------------

export const TOUR_NAME_MAX = 80;
export const TOUR_DESCRIPTION_MAX = 300;
export const TOUR_MIN_STOPS = 2;
export const TOUR_MAX_STOPS = 30;

export const TOUR_THEMES = [
  { key: 'highlights', label: 'Campus highlights', ms: 'Sorotan Kampus' },
  ...TOUR_INTERESTS,
];
const THEME_BY_KEY = Object.fromEntries(TOUR_THEMES.map((t) => [t.key, t]));
export const themeLabel = (key) => THEME_BY_KEY[key]?.label ?? 'Campus highlights';

export const TRAVEL_MODES = [
  { key: 'walking', label: 'Walking', ms: 'Berjalan kaki', icon: '🚶' },
  { key: 'cycling', label: 'Cycling', ms: 'Berbasikal', icon: '🚲' },
];
const MODE_BY_KEY = Object.fromEntries(TRAVEL_MODES.map((m) => [m.key, m]));
export const travelModeOf = (key) => MODE_BY_KEY[key] ?? MODE_BY_KEY.walking;

const idOrNull = (v) => (typeof v === 'string' && v ? v : null);

export function normalizeTour(d) {
  return {
    id: d.id,
    name: d.name || 'Untitled tour',
    description: d.description ?? '',
    theme: THEME_BY_KEY[d.theme] ? d.theme : 'highlights',
    stopIds: Array.isArray(d.stopIds) ? [...new Set(d.stopIds.filter((x) => typeof x === 'string'))] : [],
    startLocationId: idOrNull(d.startLocationId),
    endLocationId: idOrNull(d.endLocationId),
    travelMode: MODE_BY_KEY[d.travelMode] ? d.travelMode : 'walking',
    // Only an explicit true counts: the app ignores anything else.
    active: d.active === true,
    displayOrder: typeof d.displayOrder === 'number' ? d.displayOrder : null,
    coverThumb: d.coverThumb ?? null,
    hasCoverImage: d.hasCoverImage === true,
    ms: msOf(d),
    createdAt: toDate(d.createdAt),
    updatedAt: toDate(d.updatedAt),
  };
}

const byOrder = (a, b) => (a.displayOrder ?? 9999) - (b.displayOrder ?? 9999) || a.name.localeCompare(b.name);

export function useTours() {
  const live = useLiveQuery(() => collection(db, 'tours'), []);
  const tours = useMemo(() => live.docs.map(normalizeTour).sort(byOrder), [live.docs]);
  return { tours, loading: live.loading, error: live.error };
}

export const nextTourOrder = (tours) => tours.reduce((max, t) => Math.max(max, t.displayOrder ?? 0), 0) + 1;

/** Full-size cover photo for one tour (only fetched when needed). */
export function useTourImage(tourId, hasCoverImage) {
  const [state, setState] = useState({ image: null, loading: false });
  useEffect(() => {
    if (!tourId || !hasCoverImage) {
      setState({ image: null, loading: false });
      return undefined;
    }
    let cancelled = false;
    setState({ image: null, loading: true });
    getDoc(doc(db, 'tourImages', tourId))
      .then((snap) => !cancelled && setState({ image: snap.exists() ? snap.data().image ?? null : null, loading: false }))
      .catch(() => !cancelled && setState({ image: null, loading: false }));
    return () => {
      cancelled = true;
    };
  }, [tourId, hasCoverImage]);
  return state;
}

/**
 * Why a stop can't be used by the app right now, or null when it's fine.
 * location: a normalized location, or undefined when it was deleted.
 */
export function stopProblem(location) {
  if (!location) return 'This location was deleted.';
  if (location.status !== 'active') return 'This location is hidden in the app (not active).';
  if (!location.touristHighlight) return 'This location is no longer included in visitor tours.';
  if (closedNow(location)) return 'This location is closed for now, so the app skips it.';
  return null;
}

/**
 * The tour's stops with their locations, the minutes at the stops the app
 * can use, and how many stops have a problem.
 */
export function tourSummary(tour, locationsById) {
  const stops = tour.stopIds.map((id) => ({ id, location: locationsById[id], problem: stopProblem(locationsById[id]) }));
  const usable = stops.filter((s) => !s.problem);
  return {
    stops,
    usableCount: usable.length,
    problemCount: stops.length - usable.length,
    visitMinutes: usable.reduce((sum, s) => sum + (s.location.visitMinutes ?? 0), 0),
  };
}

/** "45 min" or "1 h 20 min". */
export function formatMinutes(min) {
  if (!Number.isFinite(min)) return '—';
  if (min < 60) return `${min} min`;
  const h = Math.floor(min / 60);
  const m = min % 60;
  return m ? `${h} h ${m} min` : `${h} h`;
}

/** Problems with a tour before it's saved, by field ({} when it's fine). */
export function validateTour(values) {
  const errors = {};
  const name = (values.name ?? '').trim();
  if (!name) errors.name = 'Give the tour a name.';
  else if (name.length > TOUR_NAME_MAX) errors.name = `Keep the name under ${TOUR_NAME_MAX} characters.`;
  const description = (values.description ?? '').trim();
  if (!description) errors.description = 'Write a short description for visitors.';
  else if (description.length > TOUR_DESCRIPTION_MAX) errors.description = `Keep it under ${TOUR_DESCRIPTION_MAX} characters.`;
  if (!THEME_BY_KEY[values.theme]) errors.theme = 'Choose a theme.';
  if (!MODE_BY_KEY[values.travelMode]) errors.travelMode = 'Choose how visitors travel.';
  const stops = Array.isArray(values.stopIds) ? values.stopIds : [];
  if (stops.length < TOUR_MIN_STOPS) errors.stopIds = `Choose at least ${TOUR_MIN_STOPS} stops.`;
  else if (stops.length > TOUR_MAX_STOPS) errors.stopIds = `A tour can have at most ${TOUR_MAX_STOPS} stops.`;
  const order = Number(values.displayOrder);
  if (values.displayOrder === '' || !Number.isInteger(order) || order < 1 || order > 999) errors.displayOrder = 'A number from 1 to 999.';
  return errors;
}
