import { collection, deleteDoc, deleteField, doc, serverTimestamp, setDoc, updateDoc, writeBatch } from 'firebase/firestore';
import { db } from '../firebase';
import { msForCreate, msForUpdate } from './translations';

function fieldsFrom(values) {
  return {
    name: values.name.trim(),
    description: values.description.trim(),
    theme: values.theme,
    // A set: sorted by ID so the saved order can't be mistaken for a route.
    stopIds: [...new Set(values.stopIds)].sort(),
    startLocationId: values.startLocationId || null,
    endLocationId: values.endLocationId || null,
    travelMode: values.travelMode,
    active: values.active === true,
    displayOrder: Number(values.displayOrder),
  };
}

/**
 * Creates or updates a tour and returns its ID.
 * cover: undefined = unchanged, null = remove photo, { full, thumb } = new photo.
 * ms: the Malay text (cleaned, see translations.js), or null for none.
 */
export async function saveTour({ id, values, ms = null, cover, adminId, onProgress = () => {} }) {
  const isNew = !id;
  const ref = isNew ? doc(collection(db, 'tours')) : doc(db, 'tours', id);
  const imageRef = doc(db, 'tourImages', ref.id);

  const data = { ...fieldsFrom(values), updatedAt: serverTimestamp(), updatedBy: adminId };
  if (cover === null) {
    data.coverThumb = deleteField();
    data.hasCoverImage = false;
  } else if (cover) {
    data.coverThumb = cover.thumb;
    data.hasCoverImage = true;
    data.coverUpdatedAt = serverTimestamp();
  }

  // Full photo first, so the tour never points at a photo that isn't saved yet.
  if (cover) {
    onProgress('Uploading cover photo…');
    await setDoc(imageRef, { image: cover.full, updatedAt: serverTimestamp() });
  }
  onProgress('Saving…');

  if (isNew) {
    if (cover === null) delete data.coverThumb;
    await setDoc(ref, { ...data, ...msForCreate(ms), createdAt: serverTimestamp(), createdBy: adminId });
  } else {
    await updateDoc(ref, { ...data, ...msForUpdate(ms) });
  }
  if (cover === null) await deleteDoc(imageRef).catch(() => {});
  return ref.id;
}

/** Inactive tours stay saved, but the app doesn't offer them. */
export async function setTourActive(id, active, adminId) {
  await updateDoc(doc(db, 'tours', id), { active: active === true, updatedAt: serverTimestamp(), updatedBy: adminId });
}

/** Removes the tour and its cover. Players' tour progress is untouched. */
export async function deleteTour(id) {
  const batch = writeBatch(db);
  batch.delete(doc(db, 'tours', id));
  batch.delete(doc(db, 'tourImages', id));
  await batch.commit();
}
