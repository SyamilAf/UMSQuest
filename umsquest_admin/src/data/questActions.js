import {
  Timestamp,
  deleteDoc,
  deleteField,
  doc,
  getDoc,
  serverTimestamp,
  setDoc,
  updateDoc,
  writeBatch,
} from 'firebase/firestore';
import { db } from '../firebase';
import { cleanMs, copyTranslations, msForCreate, msForUpdate, text } from './translations';

function slugify(name) {
  const slug = name
    .toLowerCase()
    .normalize('NFKD')
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '')
    .slice(0, 48);
  return slug || 'quest';
}

async function uniqueQuestId(name) {
  const base = slugify(name);
  for (let n = 1; n < 50; n++) {
    const id = n === 1 ? base : `${base}_${n}`;
    if (!(await getDoc(doc(db, 'quests', id))).exists()) return id;
  }
  return `${base}_${Date.now()}`;
}

// Marks a field to remove on update (and to leave out on create).
export const REMOVE = Symbol('remove');

const numOrNull = (v) => (v === '' || v == null || !Number.isFinite(Number(v)) ? null : Number(v));
const tsOrNull = (v) => (v ? Timestamp.fromDate(new Date(v)) : null);

/** Converts the form's values into the Firestore document fields. */
export function questFieldsFrom(values, locations) {
  const linked = values.locationId ? locations.find((l) => l.id === values.locationId) : null;
  const checkpoints =
    values.mode === 'explore'
      ? values.checkpoints.map((c, i) => {
          const loc = c.locationId ? locations.find((l) => l.id === c.locationId) : null;
          return {
            id: c.id || `cp${i + 1}`,
            name: (c.name || loc?.name || `Checkpoint ${i + 1}`).trim(),
            latitude: loc ? loc.latitude : Number(c.latitude),
            longitude: loc ? loc.longitude : Number(c.longitude),
            ...(loc ? { locationId: loc.id } : {}),
          };
        })
      : [];

  // The app places the quest marker at latitude/longitude: the linked
  // location, a custom pin, or (exploration) the first checkpoint.
  let latitude = linked ? linked.latitude : numOrNull(values.latitude);
  let longitude = linked ? linked.longitude : numOrNull(values.longitude);
  if ((latitude == null || longitude == null) && checkpoints[0]) {
    latitude = checkpoints[0].latitude;
    longitude = checkpoints[0].longitude;
  }
  const locationName =
    linked?.name ?? (values.locationName.trim() || (values.mode === 'explore' ? 'Multiple locations' : ''));

  return {
    name: values.name.trim(),
    description: values.description.trim(),
    instructions: values.instructions.trim(),
    mode: values.mode,
    category: values.category,
    frequency: values.frequency,
    difficulty: values.difficulty,
    points: Number(values.points) || 0,
    xpReward: Number(values.xpReward) || 0,
    estimatedMinutes: Number(values.estimatedMinutes) || 10,
    isStudentOnly: values.isStudentOnly,
    locationId: linked ? linked.id : REMOVE,
    locationName,
    latitude: latitude ?? 0,
    longitude: longitude ?? 0,
    checkpoints,
    startAt: tsOrNull(values.startAt) ?? REMOVE,
    endAt: tsOrNull(values.endAt) ?? REMOVE,
    maxAttempts: numOrNull(values.maxAttempts) ?? REMOVE,
    timeLimitMinutes: numOrNull(values.timeLimitMinutes) ?? REMOVE,
    gpsRadiusMeters: Number(values.gpsRadiusMeters) || 100,
    photoRequirements: values.mode === 'photo' ? values.photoRequirements.trim() : REMOVE,
    requireLocation: values.mode === 'quiz' ? values.requireLocation : true,
    requiredCheckpoints:
      values.mode === 'explore' && numOrNull(values.requiredCheckpoints) != null
        ? numOrNull(values.requiredCheckpoints)
        : REMOVE,
    orderedCheckpoints: values.mode === 'explore' ? values.orderedCheckpoints : REMOVE,
    quiz:
      values.mode === 'quiz'
        ? {
            questions: values.quiz.questions.map((q, i) => ({
              id: q.id || `q${i + 1}`,
              question: q.question.trim(),
              options: q.options.map((o) => o.trim()),
              correctIndex: q.correctIndex,
              explanation: (q.explanation ?? '').trim(),
            })),
            passingScore: Number(values.quiz.passingScore) || 70,
            shuffleQuestions: values.quiz.shuffleQuestions,
          }
        : REMOVE,
  };
}

