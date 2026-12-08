import { deleteField, doc, getDoc, serverTimestamp, setDoc, updateDoc, writeBatch } from 'firebase/firestore';
import { db } from '../firebase';
import { msForCreate, msForUpdate } from './translations';

function slugify(name) {
  const slug = name
    .toLowerCase()
    .normalize('NFKD')
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '')
    .slice(0, 40);
  return slug || 'leaderboard';
}

async function uniqueEventId(name) {
  const base = `lb_${slugify(name)}`;
  for (let n = 1; n < 50; n++) {
    const id = n === 1 ? base : `${base}_${n}`;
    if (!(await getDoc(doc(db, 'leaderboardEvents', id))).exists()) return id;
  }
  return `${base}_${Date.now()}`;
}

/**
 * Creates or updates an event. fields: everything from the form, with
 * startAt/endAt as Timestamps and null for prize fields that don't apply.
 * status: 'draft' | 'published' | undefined (unchanged).
 * ms: the Malay { name, description } (cleaned), or null for none. Always
 * editable, like the name, even after the event ends.
 */
export async function saveEvent({ id, fields, ms = null, status, adminId }) {
  const clean = Object.fromEntries(Object.entries(fields).map(([k, v]) => [k, v === null ? deleteField() : v]));
  const stamp = { updatedAt: serverTimestamp(), updatedBy: adminId ?? null };

  if (!id) {
    const newId = await uniqueEventId(fields.name);
    const created = Object.fromEntries(Object.entries(fields).filter(([, v]) => v !== null));
    await setDoc(doc(db, 'leaderboardEvents', newId), {
      ...created,
      ...msForCreate(ms),
      status: status ?? 'draft',
      finalized: false,
      season: 1,
      seriesId: newId,
      createdAt: serverTimestamp(),
      createdBy: adminId ?? null,
      ...stamp,
    });
    return newId;
  }

  await updateDoc(doc(db, 'leaderboardEvents', id), { ...clean, ...msForUpdate(ms), ...(status ? { status } : {}), ...stamp });
  return id;
}

export async function setEventStatus(id, status, adminId) {
  await updateDoc(doc(db, 'leaderboardEvents', id), { status, updatedAt: serverTimestamp(), updatedBy: adminId ?? null });
}

/** Removes the event and its standings. Prizes already given stay with the players. */
export async function deleteEvent(id) {
  const batch = writeBatch(db);
  batch.delete(doc(db, 'leaderboardEvents', id));
  batch.delete(doc(db, 'leaderboardEventResults', id));
  await batch.commit();
}
