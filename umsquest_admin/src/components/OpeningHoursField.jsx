import { HOURS_EXTRA_MAX, HOURS_LABELS, MAIN_HOURS_LABEL, hoursLabelMs, newExtraHours } from '../data/openingHours';
import { BmRef } from './LangBits';

const PRESETS = ['Open 24 hours', 'Daily, 8:00 AM – 5:00 PM', 'Mon – Fri, 8:00 AM – 5:00 PM', 'Closed'];
const PRESETS_MS = ['Dibuka 24 jam', 'Setiap hari, 8:00 pagi – 5:00 petang', 'Isnin – Jumaat, 8:00 pagi – 5:00 petang', 'Tutup'];
const HOURS_EG = 'e.g. Daily, 8:00 AM – 5:00 PM';
const HOURS_EG_MS = 'cth. Setiap hari, 8:00 pagi – 5:00 petang';

function Presets({ list, onPick }) {
  return (
    <span className="preset-row">
      {list.map((p) => (
        <button key={p} type="button" className="preset" onClick={() => onPick(p)}>
          {p}
        </button>
      ))}
    </span>
  );
}

/**
 * The location form's opening hours. Most places have one line. Adding more
 * (semester break, public holidays, ...) gives every line a "when" label;
 * the first line stays the location's usual hours.
 * set(field)(value) and setMs(field)(value) are the form's setters.
 * errors: { main?, extra?: { [id]: message } }
 */
export default function OpeningHoursField({ values, set, setMs, errors = {}, bm }) {
  const { openingHours, openingHoursLabel, extraHours, ms } = values;
  const several = extraHours.length > 0;

  if (bm) return <MalayHours values={values} setMs={setMs} />;

  const update = (id, patch) => set('extraHours')(extraHours.map((h) => (h.id === id ? { ...h, ...patch } : h)));

  function add(label) {
    if (!several && !openingHoursLabel.trim()) set('openingHoursLabel')(MAIN_HOURS_LABEL);
    set('extraHours')([...extraHours, newExtraHours(label)]);
  }

  function remove(id) {
    set('extraHours')(extraHours.filter((h) => h.id !== id));
    if (ms.extraHours[id]) {
      const { [id]: _gone, ...rest } = ms.extraHours;
      setMs('extraHours')(rest);
    }
  }

  if (!several) {
    return (
      <div className="form-field">
        <span>Opening hours</span>
        <input
          value={openingHours}
          onChange={(e) => set('openingHours')(e.target.value)}
          aria-label="Opening hours"
          placeholder={HOURS_EG}
        />
        <Presets list={PRESETS.slice(0, 3)} onPick={set('openingHours')} />
        <AddHours used={[]} onAdd={add} />
      </div>
    );
  }

  const used = [openingHoursLabel, ...extraHours.map((h) => h.label)].map((l) => l.trim().toLowerCase());
  return (
    <div className="form-field">
      <span>Opening hours</span>
      <ul className="hours-rows">
        <li className="hours-row">
          <div className="hours-fields">
            <input
              className="hours-label"
              value={openingHoursLabel}
              onChange={(e) => set('openingHoursLabel')(e.target.value)}
              maxLength={40}
              aria-label="When the usual hours apply"
              placeholder="When, e.g. Semester"
            />
            <input
              value={openingHours}
              onChange={(e) => set('openingHours')(e.target.value)}
              aria-label="Usual opening hours"
              placeholder={HOURS_EG}
            />
          </div>
          {!openingHours.trim() && <Presets list={PRESETS} onPick={set('openingHours')} />}
          {errors.main && <small className="field-error">{errors.main}</small>}
        </li>
        {extraHours.map((h) => (
          <li key={h.id} className="hours-row">
            <div className="hours-fields">
              <input
                className="hours-label"
                value={h.label}
                onChange={(e) => update(h.id, { label: e.target.value })}
                maxLength={40}
                aria-label="When these hours apply"
                placeholder="When, e.g. Semester break"
              />
              <input
                value={h.hours}
                onChange={(e) => update(h.id, { hours: e.target.value })}
                aria-label={`Opening hours for ${h.label.trim() || 'this period'}`}
                placeholder={HOURS_EG}
              />
            </div>
            <div className="cp-actions">
              <button type="button" className="danger" onClick={() => remove(h.id)} aria-label={`Remove the hours for ${h.label.trim() || 'this period'}`}>
                ✕
              </button>
            </div>
            {!h.hours.trim() && <Presets list={PRESETS} onPick={(p) => update(h.id, { hours: p })} />}
            {errors.extra?.[h.id] && <small className="field-error">{errors.extra[h.id]}</small>}
          </li>
        ))}
      </ul>
      {extraHours.length < HOURS_EXTRA_MAX && <AddHours used={used} onAdd={add} />}
      <small className="form-hint inline">Players see all of these. Campus Tours leaves the place out only when every line says it’s closed.</small>
    </div>
  );
}