/**
 * The quest's Bahasa Melayu (translations.ms), from the same form values as
 * questFieldsFrom. Malay is kept on each item (nameMs, questionMs, optionsMs,
 * explanationMs) so it moves with it; here it is matched by id. Returns null
 * when nothing is translated.
 */
export function questMsFrom(values, locations) {
  const ms = values.ms ?? {};
  const loc = (id) => (id ? locations.find((l) => l.id === id) : null);
  const linked = loc(values.locationId);
  // Same choice as the English locationName: the linked location's name,
  // "Multiple locations" for exploration, or the custom place name.
  const locationName = linked ? text(linked.ms?.name) : values.mode === 'explore' ? 'Pelbagai lokasi' : text(ms.locationName);

  const checkpoints =
    values.mode === 'explore'
      ? values.checkpoints
          .map((c, i) => ({
            id: c.id || `cp${i + 1}`,
            // A checkpoint at a location uses that location's Malay name unless one is typed.
            name: text(c.nameMs) || (c.locationId ? text(loc(c.locationId)?.ms?.name) : ''),
          }))
          .filter((c) => c.name)
      : [];

  const questions =
    values.mode === 'quiz'
      ? values.quiz.questions
          .map((q, i) => {
            const options = (q.optionsMs ?? []).slice(0, q.options.length).map(text);
            while (options.length < q.options.length) options.push('');
            return cleanMs({
              id: q.id || `q${i + 1}`,
              question: q.questionMs,
              // Kept even when only some answers are typed, so nothing is lost;
              // the app shows them only once every answer has Malay.
              options: options.some(Boolean) ? options : [],
              explanation: q.explanationMs,
            });
          })
          .filter((q) => q && Object.keys(q).length > 1)
      : [];

  return cleanMs({
    name: ms.name,
    description: ms.description,
    instructions: ms.instructions,
    photoRequirements: values.mode === 'photo' ? ms.photoRequirements : '',
    locationName,
    checkpoints,
    quiz: questions.length ? { questions } : null,
  });
}

// Fields whose change alters how a quest is completed or rewarded. When any
// of them changes, rulesVersion goes up so completions can record which
// version of the rules they were earned under.
const RULE_FIELDS = [
  'mode',
  'points',
  'xpReward',
  'gpsRadiusMeters',
  'requiredCheckpoints',
  'orderedCheckpoints',
  'maxAttempts',
  'timeLimitMinutes',
  'checkpoints',
  'quiz',
  'requireLocation',
];

// JSON with sorted keys, so Firestore's key order doesn't look like a change.
function stable(v) {
  if (Array.isArray(v)) return `[${v.map(stable).join(',')}]`;
  if (v && typeof v === 'object') {
    return `{${Object.keys(v)
      .sort()
      .map((k) => `${JSON.stringify(k)}:${stable(v[k])}`)
      .join(',')}}`;
  }
  return JSON.stringify(v ?? null);
}
const comparable = (v) => (v === REMOVE ? 'null' : stable(v));

/**
 * Creates or updates a quest.
 * cover: undefined = unchanged, null = remove photo, { full, thumb } = new photo.
 * ms: the Malay text from questMsFrom (null = none). It isn't a rule field,
 * so translating never raises rulesVersion.
 */
