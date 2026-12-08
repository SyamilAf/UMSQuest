import { deleteField, doc, getDoc, serverTimestamp, setDoc, writeBatch } from 'firebase/firestore';
import { db } from '../firebase';
import { STARTER_BADGES, criteriaOf } from './badgesData';
import { copyTranslations, msForCreate, msForUpdate } from './translations';

const REMOVE = Symbol('remove');

function slugify(name) {
  const slug = name
    .toLowerCase()
    .normalize('NFKD')
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '')
    .slice(0, 48);
  return slug || 'badge';
}

async function uniqueBadgeId(name) {
  const base = `badge_${slugify(name)}`;
  for (let n = 1; n < 50; n++) {
    const id = n === 1 ? base : `${base}_${n}`;
    if (!(await getDoc(doc(db, 'badges', id))).exists()) return id;
  }
  return `${base}_${Date.now()}`;
}

/** Turns the form values into the badge's requirement fields. */
export function criteriaFields(v) {
  const c = criteriaOf(v.criteriaType);
  return {
    criteriaType: v.criteriaType,
    criteriaThreshold: c.value ? Number(v.criteriaThreshold) || 0 : c.quest || c.location ? 1 : 0,
    criteriaQuestId: c.quest ? v.criteriaQuestId : REMOVE,
    criteriaLocationId: c.location ? v.criteriaLocationId : REMOVE,
    criteriaMode: c.mode ? v.criteriaMode : REMOVE,
    criteriaCategory: c.category ? v.criteriaCategory : REMOVE,
    criteriaAfterHour: c.hour && v.timeWhen === 'after' ? Number(v.hour) : REMOVE,
    criteriaBeforeHour: c.hour && v.timeWhen === 'before' ? Number(v.hour) : REMOVE,
  };
}

/**
 * Creates or updates a badge.
 * image: undefined = unchanged, null = remove, { image, mime, animated, width, height, thumb } = new
 * ms: the Malay { name, description } (cleaned), or null for none
 */
export async function saveBadge({ id, fields, ms = null, status, image, adminId }) {
  const isNew = !id;
  const badgeId = id ?? (await uniqueBadgeId(fields.name));
  const ref = doc(db, 'badges', badgeId);

  const data = { ...fields, updatedAt: serverTimestamp(), updatedBy: adminId };
  if (status) {
    data.status = status;
    data.isActive = status === 'active';
  }
  if (image === null) {
    data.hasImage = false;
    data.imageThumb = REMOVE;
    data.animated = false;
  } else if (image) {
    data.hasImage = true;
    data.imageThumb = image.thumb;
    data.animated = image.animated;
  }

  if (image) {
    await setDoc(doc(db, 'badgeImages', badgeId), {
      image: image.image,
      mime: image.mime,
      animated: image.animated,
      width: image.width,
      height: image.height,
      updatedAt: serverTimestamp(),
    });
  }

  const batch = writeBatch(db);
  if (isNew) {
    const clean = Object.fromEntries(Object.entries(data).filter(([, v]) => v !== REMOVE));
    batch.set(ref, { icon: 'trophy', ...clean, ...msForCreate(ms), createdAt: serverTimestamp(), createdBy: adminId });
  } else {
    batch.update(ref, {
      ...Object.fromEntries(Object.entries(data).map(([k, v]) => [k, v === REMOVE ? deleteField() : v])),
      ...msForUpdate(ms),
    });
  }
  if (image === null) batch.delete(doc(db, 'badgeImages', badgeId));
  await batch.commit();
  return badgeId;
}

export async function setBadgeStatus(id, status, adminId) {
  const batch = writeBatch(db);
  batch.update(doc(db, 'badges', id), { status, isActive: status === 'active', updatedAt: serverTimestamp(), updatedBy: adminId });
  await batch.commit();
}

/** Writes 1, 2, 3... as displayOrder in the given order. */
export async function saveBadgeOrder(orderedIds, adminId) {
  const batch = writeBatch(db);
  orderedIds.forEach((id, index) => {
    batch.update(doc(db, 'badges', id), { displayOrder: index + 1, updatedAt: serverTimestamp(), updatedBy: adminId });
  });
  await batch.commit();
}

export const nextBadgeOrder = (badges) => badges.reduce((max, b) => Math.max(max, b.displayOrder ?? 0), 0) + 1;

/** Copies a badge (and its art) as a new draft. Returns the new ID. */
export async function duplicateBadge(id, displayOrder, adminId) {
  const snap = await getDoc(doc(db, 'badges', id));
  if (!snap.exists()) throw new Error('Badge not found');
  const source = snap.data();
  const name = `Copy of ${source.name ?? 'badge'}`.slice(0, 50);
  const newId = await uniqueBadgeId(name);
  const art = await getDoc(doc(db, 'badgeImages', id));
  if (art.exists()) await setDoc(doc(db, 'badgeImages', newId), { ...art.data(), updatedAt: serverTimestamp() });
  const translations = copyTranslations(source.translations, 50);
  await setDoc(doc(db, 'badges', newId), {
    ...source,
    name,
    ...(translations ? { translations } : {}),
    status: 'draft',
    isActive: false,
    displayOrder,
    duplicatedFrom: id,
    createdAt: serverTimestamp(),
    createdBy: adminId,
    updatedAt: serverTimestamp(),
    updatedBy: adminId,
  });
  return newId;
}

/** Only offered when nobody has earned the badge. */
export async function deleteBadge(id) {
  const batch = writeBatch(db);
  batch.delete(doc(db, 'badges', id));
  batch.delete(doc(db, 'badgeImages', id));
  await batch.commit();
}

export const missingStarterBadges = (badges) => {
  const ids = new Set(badges.map((b) => b.id));
  return STARTER_BADGES.filter((s) => !ids.has(s.id));
};

/** Adds the app's original badges that aren't in Firestore yet, as drafts. */
export async function importStarterBadges(badges, adminId) {
  const missing = missingStarterBadges(badges);
  const start = nextBadgeOrder(badges);
  const batch = writeBatch(db);
  missing.forEach((s, i) => {
    const { id, ...rest } = s;
    batch.set(doc(db, 'badges', id), {
      criteriaThreshold: 0,
      ...rest,
      rarity: 'common',
      isStudentOnly: false,
      isSecret: false,
      status: 'draft',
      isActive: false,
      displayOrder: start + i,
      createdAt: serverTimestamp(),
      createdBy: adminId,
      updatedAt: serverTimestamp(),
      updatedBy: adminId,
    });
  });
  await batch.commit();
  return missing.length;
}
