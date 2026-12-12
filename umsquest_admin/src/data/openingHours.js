import { cleanMs, text } from './translations';

// ---------------------------------------------------------------------------
// Different opening hours at different times of the year, on locations/{id}:
//   openingHours: string        the usual hours (the app has always read this)
//   openingHoursLabel: string   when the usual hours apply, e.g. "Semester";
//                               '' while there are no other hours
//   extraHours: [{ id, label, hours }]   e.g. { label: 'Semester break', hours: 'Mon – Fri, 9:00 AM – 4:00 PM' }
// Bahasa Melayu: translations.ms.openingHoursLabel and
//   translations.ms.extraHours [{ id, label?, hours? }], matched by id.
// ---------------------------------------------------------------------------

export const HOURS_EXTRA_MAX = 6;

/** Suggested labels, with their built-in Malay. */
export const HOURS_LABELS = [
  { label: 'Semester', ms: 'Semester' },
  { label: 'Semester break', ms: 'Cuti semester' },
  { label: 'Exam weeks', ms: 'Minggu peperiksaan' },
  { label: 'Public holidays', ms: 'Cuti umum' },
  { label: 'Ramadan', ms: 'Ramadan' },
];

/** The label given to the usual hours once other hours are added. */
export const MAIN_HOURS_LABEL = 'Semester';

const MS_BY_LABEL = Object.fromEntries(HOURS_LABELS.map((l) => [l.label.toLowerCase(), l.ms]));

const msById = (ms) => new Map((Array.isArray(ms?.extraHours) ? ms.extraHours : []).filter((h) => h?.id).map((h) => [h.id, h]));

let nextId = 0;
export const newExtraHours = (label = '') => ({ id: `hr_${Date.now().toString(36)}_${++nextId}`, label, hours: '' });

/** extraHours as stored on a document, or []. */
export function extraHoursOf(d) {
  if (!Array.isArray(d?.extraHours)) return [];
  return d.extraHours
    .filter((h) => h && typeof h === 'object' && typeof h.id === 'string')
    .map((h) => ({ id: h.id, label: text(h.label), hours: text(h.hours) }));
}

/** The fields to save: the usual hours carry a label only next to other hours. */
export function hoursFieldsFrom(values) {
  const extraHours = extraHoursOf(values);
  return {
    openingHours: values.openingHours.trim(),
    openingHoursLabel: extraHours.length ? values.openingHoursLabel.trim() : '',
    extraHours,
  };
}

/** Problems with the hours: { main?, extra?: { [id]: message } }, or undefined. */
export function hoursErrors(values) {
  if (values.extraHours.length === 0) return undefined;
  const problem = (label, hours) => {
    if (!text(label)) return 'Say when these hours apply, e.g. Semester break.';
    if (!text(hours)) return 'Enter the hours, or choose “Closed”.';
    return undefined;
  };
  const main = problem(values.openingHoursLabel, values.openingHours);
  const extra = {};
  const seen = new Set([text(values.openingHoursLabel).toLowerCase()]);
  for (const h of values.extraHours) {
    const key = text(h.label).toLowerCase();
    const found = problem(h.label, h.hours) ?? (seen.has(key) ? `There are already hours for “${text(h.label)}”.` : undefined);
    if (found) extra[h.id] = found;
    seen.add(key);
  }
  const hasExtra = Object.keys(extra).length > 0;
  if (!main && !hasExtra) return undefined;
  return { ...(main ? { main } : {}), ...(hasExtra ? { extra } : {}) };
}

/** The Malay for a label: what the admin typed, else the built-in Malay for a suggested label. */
export function hoursLabelMs(label, typed) {
  return typeof typed === 'string' ? typed : MS_BY_LABEL[text(label).toLowerCase()] ?? '';
}

// The Malay typed for a label. The built-in Malay isn't kept as typed, so it
// follows the label if the admin renames it.
function typedLabelMs(label, malay) {
  const m = text(malay);
  return m && m !== MS_BY_LABEL[text(label).toLowerCase()] ? m : undefined;
}

/** Malay for the form, from a normalized location (its translations.ms in location.ms). */
export function hoursMsForForm({ ms, openingHoursLabel, extraHours }) {
  const stored = msById(ms);
  return {
    openingHoursLabel: typedLabelMs(openingHoursLabel, ms?.openingHoursLabel),
    extraHours: Object.fromEntries(
      extraHours
        .filter((h) => stored.has(h.id))
        .map((h) => [h.id, { label: typedLabelMs(h.label, stored.get(h.id).label), hours: text(stored.get(h.id).hours) }]),
    ),
  };
}

/** translations.ms.openingHoursLabel and extraHours to save (empty when there are no other hours). */
export function hoursMsFrom(values) {
  const extra = extraHoursOf(values);
  if (extra.length === 0) return { openingHoursLabel: '', extraHours: [] };
  const list = extra
    .map((h) => {
      const own = values.ms.extraHours[h.id] ?? {};
      return cleanMs({ label: hoursLabelMs(h.label, own.label), hours: own.hours ?? '' });
    })
    .map((m, i) => (m ? { id: extra[i].id, ...m } : null))
    .filter(Boolean);
  return { openingHoursLabel: hoursLabelMs(values.openingHoursLabel, values.ms.openingHoursLabel), extraHours: list };
}

/**
 * Every line of opening hours to show: [{ label, hours }]. A location with
 * only its usual hours gives one line without a label.
 * ms: its translations.ms, to get the Malay (English where there is none).
 */
export function hoursLines(location, ms = null) {
  const pick = (en, malay) => (ms && text(malay)) || text(en);
  const usual = pick(location.openingHours, ms?.openingHours);
  const extra = location.extraHours ?? [];
  if (extra.length === 0) return usual ? [{ label: '', hours: usual }] : [];
  const stored = msById(ms);
  return [
    { label: pick(location.openingHoursLabel, ms?.openingHoursLabel), hours: usual },
    ...extra.map((h) => ({ label: pick(h.label, stored.get(h.id)?.label), hours: pick(h.hours, stored.get(h.id)?.hours) })),
  ].filter((l) => l.hours);
}
