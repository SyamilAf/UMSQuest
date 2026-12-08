import { useEffect, useState } from 'react';
import { useAuth } from '../auth/AuthContext';
import { ADMIN_PORTAL_VERSION, MOBILE_APP_VERSION, TECH_STACK } from '../config/appInfo';
import { saveLegalDoc } from '../data/settingsActions';
import { BmMissingChip, LangSwitch } from './LangBits';
import { browserTimeZone, formatInZone, useGeneralSettings, useLegalDocs } from '../data/settingsData';

const LEGAL = [
  { key: 'terms', label: 'Terms of Service', labelMs: 'Terma Perkhidmatan', icon: '📄' },
  { key: 'privacy', label: 'Privacy Policy', labelMs: 'Dasar Privasi', icon: '🔒' },
];
const LEGAL_MAX = 20000; // characters per document, in each language

const wordCount = (t) => t.split(/\s+/).filter(Boolean).length.toLocaleString('en-MY');
const day = (d, tz) => formatInZone(d, tz, { weekday: undefined, hour: undefined, minute: undefined });

/**
 * One legal document, in English and Bahasa Melayu (a language tab). Each
 * language keeps its own "last updated" date, which moves only when that
 * language's text changes.
 */
function LegalEditor({ doc, legal, tz, onClose, onSaved }) {
  const { user: admin } = useAuth();
  const initialEn = legal[doc.key];
  const initialMs = legal[`${doc.key}Ms`];
  const [lang, setLang] = useState('en');
  const [en, setEn] = useState(initialEn);
  const [ms, setMs] = useState(initialMs);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const bm = lang === 'ms';

  useEffect(() => {
    const onKey = (e) => e.key === 'Escape' && !busy && onClose();
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [busy, onClose]);

  const enChanged = en.trim() !== initialEn.trim();
  const msChanged = ms.trim() !== initialMs.trim();
  const text = bm ? ms : en;
  const changed = bm ? msChanged : enChanged;
  const updated = legal[bm ? `${doc.key}MsUpdatedAt` : `${doc.key}UpdatedAt`];

  async function save() {
    if (en.length > LEGAL_MAX || ms.length > LEGAL_MAX) {
      setLang(en.length > LEGAL_MAX ? 'en' : 'ms');
      return;
    }
    setBusy(true);
    setError('');
    try {
      await saveLegalDoc(doc.key, { en: enChanged ? en : undefined, ms: msChanged ? ms : undefined }, admin);
      const langs = [enChanged && 'English', msChanged && 'Bahasa Melayu'].filter(Boolean).join(' and ');
      onSaved(enChanged && !en.trim() ? `${doc.label} removed from the app` : `${doc.label} saved (${langs}). Players see it in the app.`);
    } catch (err) {
      console.warn('[legal]', err);
      setError(err.code === 'permission-denied' ? 'Not allowed. Publish the latest Firestore rules first.' : 'Could not save. Try again.');
      setBusy(false);
    }
  }

  return (
    <div className="modal-layer" role="dialog" aria-modal="true" aria-label={`Edit ${doc.label}`}>
      <button type="button" className="modal-backdrop" aria-label="Close" onClick={() => !busy && onClose()} />
      <div className={`modal st-legal-modal ${bm ? 'bm' : ''}`}>
        <h3>{doc.label}</h3>
        <p className="modal-message">Plain text. Blank lines start a new paragraph. Shown in the app under Settings › About.</p>
        <LangSwitch
          lang={lang}
          onChange={setLang}
          missing={en.trim() && !ms.trim() ? 1 : 0}
          hint={{
            en: 'The Malay version is on the Bahasa Melayu tab.',
            ms: 'For players who use the app in Bahasa Melayu. Left empty, they see the English.',
          }}
        />
        {bm ? (
          <div className="st-legal-bm">
            <div className={`st-legal-ref ${en.trim() ? '' : 'empty'}`} aria-label={`${doc.label} in English`}>
              <b>EN</b>
              {en.trim() || 'No English text yet'}
            </div>
            <textarea
              key="ms"
              className="st-legal-text"
              value={ms}
              onChange={(e) => setMs(e.target.value)}
              autoFocus
              aria-label={`${doc.label} in Bahasa Melayu`}
              placeholder={`Tulis ${doc.labelMs} di sini…`}
            />
          </div>
        ) : (
          <textarea
            key="en"
            className="st-legal-text"
            value={en}
            onChange={(e) => setEn(e.target.value)}
            autoFocus
            aria-label={`${doc.label} in English`}
            placeholder={`Write the ${doc.label.toLowerCase()} here…`}
          />
        )}
        <small className={text.length > LEGAL_MAX ? 'field-error' : 'form-hint inline'}>
          {text.length.toLocaleString('en-MY')}/{LEGAL_MAX.toLocaleString('en-MY')} characters
          {' · '}
          {changed ? 'saving sets a new “last updated” date for this language' : updated ? `last updated ${day(updated, tz)}` : 'not saved yet'}
        </small>
        {bm && !en.trim() && ms.trim() && (
          <small className="field-warn">There’s no English text yet. Players using the app in English still see “not published yet”.</small>
        )}
        {error && <div className="form-error">{error}</div>}
        <div className="modal-actions">
          <button type="button" className="btn btn-ghost" onClick={onClose} disabled={busy}>
            Cancel
          </button>
          <button
            type="button"
            className="btn btn-primary"
            onClick={save}
            disabled={busy || en.length > LEGAL_MAX || ms.length > LEGAL_MAX || (!enChanged && !msChanged)}
          >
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
            const textMs = legal[`${d.key}Ms`];
            const updated = legal[`${d.key}UpdatedAt`];
            const updatedMs = legal[`${d.key}MsUpdatedAt`];
            return (
              <li key={d.key}>
                <span className="st-legal-icon" aria-hidden>
                  {d.icon}
                </span>
                <div>
                  <strong>{d.label}</strong>
                  {loading ? (
                    <small>Loading…</small>
                  ) : (
                    <>
                      <small>
                        {text
                          ? `English · ${wordCount(text)} words${updated ? ` · updated ${day(updated, tz)}` : ''}`
                          : 'English · not written yet. Players see “not published yet” in the app.'}
                      </small>
                      <small>
                        {textMs
                          ? `Bahasa Melayu · ${wordCount(textMs)} words${updatedMs ? ` · updated ${day(updatedMs, tz)}` : ''}`
                          : text
                            ? 'Bahasa Melayu · not written yet, so the app shows the English'
                            : 'Bahasa Melayu · not written yet'}
                      </small>
                    </>
                  )}
                </div>
                <span className="st-legal-chips">
                  <span className={`chip ${text ? 'chip-ok' : 'chip-muted'}`}>{text ? 'Published' : 'Empty'}</span>
                  {!loading && text && !textMs && <BmMissingChip title="No Bahasa Melayu version yet" />}
                </span>
                <button type="button" className="btn btn-ghost" disabled={loading} onClick={() => setEditing(d)}>
                  {text || textMs ? 'Edit' : 'Write'}
                </button>
              </li>
            );
          })}
        </ul>
      </section>

      {editing && (
        <LegalEditor
          doc={editing}
          legal={legal}
          tz={tz}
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
