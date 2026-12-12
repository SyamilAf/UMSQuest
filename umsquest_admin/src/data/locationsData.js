import { useEffect, useMemo, useState } from 'react';
import { collection, doc, getDoc } from 'firebase/firestore';
import { db } from '../firebase';
import { useLiveQuery } from './useLive';
import { toDate } from './usersData';
import { extraHoursOf } from './openingHours';
import { msOf } from './translations';

// ---------------------------------------------------------------------------
// Firestore shape: locations/{id}
//   name, category, description (short), fullDescription,
//   latitude, longitude, address, tags[],
//   openingHours, openingHoursLabel, extraHours[] (see openingHours.js),
//   temporarilyClosed, closureNote, reopensOn 'YYYY-MM-DD' or '' (closed for now: still shown,
//   marked closed, left out of tours; open again from reopensOn, campus time),
//   status: 'draft' | 'active' | 'inactive', isActive (= status === 'active'),
//   coverThumb (small base64 JPEG), hasCoverImage, galleryCount, type: 'landmark',
//   touristHighlight, tourPriority, visitMinutes, isEntryPoint, interests[] (Campus Tours, below),
//   createdAt/By, updatedAt/By
// Full-size photo: locationImages/{id}.image (base64 JPEG), loaded on demand.
// `description` stays the short text, because the current app already shows it.
// Bahasa Melayu (optional): translations.ms { name, description, fullDescription,
// address, openingHours, openingHoursLabel, extraHours[], closureNote, tags[] } (see translations.js).
// ---------------------------------------------------------------------------

export const LOCATION_CATEGORIES = [
  { key: 'landmark', label: 'Landmark', icon: '🏛️' },
  { key: 'cultural', label: 'Religious & Cultural', icon: '🕌' },
  { key: 'academic', label: 'Academic & Administrative', icon: '🎓' },
  { key: 'museum', label: 'Museum & Education', icon: '🐠' },
  { key: 'nature', label: 'Nature & Outdoor', icon: '🌿' },
  { key: 'sports', label: 'Sports & Recreation', icon: '🏟️' },
  { key: 'dining', label: 'Food & Dining', icon: '🍜' },
  { key: 'facilities', label: 'Facilities & Services', icon: '🏢' },
];
const CATEGORY_BY_KEY = Object.fromEntries(LOCATION_CATEGORIES.map((c) => [c.key, c]));
export const categoryOf = (key) => CATEGORY_BY_KEY[key] ?? CATEGORY_BY_KEY.landmark;

export const SUGGESTED_TAGS = [
  'EcoCampus',
  'Photo Spot',
  'Historic',
  'Iconic View',
  'Family Friendly',
  'Wheelchair Accessible',
  'Indoor',
  'Outdoor',
  'Free Entry',
  'Bike Rental', // the app's Bike mode suggests these places (name must match)
];

export const STATUS_LABEL = { active: 'Active', draft: 'Draft', inactive: 'Inactive' };

// ---------------------------------------------------------------------------
// Campus Tours (on locations/{id}). The app builds each visitor's tour from
// their GPS position, time budget and interests; admins only choose which
// places are tour-worthy. The app decides the order.
//   touristHighlight: bool        include this place in visitor tours
//   tourPriority: 'must_see' | 'recommended' | 'optional'
//   visitMinutes: number          typical time spent there
//   isEntryPoint: bool            a good place to start (independent of touristHighlight)
//   interests: string[]           codes from TOUR_INTERESTS
// Missing fields = not in tours. The labels are fixed codes with built-in
// Malay (like categories), so nothing goes in translations.ms for them.
// ---------------------------------------------------------------------------

export const TOUR_PRIORITIES = [
  { key: 'must_see', label: 'Must see', ms: 'Wajib dilawati', hint: 'Every tour that has time for it includes this place.' },
  { key: 'recommended', label: 'Recommended', ms: 'Disyorkan', hint: 'Included when it fits the visitor’s time and interests.' },
  { key: 'optional', label: 'Optional', ms: 'Pilihan', hint: 'Only added when there’s time left over.' },
];
export const TOUR_PRIORITY_LABEL = Object.fromEntries(TOUR_PRIORITIES.map((p) => [p.key, p.label]));
export const DEFAULT_TOUR_PRIORITY = 'recommended';

