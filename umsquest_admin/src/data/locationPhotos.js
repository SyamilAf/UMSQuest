import { useMemo } from 'react';
import {
  collection,
  deleteField,
  doc,
  getDoc,
  getDocs,
  query,
  serverTimestamp,
  setDoc,
  where,
  writeBatch,
} from 'firebase/firestore';
import { db } from '../firebase';
import { useLiveQuery } from './useLive';
import { msForCreate, msOf } from './translations';

// ---------------------------------------------------------------------------
// Location photo gallery (on top of the single cover photo).
//   locationPhotos/{photoId}       { locationId, thumb, caption, order, createdAt,
//                                    translations.ms.caption (optional Malay) }   ~10-20 KB
//   locationPhotoImages/{photoId}  { image }                                        up to ~450 KB
// The small docs give the app a fast thumbnail strip; full images are only
// downloaded when someone opens the photo viewer. Sorted by `order` in the
// client, so no composite Firestore index is needed.
// ---------------------------------------------------------------------------

export const GALLERY_MAX = 12;

export function useLocationPhotos(locationId) {
  const live = useLiveQuery(
    () => (locationId ? query(collection(db, 'locationPhotos'), where('locationId', '==', locationId)) : null),
    [locationId],
  );
  const photos = useMemo(
    () =>
      live.docs
        .map((d) => ({ id: d.id, thumb: d.thumb ?? null, caption: d.caption ?? '', captionMs: msOf(d).caption ?? '', order: d.order ?? 0 }))
        .sort((a, b) => a.order - b.order),
    [live.docs],
  );
  return { photos, loading: locationId ? live.loading : false };
}

const imageCache = new Map();

/** Full-size gallery photo (cached for the session). */
export async function fetchPhotoImage(photoId) {
  if (imageCache.has(photoId)) return imageCache.get(photoId);
  const snap = await getDoc(doc(db, 'locationPhotoImages', photoId));
  const image = snap.exists() ? snap.data().image ?? null : null;
  imageCache.set(photoId, image);
  return image;
}

/**
 * Applies the gallery editor's changes for one location.
 * items: [{ id?, isNew, thumb, full?, caption, captionMs }] in display order
 * original: the photos as they were loaded (to find removals)
 * Returns the final photo count.
 */
export async function saveGallery(locationId, items, original, onProgress = () => {}) {
  const keptIds = new Set(items.filter((i) => !i.isNew).map((i) => i.id));
  const removed = original.filter((p) => !keptIds.has(p.id));

  if (removed.length) {
    onProgress('Removing photos…');
    const batch = writeBatch(db);
    for (const p of removed) {
      batch.delete(doc(db, 'locationPhotos', p.id));
      batch.delete(doc(db, 'locationPhotoImages', p.id));
    }
    await batch.commit();
  }

  // New photos one at a time: each full image is large, and the full image is
  // written before its small doc so the app never lists a photo it can't open.
  const newItems = items.filter((i) => i.isNew);
  let uploaded = 0;
  const idFor = new Map();
  for (const item of newItems) {
    uploaded += 1;
    onProgress(`Uploading photos… ${uploaded} of ${newItems.length}`);
    const ref = doc(collection(db, 'locationPhotos'));
    await setDoc(doc(db, 'locationPhotoImages', ref.id), { image: item.full, locationId });
    idFor.set(item, ref.id);
  }

  // Small docs (new ones plus order/caption for the existing ones) in one batch.
  const originalById = new Map(original.map((p) => [p.id, p]));
  const batch = writeBatch(db);
  let writes = 0;
  items.forEach((item, order) => {
    const caption = (item.caption ?? '').trim().slice(0, 80);
    const captionMs = (item.captionMs ?? '').trim().slice(0, 80);
    if (item.isNew) {
      batch.set(doc(db, 'locationPhotos', idFor.get(item)), {
        locationId,
        thumb: item.thumb,
        caption,
        order,
        createdAt: serverTimestamp(),
        ...msForCreate(captionMs ? { caption: captionMs } : null),
      });
      writes += 1;
    } else {
      const before = originalById.get(item.id);
      if (!before || before.order !== order || before.caption !== caption || (before.captionMs ?? '') !== captionMs) {
        // translations.ms holds only the caption on a photo, so it is replaced whole.
        batch.update(doc(db, 'locationPhotos', item.id), {
          caption,
          order,
          'translations.ms': captionMs ? { caption: captionMs } : deleteField(),
        });
        writes += 1;
      }
    }
  });
  if (writes) await batch.commit();

  return items.length;
}

/** Removes every gallery photo of a location (used when the location is deleted). */
export async function deleteAllPhotos(locationId) {
  const snap = await getDocs(query(collection(db, 'locationPhotos'), where('locationId', '==', locationId)));
  if (snap.empty) return;
  const batch = writeBatch(db);
  snap.forEach((d) => {
    batch.delete(d.ref);
    batch.delete(doc(db, 'locationPhotoImages', d.id));
  });
  await batch.commit();
}
