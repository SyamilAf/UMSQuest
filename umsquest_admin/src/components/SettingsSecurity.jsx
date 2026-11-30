import { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { SettingsIcon } from './SettingsBits';
import { useAuth } from '../auth/AuthContext';
import { changeAdminPassword, passwordErrorText, sendAdminResetEmail } from '../data/settingsActions';
import { formatInZone, useAdminAccounts, useGeneralSettings } from '../data/settingsData';

const MIN = 8;

/** Where Firebase keeps this browser's sign-in (set by "Remember this device" on the login page). */
function rememberedHere() {
  try {
    for (let i = 0; i < window.sessionStorage.length; i++) {
      if (window.sessionStorage.key(i)?.startsWith('firebase:authUser:')) return false;
    }
  } catch {
    /* storage blocked */
  }
  return true;
}

function PasswordInput({ value, onChange, show, autoComplete, placeholder }) {
  return <input type={show ? 'text' : 'password'} value={value} autoComplete={autoComplete} placeholder={placeholder} onChange={(e) => onChange(e.target.value)} />;
}

export default function SettingsSecurity({ onToast }) {
  const { user, logout } = useAuth();
  const navigate = useNavigate();
  const { general } = useGeneralSettings();
  const { admins, loading: adminsLoading } = useAdminAccounts();
  const tz = general.timeZone;

  const [pw, setPw] = useState({ current: '', next: '', confirm: '' });
  const [show, setShow] = useState(false);
  const [pwError, setPwError] = useState('');
  const [busy, setBusy] = useState('');
  const [copied, setCopied] = useState(false);

  const me = admins.find((a) => a.id === user?.uid);
  const name = me?.displayName || me?.name || user?.displayName || 'Administrator';
  const created = user?.metadata?.creationTime ? new Date(user.metadata.creationTime) : null;
  const lastSignIn = user?.metadata?.lastSignInTime ? new Date(user.metadata.lastSignInTime) : null;

  const rules = [
    { ok: pw.next.length >= MIN, label: `At least ${MIN} characters` },
    { ok: /[A-Za-z]/.test(pw.next) && /\d/.test(pw.next), label: 'Letters and numbers' },
    { ok: !!pw.next && pw.next !== pw.current, label: 'Different from the current one' },
  ];
  const canSubmit = pw.current && rules.every((r) => r.ok) && pw.confirm === pw.next;

  const setField = (k) => (v) => {
    setPw((p) => ({ ...p, [k]: v }));
    setPwError('');
  };

  async function submitPassword(e) {
    e.preventDefault();
    if (pw.confirm !== pw.next) {
      setPwError('The new passwords don’t match.');
      return;
    }
    if (!canSubmit) return;
    setBusy('pw');
    setPwError('');
    try {
      await changeAdminPassword(pw.current, pw.next);
      setPw({ current: '', next: '', confirm: '' });
      setShow(false);
      onToast('Password changed. Use the new one next time you sign in.');
    } catch (err) {
      console.warn('[password]', err.code);
      setPwError(passwordErrorText(err));
    } finally {
      setBusy('');
    }
  }

  async function sendReset() {
    setBusy('reset');
    try {
      const email = await sendAdminResetEmail();
      onToast(`Reset link sent to ${email}`);
    } catch (err) {
      console.warn('[reset]', err.code);
      onToast(passwordErrorText(err));
    } finally {
      setBusy('');
    }
  }

  async function copyUid() {
    try {
      await navigator.clipboard.writeText(user.uid);
      setCopied(true);
      setTimeout(() => setCopied(false), 1500);
    } catch {
      /* clipboard blocked */
    }
  }

  return (
    <>
      <section className="panel form-card">
        <h3 className="form-card-title">Admin account</h3>
        <div className="st-account">
          <span className="st-avatar">{(name[0] || 'A').toUpperCase()}</span>
          <div>
            <strong>{name}</strong>
            <span>{user?.email}</span>
          </div>
          <div className="st-account-chips">
            <span className="chip chip-ok">Admin</span>
            <span className={`chip ${user?.emailVerified ? 'chip-ok' : 'chip-muted'}`}>{user?.emailVerified ? 'Email verified' : 'Email not verified'}</span>
          </div>
        </div>
        <dl className="info-grid">
          <dt>Email</dt>
          <dd>{user?.email}</dd>
          <dt>User ID</dt>
          <dd className="mono">
            <span>{user?.uid}</span>
            <button type="button" className="btn btn-ghost st-copy" onClick={copyUid}>
              {copied ? 'Copied' : 'Copy'}
            </button>
          </dd>
          <dt>Account created</dt>
          <dd>{created ? formatInZone(created, tz) : '—'}</dd>
          <dt>Last sign-in</dt>
          <dd>{lastSignIn ? formatInZone(lastSignIn, tz) : '—'}</dd>
          <dt>This browser</dt>
          <dd>{rememberedHere() ? 'Stays signed in (remembered device)' : 'Signs out when the browser closes'}</dd>
        </dl>
        <div className="st-row-actions">
          <button
            type="button"
            className="btn btn-ghost"
            onClick={async () => {
              await logout();
              navigate('/login', { replace: true });
            }}
          >
            Sign out of this browser
          </button>
        </div>
      </section>

      <section className="panel form-card">
        <h3 className="form-card-title">Change password</h3>
        <form className="st-password" onSubmit={submitPassword}>
          <input type="text" autoComplete="username" value={user?.email ?? ''} readOnly hidden />
          <label className="form-field">
            <span>Current password</span>
            <PasswordInput value={pw.current} onChange={setField('current')} show={show} autoComplete="current-password" />
          </label>
          <div className="st-fields">
            <label className="form-field">
              <span>New password</span>
              <PasswordInput value={pw.next} onChange={setField('next')} show={show} autoComplete="new-password" />
            </label>
            <label className="form-field">
              <span>Confirm new password</span>
              <PasswordInput value={pw.confirm} onChange={setField('confirm')} show={show} autoComplete="new-password" />
              {pw.confirm && pw.confirm !== pw.next && <small className="field-error">Doesn’t match the new password.</small>}
            </label>
          </div>
          <ul className="st-rules">
            {rules.map((r) => (
              <li key={r.label} className={r.ok ? 'ok' : ''}>
                <SettingsIcon name="check" size={14} />
                {r.label}
              </li>
            ))}
          </ul>
          <label className="st-show">
            <input type="checkbox" checked={show} onChange={(e) => setShow(e.target.checked)} /> Show passwords
          </label>
          {pwError && <div className="form-error">{pwError}</div>}
          <div className="st-row-actions">
            <button type="button" className="btn-link" disabled={!!busy} onClick={sendReset}>
              {busy === 'reset' ? 'Sending…' : 'Forgot it? Email me a reset link'}
            </button>
            <span className="form-footer-spacer" />
            <button type="submit" className="btn btn-primary" disabled={!canSubmit || !!busy}>
              {busy === 'pw' ? 'Updating…' : 'Update password'}
            </button>
          </div>
        </form>
      </section>

      <section className="panel form-card">
        <h3 className="form-card-title">Sign-in security</h3>
        <ul className="st-secure-list">
          <li>
            <SettingsIcon name="lock" size={18} />
            <div>
              <strong>Firebase Authentication</strong>
              <span>Admins sign in with email and password. Passwords are never stored in this portal or the database.</span>
            </div>
          </li>
          <li>
            <SettingsIcon name="security" size={18} />
            <div>
              <strong>Admin role check</strong>
              <span>Every sign-in checks this account’s admin role in Firestore. Player accounts are refused.</span>
            </div>
          </li>
          <li>
            <SettingsIcon name="security" size={18} />
            <div>
              <strong>Database rules</strong>
              <span>Firestore rules check the admin role on every change, so content can’t be edited from outside the portal.</span>
            </div>
          </li>
          <li>
            <SettingsIcon name="lock" size={18} />
            <div>
              <strong>Repeated wrong passwords</strong>
              <span>Firebase blocks sign-in for a while after too many failed attempts.</span>
            </div>
          </li>
        </ul>
        <div className="st-admins">
          <h4>
            Admin accounts <span className="form-card-count">{adminsLoading ? '…' : admins.length}</span>
          </h4>
          {adminsLoading ? (
            <p className="empty">Loading…</p>
          ) : (
            <ul>
              {admins.map((a) => (
                <li key={a.id}>
                  <span className="st-avatar small">{((a.displayName || a.email || 'A')[0] || 'A').toUpperCase()}</span>
                  <span className="st-admin-text">
                    <strong>{a.displayName || a.email || a.id}</strong>
                    {a.displayName && a.email && <small>{a.email}</small>}
                  </span>
                  {a.id === user?.uid && <span className="chip chip-muted">You</span>}
                </li>
              ))}
            </ul>
          )}
          <p className="tile-note">New admins are added in the Firebase console (role “admin” on their users document), never from the portal.</p>
        </div>
      </section>
    </>
  );
}
