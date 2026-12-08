import {
  collection,
  deleteDoc,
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
import { STARTER_REWARDS, STARTER_THEMES, rewardTypeOf } from './rewardsData';
import { copyTranslations, msForCreate, msForUpdate } from './translations';

const REMOVE = Symbol('remove');

function slugify(name) {
  const slug = name
    .toLowerCase()
    .normalize('NFKD')
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '')
    .slice(0, 48);
  return slug || 'reward';
}

async function uniqueRewardId(name) {
  const base = `reward_${slugify(name)}`;
  for (let n = 1; n < 50; n++) {
    const id = n === 1 ? base : `${base}_${n}`;
    if (!(await getDoc(doc(db, 'rewards', id))).exists()) return id;
  }
  return `${base}_${Date.now()}`;
}

/** Fields the current app version reads, kept in step with the new ones. */
function legacyFields(rewardType) {
  const t = rewardTypeOf(rewardType);
  return { type: t.label, icon: t.legacyIcon };
}

/**
 * Challenge Access: quests unlocked by a reward carry requiresRewardId, so
 * the app can tell they're reward-only without loading every reward.
 */
function syncUnlockedQuests(batch, rewardId, nextIds, previousIds, adminId) {
  const next = new Set(nextIds);
  for (const id of previousIds) {
    if (!next.has(id)) {
      batch.update(doc(db, 'quests', id), { requiresRewardId: deleteField(), updatedAt: serverTimestamp(), updatedBy: adminId });
    }
  }
  for (const id of next) {
    batch.update(doc(db, 'quests', id), { requiresRewardId: rewardId, updatedAt: serverTimestamp(), updatedBy: adminId });
  }
}

/**
 * Creates or updates a reward.
 *   image: undefined = unchanged, null = remove, { full, thumb } = new
 *   asset: undefined = unchanged, null = remove, { image, mime, width, height, thumb } = new
 *   previousQuestIds: the quests it unlocked before this save (Challenge Access)
 *   ms: the Malay { name, description } (cleaned), or null for none
 */
export async function saveReward({ id, fields, ms = null, status, image, asset, previousQuestIds = [], adminId }) {
  const isNew = !id;
  const rewardId = id ?? (await uniqueRewardId(fields.name));
  const ref = doc(db, 'rewards', rewardId);
  const existing = isNew ? null : (await getDoc(ref)).data() ?? null;

  const data = { ...fields, ...legacyFields(fields.rewardType), updatedAt: serverTimestamp(), updatedBy: adminId };
  if (status) {
    data.status = status;
    data.isActive = status === 'active';
  }

  // Reward image (optional). Without one, the app and portal show the
  // certificate or frame thumbnail (assetThumb) instead.
  if (image === null) {
    data.hasImage = false;
    data.imageThumb = REMOVE;
  } else if (image) {
    data.hasImage = true;
    data.imageThumb = image.thumb;
  }
  if (asset === null) {
    data.hasAsset = false;
    data.assetThumb = REMOVE;
    data.assetMime = REMOVE;
  } else if (asset) {
    data.hasAsset = true;
    data.assetThumb = asset.thumb;
    data.assetMime = asset.mime;
  }

  if (image) await setDoc(doc(db, 'rewardImages', rewardId), { image: image.full, updatedAt: serverTimestamp() });
  if (asset) {
    await setDoc(doc(db, 'rewardAssets', rewardId), {
      image: asset.image,
      mime: asset.mime,
      width: asset.width,
      height: asset.height,
      updatedAt: serverTimestamp(),
    });
  }

  const batch = writeBatch(db);
  if (isNew) {
    const clean = Object.fromEntries(Object.entries(data).filter(([, v]) => v !== REMOVE));
    batch.set(ref, { ...clean, ...msForCreate(ms), createdAt: serverTimestamp(), createdBy: adminId });
  } else {
    batch.update(ref, {
      ...Object.fromEntries(Object.entries(data).map(([k, v]) => [k, v === REMOVE ? deleteField() : v])),
      ...msForUpdate(ms),
    });
  }

  // A price change only applies to new claims: earlier claims made before
  // pointsSpent was recorded get the old price written onto them first.
  if (existing && typeof existing.pointsCost === 'number' && existing.pointsCost !== fields.pointsCost) {
    const claims = await getDocs(query(collection(db, 'userRewards'), where('rewardId', '==', rewardId)));
    for (const c of claims.docs) {
      if (typeof c.data().pointsSpent !== 'number') batch.update(c.ref, { pointsSpent: existing.pointsCost });
    }
  }

  const nextQuestIds = fields.rewardType === 'challenge_access' ? fields.config?.questIds ?? [] : [];
  syncUnlockedQuests(batch, rewardId, nextQuestIds, previousQuestIds, adminId);

  await batch.commit();

  if (image === null) await deleteDoc(doc(db, 'rewardImages', rewardId)).catch(() => {});
  if (asset === null) await deleteDoc(doc(db, 'rewardAssets', rewardId)).catch(() => {});
  return rewardId;
}

