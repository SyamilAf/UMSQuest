import { collection, deleteDoc, doc, serverTimestamp, setDoc, updateDoc } from 'firebase/firestore';
import { db } from '../firebase';
import { pathLength, validateCampusPath } from './campusPathsData';

// 7 decimals is about 1 cm: plenty for a footpath, and keeps documents small.
const round7 = (x) => Math.round(x * 1e7) / 1e7;

function fieldsFrom(values) {
  const points = values.points.map((p) => ({ lat: round7(Number(p.lat)), lng: round7(Number(p.lng)) }));
  return {
    name: values.name.trim(),
    type: values.type,
    points,
    lengthMeters: Math.round(pathLength(points) * 10) / 10,
    note: (values.note ?? '').trim(),
  };
}

/**
 * Creates or updates a campus shortcut and returns its ID.
 * values: { name, type, points: [{ lat, lng }], note, active }
 */
export async function saveCampusPath({ id, values, adminId }) {
  const errors = validateCampusPath(values);
  const first = Object.values(errors)[0];
  if (first) throw new Error(first);

  const data = {
    ...fieldsFrom(values),
    active: values.active !== false,
    updatedAt: serverTimestamp(),
    updatedBy: adminId,
  };
  if (!id) {
    const ref = doc(collection(db, 'campusPaths'));
    await setDoc(ref, { ...data, createdAt: serverTimestamp(), createdBy: adminId });
    return ref.id;
  }
  await updateDoc(doc(db, 'campusPaths', id), data);
  return id;
}

/** Inactive shortcuts stay saved, but the app doesn't use them. */
export async function setCampusPathActive(id, active, adminId) {
  await updateDoc(doc(db, 'campusPaths', id), {
    active: active === true,
    updatedAt: serverTimestamp(),
    updatedBy: adminId,
  });
}

export async function deleteCampusPath(id) {
  await deleteDoc(doc(db, 'campusPaths', id));
}
