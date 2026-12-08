import { useEffect, useMemo, useState } from 'react';
import { collection, doc, getDoc } from 'firebase/firestore';
import { db } from '../firebase';
import { useLiveQuery } from './useLive';
import { toDate } from './usersData';
import { msOf } from './translations';

// ---------------------------------------------------------------------------
// Firestore shape: locations/{id}
//   name, category, description (short), fullDescription,
//   latitude, longitude, address, openingHours, tags[],
//   status: 'draft' | 'active' | 'inactive', isActive (= status === 'active'),
//   coverThumb (small base64 JPEG), hasCoverImage, galleryCount, type: 'landmark',
//   createdAt/By, updatedAt/By
// Full-size photo: locationImages/{id}.image (base64 JPEG), loaded on demand.
// `description` stays the short text, because the current app already shows it.
// Bahasa Melayu (optional): translations.ms { name, description, fullDescription,
// address, openingHours, tags[] } (see translations.js).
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
    tags: Array.isArray(d.tags) ? d.tags : [],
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