export async function saveQuest({ id, fields, ms = null, status, cover, adminId }) {
  const isNew = !id;
  const questId = id ?? (await uniqueQuestId(fields.name));
  const ref = doc(db, 'quests', questId);
  const imageRef = doc(db, 'questImages', questId);

  const data = { ...fields, updatedAt: serverTimestamp(), updatedBy: adminId };
  if (status) {
    data.status = status;
    data.isActive = status === 'active';
  }
  if (cover === null) {
    data.coverThumb = REMOVE;
    data.hasCoverImage = false;
  } else if (cover) {
    data.coverThumb = cover.thumb;
    data.hasCoverImage = true;
  }

  const existingRaw = isNew ? null : (await getDoc(ref)).data();
  if (existingRaw) {
    const changed = RULE_FIELDS.some((f) => comparable(fields[f]) !== comparable(existingRaw[f]));
    data.rulesVersion = (existingRaw.rulesVersion ?? 1) + (changed ? 1 : 0);
  }

  if (cover) await setDoc(imageRef, { image: cover.full, updatedAt: serverTimestamp() });

  if (isNew) {
    const clean = Object.fromEntries(Object.entries(data).filter(([, v]) => v !== REMOVE));
    await setDoc(ref, {
      ...clean,
      ...msForCreate(ms),
      state: 'available',
      rulesVersion: 1,
      createdAt: serverTimestamp(),
      createdBy: adminId,
    });
  } else {
    const update = Object.fromEntries(Object.entries(data).map(([k, v]) => [k, v === REMOVE ? deleteField() : v]));
    await updateDoc(ref, { ...update, ...msForUpdate(ms) });
  }

  if (cover === null) await deleteDoc(imageRef).catch(() => {});
  return questId;
}

export async function setQuestStatus(id, status, adminId) {
  await updateDoc(doc(db, 'quests', id), {
    status,
    isActive: status === 'active',
    updatedAt: serverTimestamp(),
    updatedBy: adminId,
  });
}

/** Copies a quest (and its cover photo) as a new draft. Returns the new ID. */
export async function duplicateQuest(id, adminId) {
  const snap = await getDoc(doc(db, 'quests', id));
  if (!snap.exists()) throw new Error('Quest not found');
  // A copy isn't reward-only: a quest is unlocked by one reward at most.
  const { requiresRewardId: _locked, ...source } = snap.data(); // eslint-disable-line no-unused-vars
  const name = `Copy of ${source.name ?? 'quest'}`.slice(0, 80);
  const newId = await uniqueQuestId(name);

  if (source.hasCoverImage) {
    const image = await getDoc(doc(db, 'questImages', id));
    if (image.exists()) await setDoc(doc(db, 'questImages', newId), { image: image.data().image, updatedAt: serverTimestamp() });
  }
  const translations = copyTranslations(source.translations);
  await setDoc(doc(db, 'quests', newId), {
    ...source,
    name,
    ...(translations ? { translations } : {}),
    status: 'draft',
    isActive: false,
    state: 'available',
    rulesVersion: 1,
    duplicatedFrom: id,
    createdAt: serverTimestamp(),
    createdBy: adminId,
    updatedAt: serverTimestamp(),
    updatedBy: adminId,
  });
  return newId;
}

/** Only offered when nobody has started the quest, so no history is lost. */
export async function deleteQuest(id) {
  const batch = writeBatch(db);
  batch.delete(doc(db, 'quests', id));
  batch.delete(doc(db, 'questImages', id));
  await batch.commit();
}

/** Links quests created before Quest Management to their locations. */
export async function linkQuestsToLocations(pairs, adminId) {
  const batch = writeBatch(db);
  for (const { questId, locationId } of pairs) {
    batch.update(doc(db, 'quests', questId), { locationId, updatedAt: serverTimestamp(), updatedBy: adminId });
  }
  await batch.commit();
}