export async function setRewardStatus(id, status, adminId) {
  const batch = writeBatch(db);
  batch.update(doc(db, 'rewards', id), {
    status,
    isActive: status === 'active',
    updatedAt: serverTimestamp(),
    updatedBy: adminId,
  });
  await batch.commit();
}

/** Writes 1, 2, 3... as displayOrder in the given order. */
export async function saveRewardOrder(orderedIds, adminId) {
  const batch = writeBatch(db);
  orderedIds.forEach((id, index) => {
    batch.update(doc(db, 'rewards', id), { displayOrder: index + 1, updatedAt: serverTimestamp(), updatedBy: adminId });
  });
  await batch.commit();
}

/** Copies a reward and its images as a new draft. Returns the new ID. */
export async function duplicateReward(id, displayOrder, adminId) {
  const snap = await getDoc(doc(db, 'rewards', id));
  if (!snap.exists()) throw new Error('Reward not found');
  const source = snap.data();
  const name = `Copy of ${source.name ?? 'reward'}`.slice(0, 60);
  const newId = await uniqueRewardId(name);

  for (const col of ['rewardImages', 'rewardAssets']) {
    const file = await getDoc(doc(db, col, id));
    if (file.exists()) await setDoc(doc(db, col, newId), { ...file.data(), updatedAt: serverTimestamp() });
  }
  // A quest can be unlocked by one reward only, so the copy starts with none.
  const config = source.rewardType === 'challenge_access' ? { ...(source.config ?? {}), questIds: [] } : source.config ?? {};
  const translations = copyTranslations(source.translations, 60);
  await setDoc(doc(db, 'rewards', newId), {
    ...source,
    name,
    ...(translations ? { translations } : {}),
    config,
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

/** Only offered when nobody has claimed the reward. */
export async function deleteReward(reward, adminId) {
  const batch = writeBatch(db);
  batch.delete(doc(db, 'rewards', reward.id));
  batch.delete(doc(db, 'rewardImages', reward.id));
  batch.delete(doc(db, 'rewardAssets', reward.id));
  if (reward.rewardType === 'challenge_access') {
    syncUnlockedQuests(batch, reward.id, [], reward.config.questIds ?? [], adminId);
  }
  await batch.commit();
}

/** The position after the last reward. */
export const nextDisplayOrder = (rewards) => rewards.reduce((max, r) => Math.max(max, r.displayOrder ?? 0), 0) + 1;

export const missingStarters = (rewards) => {
  const ids = new Set(rewards.map((r) => r.id));
  return STARTER_REWARDS.filter((s) => !ids.has(s.id));
};

export const missingStarterThemes = (rewards) => {
  const ids = new Set(rewards.map((r) => r.id));
  return STARTER_THEMES.filter((s) => !ids.has(s.id));
};

/** Adds the app's original rewards that aren't in Firestore yet, as drafts. */
export async function importStarterRewards(rewards, adminId, list = missingStarters(rewards)) {
  const missing = list;
  const start = nextDisplayOrder(rewards);
  const batch = writeBatch(db);
  missing.forEach((s, i) => {
    const { id, ...rest } = s;
    batch.set(doc(db, 'rewards', id), {
      ...rest,
      ...legacyFields(s.rewardType),
      isStudentOnly: false,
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

/** Adds the ready-made App Theme rewards as drafts. */
export function importStarterThemes(rewards, adminId) {
  return importStarterRewards(rewards, adminId, missingStarterThemes(rewards));
}
