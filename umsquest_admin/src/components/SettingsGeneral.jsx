import { useEffect, useState } from 'react';
import { useAuth } from '../auth/AuthContext';
import { saveGeneralSettings } from '../data/settingsActions';
import { LANGUAGES, TIME_ZONES, browserTimeZone, formatInZone, sameClock, useGeneralSettings } from '../data/settingsData';
import { useMinuteTick } from '../data/notificationsData';

const LIMITS = { appName: 40, tagline: 120, organization: 80 };
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const pick = (g) => ({
  appName: g.appName,
  tagline: g.tagline,
  organization: g.organization,
  supportEmail: g.supportEmail,
  defaultLanguage: g.defaultLanguage,
  timeZone: g.timeZone,
});

function validate(v) {
  const e = {};
  if (!v.appName.trim()) e.appName = 'Enter the system name.';
  for (const [k, max] of Object.entries(LIMITS)) if (v[k].trim().length > max) e[k] = `Keep it under ${max} characters.`;
  if (v.supportEmail.trim() && !EMAIL_RE.test(v.supportEmail.trim())) e.supportEmail = 'Enter a valid email address.';
  return e;
}

export default function SettingsGeneral({ onToast }) {
  const { user: admin } = useAuth();
  const { general, saved, loading } = useGeneralSettings();
  const now = useMinuteTick();
  const [values, setValues] = useState(null);
  const [errors, setErrors] = useState({});
  const [saving, setSaving] = useState(false);
  const [saveError, setSaveError] = useState('');

  const serverKey = JSON.stringify(pick(general));
  const [touched, setTouched] = useState(false);

  // Load once, and follow changes made elsewhere while nothing is being edited.
  useEffect(() => {
    if (!loading && !touched) setValues(JSON.parse(serverKey));
  }, [loading, serverKey, touched]);

  if (!values) {
    return (
      <section className="panel">
        <p className="empty">Loading…</p>
      </section>
    );
  }

  const set = (key) => (e) => {
    const value = e.target.value;
    setValues((v) => ({ ...v, [key]: value }));
    setTouched(true);
    setErrors((x) => ({ ...x, [key]: undefined }));
  };
  const isDirty = touched && JSON.stringify(values) !== serverKey;

  async function save() {
    const errs = validate(values);
    setErrors(errs);
    if (Object.keys(errs).length) return;
    setSaving(true);
    setSaveError('');
    try {
      await saveGeneralSettings(values, admin);
      setTouched(false);
      onToast('General settings saved');
    } catch (err) {
      console.warn('[general settings]', err);
      setSaveError(err.code === 'permission-denied' ? 'Not allowed. Publish the latest Firestore rules first.' : 'Could not save. Try again.');
    } finally {
      setSaving(false);
    }
  }

  const browserTz = browserTimeZone();
  const clockDiffers = browserTz && !sameClock(browserTz, values.timeZone, new Date(now));

  return (
    <>
      <section className="panel form-card">
        <h3 className="form-card-title">System name and basic information</h3>
        <div className="st-fields">
          <label className="form-field">
            <span>
              System name <em>*</em>
            </span>
            <input value={values.appName} maxLength={LIMITS.appName + 10} onChange={set('appName')} />
            {errors.appName ? <small className="field-error">{errors.appName}</small> : <small className="form-hint inline">Shown in this portal and on the app’s maintenance and legal screens.</small>}
          </label>
          <label className="form-field">
            <span>Organisation</span>
            <input value={values.organization} maxLength={LIMITS.organization + 10} onChange={set('organization')} />
            {errors.organization && <small className="field-error">{errors.organization}</small>}
          </label>
          <label className="form-field st-span">
            <span>Short description</span>
            <input value={values.tagline} maxLength={LIMITS.tagline + 10} onChange={set('tagline')} />
            {errors.tagline ? (
              <small className="field-error">{errors.tagline}</small>
            ) : (
              <small className="form-hint inline">
                {values.tagline.trim().length}/{LIMITS.tagline}
              </small>
            )}
          </label>
          <label className="form-field st-span">
            <span>Support email</span>
            <input type="email" value={values.supportEmail} placeholder="e.g. umsquest@ums.edu.my" onChange={set('supportEmail')} />
            {errors.supportEmail ? (
              <small className="field-error">{errors.supportEmail}</small>
            ) : (
              <small className="form-hint inline">Players see it on the maintenance screen. Leave empty to hide it.</small>
            )}
          </label>
        </div>
      </section>

      <section className="panel form-card">
        <h3 className="form-card-title">Language and region</h3>
        <div className="st-fields">
          <label className="form-field">
            <span>Default language</span>
            <select className="select full" value={values.defaultLanguage} onChange={set('defaultLanguage')}>
              {LANGUAGES.map((l) => (
                <option key={l.key} value={l.key} disabled={l.disabled}>
                  {l.label}
                  {l.note ? ` (${l.note})` : ''}
                </option>
              ))}
            </select>
            <small className="form-hint inline">For players who haven’t picked a language in the app’s Settings. Content without Malay shows in English.</small>
          </label>
          <label className="form-field">
            <span>Time zone</span>
            <select className="select full" value={values.timeZone} onChange={set('timeZone')}>
              {TIME_ZONES.map((t) => (
                <option key={t.key} value={t.key}>
                  {t.label}
                </option>
              ))}
            </select>
            <small className="form-hint inline">Now: {formatInZone(new Date(now), values.timeZone)}</small>
          </label>
        </div>
        {clockDiffers && (
          <div className="history-note warn">
            <strong>This computer uses a different time zone ({browserTz})</strong>
            <span>Dates and times you pick in the portal follow this computer’s clock, not the time zone above.</span>
          </div>
        )}
      </section>

      <div className="st-actions">
        {saveError && <span className="form-footer-error">{saveError}</span>}
        <span className="st-saved-by">
          {general.updatedAt ? `Last saved ${formatInZone(general.updatedAt, values.timeZone)}` : saved ? '' : 'Using the default values'}
        </span>
        <button type="button" className="btn btn-ghost" disabled={!isDirty || saving} onClick={() => {
            setTouched(false);
            setErrors({});
          }}>
          Discard
        </button>
        <button type="button" className="btn btn-primary" disabled={!isDirty || saving} onClick={save}>
          {saving ? 'Saving…' : 'Save changes'}
        </button>
      </div>
    </>
  );
}
