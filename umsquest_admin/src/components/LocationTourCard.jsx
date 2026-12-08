import {
  TOUR_INTERESTS,
  TOUR_PRIORITIES,
  VISIT_MINUTES_MAX,
  VISIT_MINUTES_PRESETS,
  suggestedInterests,
} from '../data/locationsData';

const INTEREST = Object.fromEntries(TOUR_INTERESTS.map((i) => [i.key, i]));

/** "Visit time" problem for the form's validation, or undefined. */
export function visitMinutesError(values) {
  if (!values.touristHighlight) return undefined;
  const n = Number(values.visitMinutes);
  if (values.visitMinutes === '' || !Number.isInteger(n) || n < 1) return 'Enter the minutes a visitor usually spends here.';
  if (n > VISIT_MINUTES_MAX) return `Keep it to ${VISIT_MINUTES_MAX} minutes or less.`;
  return undefined;
}

/**
 * The location form's "Tours" card. Admins choose whether a place is
 * tour-worthy; the app orders the stops for each visitor.
 * set(field)(value) is the form's setter; bm shows the Malay the app uses.
 */
export default function LocationTourCard({ values, set, error, bm }) {
  const on = values.touristHighlight;
  const priority = TOUR_PRIORITIES.find((p) => p.key === values.tourPriority) ?? TOUR_PRIORITIES[1];
  const suggestions = suggestedInterests(values.category, values.tags).filter((k) => !values.interests.includes(k));

  const toggleInterest = (key) =>
    set('interests')(
      values.interests.includes(key)
        ? values.interests.filter((k) => k !== key)
        : TOUR_INTERESTS.map((i) => i.key).filter((k) => k === key || values.interests.includes(k)),
    );

  return (
    <section className="panel form-card">
      <h3 className="form-card-title">Tours</h3>
      <p className="form-hint top">
        The app builds each visitor’s tour from where they are, how much time they have and what they like. Choose
        which places belong; the app decides the order.
      </p>

      <label className="toggle-field">
        <input type="checkbox" checked={on} onChange={(e) => set('touristHighlight')(e.target.checked)} />
        <span>
          <strong>Include in visitor tours</strong>
          <small>The app can suggest this place as a tour stop.</small>
        </span>
      </label>

      {on && (
        <>
          <div className="form-field">
            <span>Priority</span>
            <div className="segmented full" role="radiogroup" aria-label="Tour priority">
              {TOUR_PRIORITIES.map((p) => (
                <button
                  key={p.key}
                  type="button"
                  role="radio"
                  aria-checked={values.tourPriority === p.key}
                  className={values.tourPriority === p.key ? 'on' : ''}
                  onClick={() => set('tourPriority')(p.key)}
                >
                  {p.label}
                </button>
              ))}
            </div>
            <small className="form-hint inline">
              {priority.hint}
              {bm && ` In Malay: “${priority.ms}”.`}
            </small>
          </div>

          <div className="form-field">
            <span>Visit time</span>
            <div className="tour-minutes">
              <label className="tour-minutes-input">
                <input
                  inputMode="numeric"
                  value={values.visitMinutes}
                  onChange={(e) => set('visitMinutes')(e.target.value.replace(/\D/g, '').slice(0, 3))}
                  aria-label="Visit time in minutes"
                  aria-invalid={!!error}
                />
                <span aria-hidden>min</span>
              </label>
              <span className="preset-row">
                {VISIT_MINUTES_PRESETS.map((m) => (
                  <button
                    key={m}
                    type="button"
                    className={`preset ${String(m) === String(values.visitMinutes) ? 'on' : ''}`}
                    aria-pressed={String(m) === String(values.visitMinutes)}
                    onClick={() => set('visitMinutes')(String(m))}
                  >
                    {m} min
                  </button>
                ))}
              </span>
            </div>
            {error ? (
              <small className="field-error">{error}</small>
            ) : (
              <small className="form-hint inline">How long a visitor usually spends here. The app fits stops into their time.</small>
            )}
          </div>

          <div className="form-field">
            <span>Interests</span>
            <div className="tag-picker" role="group" aria-label="Interests">
              {TOUR_INTERESTS.map((i) => (
                <button
                  key={i.key}
                  type="button"
                  className={`tag-toggle ${values.interests.includes(i.key) ? 'on' : ''}`}
                  aria-pressed={values.interests.includes(i.key)}
                  onClick={() => toggleInterest(i.key)}
                  title={`In Malay: ${i.ms}`}
                >
                  {bm ? i.ms : i.label}
                </button>
              ))}
            </div>
            {suggestions.length > 0 && (
              <span className="preset-row tour-suggest">
                <small>Matches the category and tags:</small>
                {suggestions.map((k) => (
                  <button key={k} type="button" className="preset" onClick={() => toggleInterest(k)}>
                    + {bm ? INTEREST[k].ms : INTEREST[k].label}
                  </button>
                ))}
              </span>
            )}
            {values.interests.length === 0 ? (
              <small className="field-warn">Choose at least one, so the app can match this place to what visitors like.</small>
            ) : (
              <small className="form-hint inline">
                {bm ? 'Interest names come with their Malay built in.' : 'Visitors pick their interests in the app. Fixed list, Malay built in.'}
              </small>
            )}
          </div>
        </>
      )}

      <label className="toggle-field">
        <input type="checkbox" checked={values.isEntryPoint} onChange={(e) => set('isEntryPoint')(e.target.checked)} />
        <span>
          <strong>Good place to start a tour</strong>
          <small>Tours can begin here when a visitor is still far from the stops, e.g. the main gate or EcoCampus.</small>
        </span>
      </label>
    </section>
  );
}