export const TOUR_INTERESTS = [
  { key: 'nature', label: 'Nature', ms: 'Alam Semula Jadi' },
  { key: 'heritage', label: 'Heritage & Culture', ms: 'Warisan & Budaya' },
  { key: 'architecture', label: 'Architecture', ms: 'Seni Bina' },
  { key: 'food', label: 'Food', ms: 'Makanan' },
  { key: 'views', label: 'Views & Photos', ms: 'Pemandangan' },
  { key: 'learning', label: 'Learning', ms: 'Pembelajaran' },
];
const INTEREST_KEYS = TOUR_INTERESTS.map((i) => i.key);
export const TOUR_INTEREST_LABEL = Object.fromEntries(TOUR_INTERESTS.map((i) => [i.key, i.label]));

export const VISIT_MINUTES_DEFAULT = 15;
export const VISIT_MINUTES_MAX = 180;
export const VISIT_MINUTES_PRESETS = [10, 15, 20, 30];

// Interests that a location's category or tags already suggest.
const INTEREST_FROM_CATEGORY = { nature: 'nature', cultural: 'heritage', museum: 'learning', dining: 'food' };
const INTEREST_FROM_TAG = { EcoCampus: 'nature', Historic: 'heritage', 'Iconic View': 'views', 'Photo Spot': 'views' };

/** Interest codes suggested by the category and tags, in list order. */
export function suggestedInterests(category, tags = []) {
  const found = new Set([INTEREST_FROM_CATEGORY[category], ...tags.map((t) => INTEREST_FROM_TAG[t])]);
  return INTEREST_KEYS.filter((k) => found.has(k));
}

// UMS campus centre (between the Chancellery and the Clock Tower).
export const CAMPUS_CENTER = { latitude: 6.0353, longitude: 116.1199 };

/** The 5 landmarks that were hard-coded in the mobile app (lib/data/campus_locations.dart). */
export const BUILT_IN_LANDMARKS = [
  {
    id: 'ums_mosque',
    name: 'UMS Mosque',
    category: 'cultural',
    description:
      'Masjid Universiti Malaysia Sabah -- known locally as the "Pink Mosque" for its distinctive domes, and a popular campus landmark.',
    latitude: 6.038011166809423,
    longitude: 116.12515568186274,
  },
  {
    id: 'chancellor_hall',
    name: 'Chancellor Hall',
    category: 'landmark',
    description:
      'A gong-inspired hall with seating for 5,000, used for convocation, oath-taking, and other major university ceremonies.',
    latitude: 6.036474695325111,
    longitude: 116.11855911532922,
  },
  {
    id: 'chancellery_building',
    name: 'Chancellery Building',
    category: 'academic',
    description:
      'Also known as the Twin Tower among the UMS community, sitting atop UMS hill. Home to the Chancellery, Registrar, and Bursar departments.',
    latitude: 6.036296520427106,
    longitude: 116.11559860429799,
  },
  {
    id: 'clock_tower',
    name: 'Clock Tower',
    category: 'landmark',
    description: 'An iconic tower greeting every visitor at the main campus entrance roundabout.',
    latitude: 6.0347334584184535,
    longitude: 116.11969165522035,
  },
  {
    id: 'ums_library',
    name: 'UMS Library',
    category: 'academic',
    description: "Perpustakaan UMS, the university's main library.",
    latitude: 6.033997270665379,
    longitude: 116.11805014335927,
  },
];

const DAY = /^\d{4}-\d{2}-\d{2}$/;

/** Today's date on campus (UTC+8), as 'YYYY-MM-DD'. */
export const campusToday = () => new Date(Date.now() + 8 * 3600 * 1000).toISOString().slice(0, 10);

