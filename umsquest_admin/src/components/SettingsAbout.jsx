import { useEffect, useState } from 'react';
import { useAuth } from '../auth/AuthContext';
import { ADMIN_PORTAL_VERSION, MOBILE_APP_VERSION, TECH_STACK } from '../config/appInfo';
import { saveLegalDoc } from '../data/settingsActions';
import { browserTimeZone, formatInZone, useGeneralSettings, useLegalDocs } from '../data/settingsData';

const LEGAL = [
  { key: 'terms', label: 'Terms of Service', icon: '📄' },
  { key: 'privacy', label: 'Privacy Policy', icon: '🔒' },
];
const LEGAL_MAX = 20000;

function LegalEditor({ doc, initial, onClose, onSaved }) {
  const { user: admin } = useAuth();
  const [text, setText] = useState(initial);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');

  useEffect(() => {
    const onKey = (e) => e.key === 'Escape' && !busy && onClose();
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [busy, onClose]);

  async function save() {
    if (text.length > LEGAL_MAX) return;
    setBusy(true);
    setError('');
    try {
      await saveLegalDoc(doc.key, text, admin);
      onSaved(text.trim() ? `${doc.label} saved. Players see it in the app.` : `${doc.label} removed from the app`);
    } catch (err) {
      console.warn('[legal]', err);
      setError(err.code === 'permission-denied' ? 'Not allowed. Publish the latest Firestore rules first.' : 'Could not save. Try again.');
      setBusy(false);
    }
  }

  return (
    <div className="modal-layer" role="dialog" aria-modal="true" aria-label={`Edit ${doc.label}`}>
      <button type="button" className="modal-backdrop" aria-label="Close" onClick={() => !busy && onClose()} />
      <div className="modal st-legal-modal">
        <h3>{doc.label}</h3>
        <p className="modal-message">Plain text. Blank lines start a new paragraph. Shown in the app under Settings › About.</p>
        <textarea className="st-legal-text" value={text} onChange={(e) => setText(e.target.value)} autoFocus placeholder={`Write the ${doc.label.toLowerCase()} here…`} />
        <small className={text.length > LEGAL_MAX ? 'field-error' : 'form-hint inline'}>
          {text.length.toLocaleString('en-MY')}/{LEGAL_MAX.toLocaleString('en-MY')} characters
        </small>
        {error && <div className="form-error">{error}</div>}
        <div className="modal-actions">
          <button type="button" className="btn btn-ghost" onClick={onClose} disabled={busy}>
            Cancel
          </button>
          <button type="button" className="btn btn-primary" onClick={save} disabled={busy || text.length > LEGAL_MAX || text.trim() === initial.trim()}>
            {busy ? 'Saving…' : 'Save'}
          </button>
        </div>
      </div>
    </div>
  );
}

export default function SettingsAbout({ onToast }) {
  const { general } = useGeneralSettings();
  const { legal, loading } = useLegalDocs();
  const [editing, setEditing] = useState(null);
  const tz = general.timeZone;
  const projectId = import.meta.env.VITE_FIREBASE_PROJECT_ID || '—';

  return (
    <>
      <section className="panel st-about-hero">
        <span className="st-about-logo">🧭</span>
        <div>
          <h3>{general.appName}</h3>
          <p>{general.tagline}</p>
          {general.organization && <small>{general.organization}</small>}
        </div>
      </section>

      <section className="panel form-card">
        <h3 className="form-card-title">Application version</h3>
        <div className="progress-tiles st-versions">
          <div>
            <span>Mobile app</span>
            <strong>v{MOBILE_APP_VERSION}</strong>
          </div>
          <div>
            <span>Admin portal</span>
            <strong>v{ADMIN_PORTAL_VERSION}</strong>
          </div>
        </div>
      </section>

      <section className="panel form-card">
        <h3 className="form-card-title">System information</h3>
        <dl className="info-grid">
          {TECH_STACK.map((t) => (
            <FragmentRow key={t.label} label={t.label} value={t.value} />
          ))}
          <dt>Firebase project</dt>
          <dd>{projectId}</dd>
          <dt>Time zone</dt>
          <dd>{tz}</dd>
          <dt>This computer</dt>
          <dd>{browserTimeZone() || '—'}</dd>
        </dl>
      </section>

      <section className="panel form-card">
        <h3 className="form-card-title">Terms of Service and Privacy Policy</h3>
        <ul className="st-legal-list">
          {LEGAL.map((d) => {
            const text = legal[d.key];
            const updated = legal[`${d.key}UpdatedAt`];
            return (
              <li key={d.key}>
                <span className="st-legal-icon" aria-hidden>
                  {d.icon}
                </span>
                <div>
                  <strong>{d.label}</strong>
                  <small>
                    {loading
                      ? 'Loading…'
                      : text
                        ? `Shown in the app · ${text.split(/\s+/).filter(Boolean).length.toLocaleString('en-MY')} words${updated ? ` · updated ${formatInZone(updated, tz, { weekday: undefined, hour: undefined, minute: undefined })}` : ''}`
                        : 'Not written yet. Players see “not published yet” in the app.'}
                  </small>
                </div>
                <span className={`chip ${text ? 'chip-ok' : 'chip-muted'}`}>{text ? 'Published' : 'Empty'}</span>
                <button type="button" className="btn btn-ghost" disabled={loading} onClick={() => setEditing(d)}>
                  {text ? 'Edit' : 'Write'}
                </button>
              </li>
            );
          })}
        </ul>
      </section>

      {editing && (
        <LegalEditor
          doc={editing}
          initial={legal[editing.key]}
          onClose={() => setEditing(null)}
          onSaved={(msg) => {
            setEditing(null);
            onToast(msg);
          }}
        />
      )}
    </>
  );
}

function FragmentRow({ label, value }) {
  return (
    <>
      <dt>{label}</dt>
      <dd>{value}</dd>
    </>
  );
}