/** "Add hours for: Semester break, Public holidays, ..." */
function AddHours({ used, onAdd }) {
  const labels = HOURS_LABELS.map((l) => l.label).filter((l) => l !== MAIN_HOURS_LABEL && !used.includes(l.toLowerCase()));
  return (
    <span className="preset-row hours-add">
      <small>Add different hours for:</small>
      {labels.map((l) => (
        <button key={l} type="button" className="preset" onClick={() => onAdd(l)}>
          + {l}
        </button>
      ))}
      <button type="button" className="preset" onClick={() => onAdd('')}>
        + Other
      </button>
    </span>
  );
}

/** The Malay tab: the same lines, with the English above each. */
function MalayHours({ values, setMs }) {
  const { openingHours, openingHoursLabel, extraHours, ms } = values;

  if (extraHours.length === 0) {
    return (
      <div className="form-field">
        <span>Opening hours</span>
        <BmRef text={openingHours} empty="No opening hours in English" />
        <input
          value={ms.openingHours}
          onChange={(e) => setMs('openingHours')(e.target.value)}
          aria-label="Opening hours in Malay"
          placeholder={HOURS_EG_MS}
        />
        <Presets list={PRESETS_MS.slice(0, 3)} onPick={setMs('openingHours')} />
        <small className="form-hint inline">To add hours for the semester break and other times, use the English tab.</small>
      </div>
    );
  }

  const lines = [
    {
      id: 'main',
      en: [openingHoursLabel, openingHours],
      label: hoursLabelMs(openingHoursLabel, ms.openingHoursLabel),
      hours: ms.openingHours,
      setLabel: setMs('openingHoursLabel'),
      setHours: setMs('openingHours'),
    },
    ...extraHours.map((h) => {
      const own = ms.extraHours[h.id] ?? {};
      const patch = (p) => setMs('extraHours')({ ...ms.extraHours, [h.id]: { ...own, ...p } });
      return {
        id: h.id,
        en: [h.label, h.hours],
        label: hoursLabelMs(h.label, own.label),
        hours: own.hours ?? '',
        setLabel: (label) => patch({ label }),
        setHours: (hours) => patch({ hours }),
      };
    }),
  ];
  return (
    <div className="form-field">
      <span>Opening hours</span>
      <div className="bm-list">
        {lines.map((l) => {
          const en = l.en.map((t) => t.trim()).filter(Boolean).join(': ');
          return (
            <div key={l.id} className="hours-row ms">
              <BmRef text={en} empty="No hours in English yet" />
              <div className="hours-fields">
                <input
                  className="hours-label"
                  value={l.label}
                  onChange={(e) => l.setLabel(e.target.value)}
                  maxLength={40}
                  aria-label={`Malay for “${l.en[0].trim() || 'this period'}”`}
                  placeholder="Bila, cth. Cuti semester"
                />
                <input
                  value={l.hours}
                  onChange={(e) => l.setHours(e.target.value)}
                  aria-label={`Malay opening hours for “${l.en[0].trim() || 'this period'}”`}
                  placeholder={HOURS_EG_MS}
                />
              </div>
              {!l.hours.trim() && <Presets list={PRESETS_MS} onPick={l.setHours} />}
            </div>
          );
        })}
        <small className="form-hint inline">Suggested names such as “Semester break” come with their Malay already.</small>
      </div>
    </div>
  );
}