/** The day after 'YYYY-MM-DD'. */
export function nextDay(day) {
  const d = new Date(`${day}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + 1);
  return d.toISOString().slice(0, 10);
}

/** Closed for now today: switched on, and its reopening day (if any) hasn't come. */
export const closedNow = (l) => l.temporarilyClosed === true && (!l.reopensOn || l.reopensOn > campusToday());

const MONTHS = { en: ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'], ms: ['Jan', 'Feb', 'Mac', 'Apr', 'Mei', 'Jun', 'Jul', 'Ogo', 'Sep', 'Okt', 'Nov', 'Dis'] };
const MONTHS_LONG = {
  en: ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'],
  ms: ['Januari', 'Februari', 'Mac', 'April', 'Mei', 'Jun', 'Julai', 'Ogos', 'September', 'Oktober', 'November', 'Disember'],
};

/** '2027-03-01' -> '1 Mar 2027' (long: '1 March 2027', as the app writes it). */
export function formatDay(day, { lang = 'en', long = false } = {}) {
  if (!day || !DAY.test(day)) return '';
  const [y, m, d] = day.split('-').map(Number);
  return `${d} ${(long ? MONTHS_LONG : MONTHS)[lang][m - 1]} ${y}`;
}

export function normalizeLocation(d) {
  // Older documents (created before this module) have no status: the app
  // already shows them, so they count as active unless isActive is false.
  const status = ['draft', 'active', 'inactive'].includes(d.status)
    ? d.status
    : d.isActive === false
      ? 'inactive'
      : 'active';
  return {
    id: d.id,
    name: d.name || 'Untitled location',
    category: CATEGORY_BY_KEY[d.category] ? d.category : 'landmark',
    description: d.description ?? '',
    fullDescription: d.fullDescription ?? '',
    latitude: typeof d.latitude === 'number' ? d.latitude : null,
    longitude: typeof d.longitude === 'number' ? d.longitude : null,
    address: d.address ?? '',
    openingHours: d.openingHours ?? '',
    openingHoursLabel: d.openingHoursLabel ?? '',
    extraHours: extraHoursOf(d),
    temporarilyClosed: d.temporarilyClosed === true,
    closureNote: typeof d.closureNote === 'string' ? d.closureNote : '',
    reopensOn: typeof d.reopensOn === 'string' && DAY.test(d.reopensOn) ? d.reopensOn : '',
    tags: Array.isArray(d.tags) ? d.tags : [],
    touristHighlight: d.touristHighlight === true,
    tourPriority: TOUR_PRIORITY_LABEL[d.tourPriority] ? d.tourPriority : DEFAULT_TOUR_PRIORITY,
    visitMinutes: typeof d.visitMinutes === 'number' && d.visitMinutes > 0 ? d.visitMinutes : null,
    isEntryPoint: d.isEntryPoint === true,
    interests: Array.isArray(d.interests) ? INTEREST_KEYS.filter((k) => d.interests.includes(k)) : [],
    status,
    coverThumb: d.coverThumb ?? null,
    hasCoverImage: d.hasCoverImage === true,
    galleryCount: typeof d.galleryCount === 'number' ? d.galleryCount : 0,
    ms: msOf(d),
    createdAt: toDate(d.createdAt),
    updatedAt: toDate(d.updatedAt),
  };
}

export function useLocations() {
  const live = useLiveQuery(() => collection(db, 'locations'), []);
  const locations = useMemo(
    () => live.docs.map(normalizeLocation).sort((a, b) => a.name.localeCompare(b.name)),
    [live.docs],
  );
  return { locations, loading: live.loading, error: live.error };
}

export function useQuests() {
  return useLiveQuery(() => collection(db, 'quests'), []);
}

/** Distance in metres between two lat/lng points. */
export function distanceMeters(a, b) {
  const R = 6371000;
  const toRad = (x) => (x * Math.PI) / 180;
  const dLat = toRad(b.latitude - a.latitude);
  const dLng = toRad(b.longitude - a.longitude);
  const h =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(a.latitude)) * Math.cos(toRad(b.latitude)) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(h));
}

const sameName = (a, b) => (a ?? '').trim().toLowerCase() === (b ?? '').trim().toLowerCase();

/**
 * Quests that use this location. Quests created by the Quest module store a
 * locationId. Older quests only have their own coordinates and locationName,
 * so those match by name or by being within 100 m (the app's GPS radius).
 */
export function questsForLocation(location, quests) {
  return quests.filter((q) => {
    if (Array.isArray(q.checkpoints) && q.checkpoints.some((c) => c.locationId === location.id)) return true;
    if (q.locationId) return q.locationId === location.id;
    if (sameName(q.locationName, location.name)) return true;
    if (location.latitude == null || typeof q.latitude !== 'number' || typeof q.longitude !== 'number') return false;
    if (q.latitude === 0 && q.longitude === 0) return false;
    return distanceMeters(location, q) <= 100;
  });
}

/** Full-size cover photo for one location (only fetched when needed). */
export function useLocationImage(locationId, hasCoverImage) {
  const [state, setState] = useState({ image: null, loading: false });
  useEffect(() => {
    if (!locationId || !hasCoverImage) {
      setState({ image: null, loading: false });
      return undefined;
    }
    let cancelled = false;
    setState({ image: null, loading: true });
    getDoc(doc(db, 'locationImages', locationId))
      .then((snap) => !cancelled && setState({ image: snap.exists() ? snap.data().image ?? null : null, loading: false }))
      .catch(() => !cancelled && setState({ image: null, loading: false }));
    return () => {
      cancelled = true;
    };
  }, [locationId, hasCoverImage]);
  return state;
}

export const imageSrc = (base64) => (base64 ? (base64.startsWith('data:') ? base64 : `data:image/jpeg;base64,${base64}`) : null);
