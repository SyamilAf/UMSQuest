import {
  arrayRemove,
  collection,
  deleteDoc,
  deleteField,
  doc,
  getDoc,
  getDocs,
  serverTimestamp,
  setDoc,
  updateDoc,
  writeBatch,
} from 'firebase/firestore';
import { db } from '../firebase';
import { BUILT_IN_LANDMARKS, VISIT_MINUTES_DEFAULT } from './locationsData';
import { deleteAllPhotos, saveGallery } from './locationPhotos';
import { hoursFieldsFrom } from './openingHours';
import { msForCreate, msForUpdate } from './translations';

/** "Marine Museum" -> "marine_museum", same style as the existing IDs (ums_mosque). */
function slugify(name) {
  const slug = name
    .toLowerCase()
    .normalize('NFKD')
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '')
    .slice(0, 48);
  return slug || 'location';
}

async function uniqueId(name) {
  const base = slugify(name);
  for (let n = 1; n < 50; n++) {
    const id = n === 1 ? base : `${base}_${n}`;
    const snap = await getDoc(doc(db, 'locations', id));
    if (!snap.exists()) return id;
  }
  return `${base}_${Date.now()}`;
}

function fieldsFrom(values) {
  return {
    name: values.name.trim(),
    category: values.category,
    description: values.description.trim(),
    fullDescription: values.fullDescription.trim(),
    latitude: Number(values.latitude),
    longitude: Number(values.longitude),
    address: values.address.trim(),
    ...hoursFieldsFrom(values),
    // Closed for now. The note is kept while the place is open again, for next time.
    temporarilyClosed: values.temporarilyClosed === true,
    closureNote: values.closureNote.trim(),
    reopensOn: values.temporarilyClosed ? values.reopensOn : '',
    tags: values.tags,
    type: 'landmark',
    ...tourFieldsFrom(values),
  };
}

// Campus Tours (see locationsData.js). The tour-stop fields are kept while
// "Include in visitor tours" is off, so turning it back on restores them;
// the app reads them only when touristHighlight is true.
function tourFieldsFrom(values) {
  const minutes = Math.round(Number(values.visitMinutes));
  return {
    touristHighlight: values.touristHighlight === true,
    tourPriority: values.tourPriority,
    visitMinutes: Number.isFinite(minutes) && minutes > 0 ? minutes : VISIT_MINUTES_DEFAULT,
    isEntryPoint: values.isEntryPoint === true,
    interests: values.interests,
  };
}

/**
 * Creates or updates a location.
 * cover: undefined = unchanged, null = remove photo, { full, thumb } = new photo.
 * gallery: undefined = unchanged, or { items, original } from the gallery editor.
 * ms: the Malay text (cleaned, see translations.js), or null for none.
 */
export async function saveLocation({ id, values, ms = null, status, cover, gallery, adminId, onProgress = () => {} }) {
  const isNew = !id;
  const locationId = id ?? (await uniqueId(values.name));
  const ref = doc(db, 'locations', locationId);
  const imageRef = doc(db, 'locationImages', locationId);

  const data = {
    ...fieldsFrom(values),
    updatedAt: serverTimestamp(),
    updatedBy: adminId,
  };
  if (status) {
    data.status = status;
    data.isActive = status === 'active';
  }
  if (cover === null) {
    data.coverThumb = deleteField();
    data.hasCoverImage = false;
  } else if (cover) {
    data.coverThumb = cover.thumb;
    data.hasCoverImage = true;
    data.coverUpdatedAt = serverTimestamp();
  }

  // Full photo first, so the location never points at a photo that isn't saved yet.
  if (cover) {
    onProgress('Uploading cover photo…');
    await setDoc(imageRef, { image: cover.full, updatedAt: serverTimestamp() });
  }
  onProgress('Saving…');

  if (isNew) {
    await setDoc(ref, { ...data, ...msForCreate(ms), createdAt: serverTimestamp(), createdBy: adminId });
  } else {
    await updateDoc(ref, { ...data, ...msForUpdate(ms) });
  }

  if (cover === null) await deleteDoc(imageRef).catch(() => {});

  if (gallery) {
    const count = await saveGallery(locationId, gallery.items, gallery.original, onProgress);
    await updateDoc(ref, { galleryCount: count });
  }
  return locationId;
}

export async function setLocationStatus(id, status, adminId) {
  await updateDoc(doc(db, 'locations', id), {
    status,
    isActive: status === 'active',
    updatedAt: serverTimestamp(),
    updatedBy: adminId,
  });
}

/**
 * Removes the location, its cover and its gallery, and takes it out of any
 * curated tour. Quests keep their own coordinates and players' completion
 * records are untouched.
 */
export async function deleteLocation(id) {
  await deleteAllPhotos(id);
  const batch = writeBatch(db);
  batch.delete(doc(db, 'locations', id));
  batch.delete(doc(db, 'locationImages', id));
  for (const t of await toursUsing(id)) {
    const change = {};
    if ((t.data().stopIds ?? []).includes(id)) change.stopIds = arrayRemove(id);
    if (t.data().startLocationId === id) change.startLocationId = null;
    if (t.data().endLocationId === id) change.endLocationId = null;
    batch.update(t.ref, { ...change, updatedAt: serverTimestamp() });
  }
  await batch.commit();
}

// The tours that use a location. If the tours rules aren't published yet the
// read fails: the location is still deleted, and the tour form flags the
// missing stop instead.
async function toursUsing(id) {
  try {
    const snap = await getDocs(collection(db, 'tours'));
    return snap.docs.filter((t) => {
      const d = t.data();
      return (Array.isArray(d.stopIds) && d.stopIds.includes(id)) || d.startLocationId === id || d.endLocationId === id;
    });
  } catch (err) {
    console.warn('[tours using location]', err?.code);
    return [];
  }
}

/**
 * Brings the app's 5 built-in landmarks under management, using their
 * original IDs so nothing in the app is duplicated. Landmarks that already
 * exist (same ID or same name) are skipped.
 */
export async function importBuiltInLandmarks(existing, adminId) {
  const existingIds = new Set(existing.map((l) => l.id));
  const existingNames = new Set(existing.map((l) => l.name.trim().toLowerCase()));
  const missing = BUILT_IN_LANDMARKS.filter(
    (l) => !existingIds.has(l.id) && !existingNames.has(l.name.trim().toLowerCase()),
  );
  if (missing.length === 0) return 0;

  const batch = writeBatch(db);
  for (const l of missing) {
    batch.set(doc(db, 'locations', l.id), {
      name: l.name,
      category: l.category,
      description: l.description,
      fullDescription: '',
      latitude: l.latitude,
      longitude: l.longitude,
      address: '',
      openingHours: '',
      tags: [],
      type: 'landmark',
      status: 'active',
      isActive: true,
      hasCoverImage: false,
      createdAt: serverTimestamp(),
      createdBy: adminId,
      updatedAt: serverTimestamp(),
      updatedBy: adminId,
      importedFromApp: true,
    });
  }
  await batch.commit();
  return missing.length;
}

export function missingBuiltIns(existing) {
  const ids = new Set(existing.map((l) => l.id));
  const names = new Set(existing.map((l) => l.name.trim().toLowerCase()));
  return BUILT_IN_LANDMARKS.filter((l) => !ids.has(l.id) && !names.has(l.name.trim().toLowerCase()));
}
