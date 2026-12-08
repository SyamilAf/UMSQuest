import { Timestamp, collection, deleteField, doc, getDoc, serverTimestamp, writeBatch } from 'firebase/firestore';
import { db } from '../firebase';
import { copyTranslations, msForCreate, msForUpdate } from './translations';

/**
 * Creates or updates an announcement.
 * fields: title, body, category, audience, actionTarget, actionId, actionLabel,
 *   pinned, publishAt (Date | null), expireAt (Date | null)
 * status: 'draft' | 'published' | undefined (unchanged)
 * image: undefined = unchanged, null = remove, { full, thumb } = new banner
 * ms: the Bahasa Melayu { title, body, actionLabel } (cleaned), or null for none
 */
export async function saveAnnouncement({ id, fields, ms = null, status, image, adminId }) {
  const ref = id ? doc(db, 'broadcastNotifications', id) : doc(collection(db, 'broadcastNotifications'));
  const isNew = !id;
  const data = {
    title: fields.title,
    body: fields.body,
    category: fields.category,
    audience: fields.audience,
    actionTarget: fields.actionTarget || (isNew ? null : deleteField()),
    actionId: fields.actionTarget && fields.actionId ? fields.actionId : isNew ? null : deleteField(),
    actionLabel: fields.actionTarget && fields.actionLabel ? fields.actionLabel : isNew ? null : deleteField(),
    pinned: !!fields.pinned,
    publishAt: fields.publishAt ? Timestamp.fromDate(fields.publishAt) : isNew ? null : deleteField(),
    expireAt: fields.expireAt ? Timestamp.fromDate(fields.expireAt) : isNew ? null : deleteField(),
    updatedAt: serverTimestamp(),
    updatedBy: adminId ?? null,
  };
  if (status) {
    data.status = status;
    // Read by app versions from before audience and scheduling.
    data.isActive = status === 'published';
  }
  if (image === null) {
    data.hasImage = false;
    data.imageThumb = isNew ? null : deleteField();
  } else if (image) {
    data.hasImage = true;
    data.imageThumb = image.thumb;
  }

  const batch = writeBatch(db);
  if (isNew) {
    const clean = Object.fromEntries(Object.entries(data).filter(([, v]) => v !== null));
    batch.set(ref, { status: 'draft', isActive: false, hasImage: false, ...clean, ...msForCreate(ms), createdAt: serverTimestamp(), createdBy: adminId ?? null });
  } else {
    batch.update(ref, { ...data, ...msForUpdate(ms) });
  }
  if (image) batch.set(doc(db, 'broadcastImages', ref.id), { image: image.full, updatedAt: serverTimestamp() });
  if (image === null && !isNew) batch.delete(doc(db, 'broadcastImages', ref.id));
  await batch.commit();
  return ref.id;
}

/** Publishes straight away (also moves a scheduled one to now). */
export async function publishNow(id, adminId) {
  const batch = writeBatch(db);
  batch.update(doc(db, 'broadcastNotifications', id), {
    status: 'published',
    isActive: true,
    publishAt: Timestamp.now(),
    updatedAt: serverTimestamp(),
    updatedBy: adminId ?? null,
  });
  await batch.commit();
}

/** 'published' | 'inactive' | 'draft' */
export async function setAnnouncementStatus(id, status, adminId) {
  const batch = writeBatch(db);
  batch.update(doc(db, 'broadcastNotifications', id), {
    status,
    isActive: status === 'published',
    updatedAt: serverTimestamp(),
    updatedBy: adminId ?? null,
  });
  await batch.commit();
}

/** Copies an announcement (and its banner) as a new draft. */
export async function duplicateAnnouncement(id, adminId) {
  const src = await getDoc(doc(db, 'broadcastNotifications', id));
  if (!src.exists()) throw new Error('Not found');
  const ref = doc(collection(db, 'broadcastNotifications'));
  const { publishAt, expireAt, translations, ...rest } = src.data(); // eslint-disable-line no-unused-vars
  const copiedMs = copyTranslations(translations, 60, 'title'); // the Malay too, "Salinan …"
  const batch = writeBatch(db);
  batch.set(ref, {
    ...rest,
    ...(copiedMs ? { translations: copiedMs } : {}),
    title: `Copy of ${rest.title ?? 'notification'}`.slice(0, 60),
    status: 'draft',
    isActive: false,
    pinned: false,
    duplicatedFrom: id,
    createdAt: serverTimestamp(),
    createdBy: adminId ?? null,
    updatedAt: serverTimestamp(),
    updatedBy: adminId ?? null,
  });
  if (rest.hasImage) {
    const img = await getDoc(doc(db, 'broadcastImages', id));
    if (img.exists()) batch.set(doc(db, 'broadcastImages', ref.id), { ...img.data(), updatedAt: serverTimestamp() });
  }
  await batch.commit();
  return ref.id;
}

/** Removes the announcement and its banner. */
export async function deleteAnnouncement(id) {
  const batch = writeBatch(db);
  batch.delete(doc(db, 'broadcastNotifications', id));
  batch.delete(doc(db, 'broadcastImages', id));
  await batch.commit();
}


