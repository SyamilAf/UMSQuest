import { deleteField } from 'firebase/firestore';

// ---------------------------------------------------------------------------
// Bahasa Melayu for player-facing content.
//
// The existing fields stay the English text, exactly as the app reads them.
// Malay goes in an optional map on the same document, with the SAME field
// names: translations.ms.name, translations.ms.description, ...
// List items are matched by their id:
//   quests: translations.ms.checkpoints [{ id, name }]
//           translations.ms.quiz { questions: [{ id, question, options[], explanation }] }
//           (options line up with the English options by position; the app
//           uses them only when every answer is translated)
//   locations: translations.ms.tags, in the same order as the English tags
//              (the English tags stay: the app also uses them as codes)
//   locations: translations.ms.extraHours [{ id, label, hours }] (see openingHours.js)
//              and translations.ms.closureNote (why it's closed for now)
//   locationPhotos/{id}: translations.ms.caption
// System texts:
//   appConfig/legal: translations.ms.termsOfService / privacyPolicy, with
//                    their own dates translations.ms.termsUpdatedAt / privacyUpdatedAt
//   appConfig/status: translations.ms.maintenanceTitle / maintenanceMessage
//   broadcastNotifications/{id}: translations.ms.title / body / actionLabel
//   notifications/{id} (leaderboard prizes): translations.ms.title / body
// Only filled-in Malay is saved. Empty Malay = the app shows the English.
// ---------------------------------------------------------------------------

/** The Malay text stored on a document (translations.ms), or {}. */
export function msOf(d) {
  const ms = d?.translations?.ms;
  return ms && typeof ms === 'object' && !Array.isArray(ms) ? ms : {};
}

export const text = (v) => (typeof v === 'string' ? v.trim() : '');

/**
 * Keeps only what's filled in: trimmed non-empty strings, non-empty arrays
 * and objects. Returns null when nothing is left.
 */
export function cleanMs(ms) {
  const out = {};
  for (const [k, v] of Object.entries(ms ?? {})) {
    if (typeof v === 'string') {
      if (v.trim()) out[k] = v.trim();
    } else if (Array.isArray(v)) {
      if (v.length) out[k] = v;
    } else if (v && typeof v === 'object') {
      if (Object.keys(v).length) out[k] = v;
    }
  }
  return Object.keys(out).length ? out : null;
}

/** For a new document (setDoc): the translations map, or nothing. */
export const msForCreate = (ms) => (ms ? { translations: { ms } } : {});

/** For updateDoc: replaces translations.ms only (or removes it when empty). */
export const msForUpdate = (ms) => ({ 'translations.ms': ms ?? deleteField() });

/**
 * The Malay to keep on a copy: the same text, with "Salinan" before the name
 * (field: 'title' for announcements).
 */
export function copyTranslations(translations, nameMax = 80, field = 'name') {
  const ms = msOf({ translations });
  if (!Object.keys(ms).length) return null;
  return { ...translations, ms: { ...ms, ...(text(ms[field]) ? { [field]: `Salinan ${text(ms[field])}`.slice(0, nameMax) } : {}) } };
}

/**
 * "BM missing": an English name or description (or title/body) has no Malay
 * yet. item: a normalized document with its Malay in item.ms.
 */
export function bmMissing(item, fields = ['name', 'description']) {
  const ms = item?.ms ?? {};
  return fields.some((f) => text(item?.[f]) && !text(ms[f]));
}

/** Filter options for the lists. */
export const BM_FILTERS = [
  { value: 'all', label: 'Any language' },
  { value: 'missing', label: 'BM missing' },
];

/** The item with its Malay text where there is some (English elsewhere), for the App preview. */
export function localize(item, fields = ['name', 'description']) {
  const ms = item?.ms ?? {};
  const out = { ...item };
  for (const f of fields) if (text(ms[f])) out[f] = text(ms[f]);
  return out;
}

/** A quest in Malay, the way the app will show it (English wherever Malay is missing). */
export function localizeQuest(quest) {
  const ms = quest?.ms ?? {};
  const out = localize(quest, ['name', 'description', 'instructions', 'photoRequirements', 'locationName']);
  const cps = new Map((Array.isArray(ms.checkpoints) ? ms.checkpoints : []).map((c) => [c.id, c]));
  out.checkpoints = (quest.checkpoints ?? []).map((c) => ({ ...c, name: text(cps.get(c.id)?.name) || c.name }));
  const qs = new Map((Array.isArray(ms.quiz?.questions) ? ms.quiz.questions : []).map((q) => [q.id, q]));
  out.quiz = {
    ...quest.quiz,
    questions: (quest.quiz?.questions ?? []).map((q) => {
      const m = qs.get(q.id);
      if (!m) return q;
      const options = Array.isArray(m.options) && m.options.length === q.options?.length && m.options.every(text) ? m.options : q.options;
      return { ...q, question: text(m.question) || q.question, options, explanation: text(m.explanation) || q.explanation };
    }),
  };
  return out;
}

/** Location tags in Malay: by position, English where there's no Malay. */
export function localizeTags(tags, msTags) {
  return (tags ?? []).map((t, i) => (Array.isArray(msTags) && text(msTags[i])) || t);
}

/** Malay for the suggested location tags, filled in automatically. */
export const SUGGESTED_TAGS_MS = {
  EcoCampus: 'EcoCampus',
  'Photo Spot': 'Tempat Bergambar',
  Historic: 'Bersejarah',
  'Iconic View': 'Pemandangan Ikonik',
  'Family Friendly': 'Mesra Keluarga',
  'Wheelchair Accessible': 'Mesra Kerusi Roda',
  Indoor: 'Dalam Bangunan',
  Outdoor: 'Luar Bangunan',
  'Free Entry': 'Masuk Percuma',
  'Bike Rental': 'Sewaan Basikal',
};

/** The Malay for each English tag: what the admin typed, else the built-in Malay for a suggested tag. */
export function tagMsFor(tag, typed) {
  const own = typed?.[tag];
  return typeof own === 'string' ? own : SUGGESTED_TAGS_MS[tag] ?? '';
}

/** translations.ms.tags for the English tags (null when none has Malay). */
export function tagsMsFrom(tags, typed) {
  const list = (tags ?? []).map((t) => text(tagMsFor(t, typed)));
  return list.some(Boolean) ? list : null;
}

/** The typed-Malay map for the form, from a stored tags list. */
export function tagMapFrom(tags, msTags) {
  const map = {};
  (tags ?? []).forEach((t, i) => {
    const m = Array.isArray(msTags) ? text(msTags[i]) : '';
    if (m && m !== SUGGESTED_TAGS_MS[t]) map[t] = m;
  });
  return map;
}
