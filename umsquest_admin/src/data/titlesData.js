import { useMemo } from 'react';
import { collection, doc, getDoc, serverTimestamp, setDoc, updateDoc, deleteDoc } from 'firebase/firestore';
import { db } from '../firebase';
import { useLiveQuery } from './useLive';
import { toDate } from './usersData';
import { msForCreate, msForUpdate, msOf } from './translations';

// ---------------------------------------------------------------------------
// Firestore shape: titles/{id}, read by the app as it is (CampusTitle):
//   name, pointsThreshold, isActive
//   translations.ms.name   optional Bahasa Melayu (translations.js)
//   createdAt/By, updatedAt/By (written here; the app ignores them)
// A player's title is the highest active one their total points reach;
// before the first one the app shows "Explorer". Nothing about titles is
// stored per player, so editing or deleting one never loses anyone's data.
// ---------------------------------------------------------------------------

export const TITLE_NAME_MAX = 40;

export function normalizeTitle(d) {
  return {
    id: d.id,
    name: d.name || 'Untitled title',
    pointsThreshold: typeof d.pointsThreshold === 'number' ? d.pointsThreshold : 0,
    isActive: d.isActive !== false,
    ms: msOf(d),
    updatedAt: toDate(d.updatedAt),
  };
}

/** Every title, lowest points first. */
export function useTitlesLive() {
  const live = useLiveQuery(() => collection(db, 'titles'), []);
  const titles = useMemo(
    () => live.docs.map(normalizeTitle).sort((a, b) => a.pointsThreshold - b.pointsThreshold || a.name.localeCompare(b.name)),
    [live.docs],
  );
  return { titles, loading: live.loading, error: live.error };
}

function slugify(name) {
  const slug = name
    .toLowerCase()
    .normalize('NFKD')
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '')
    .slice(0, 40);
  return slug || 'title';
}

async function uniqueTitleId(name) {
  const base = `title_${slugify(name)}`;
  for (let n = 1; n < 50; n++) {
    const id = n === 1 ? base : `${base}_${n}`;
    if (!(await getDoc(doc(db, 'titles', id))).exists()) return id;
  }
  return `${base}_${Date.now()}`;
}

/**
 * Creates or updates a title. Only these fields are written, so anything
 * else already on the document stays.
 * ms: the Malay { name } (cleaned), or null for none.
 */
export async function saveTitle({ id, name, pointsThreshold, isActive, ms = null, adminId }) {
  const data = { name, pointsThreshold, isActive, updatedAt: serverTimestamp(), updatedBy: adminId ?? null };
  if (!id) {
    const newId = await uniqueTitleId(name);
    await setDoc(doc(db, 'titles', newId), { ...data, ...msForCreate(ms), createdAt: serverTimestamp(), createdBy: adminId ?? null });
    return newId;
  }
  await updateDoc(doc(db, 'titles', id), { ...data, ...msForUpdate(ms) });
  return id;
}

export async function deleteTitle(id) {
  await deleteDoc(doc(db, 'titles', id));
}
