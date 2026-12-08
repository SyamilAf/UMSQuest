import { useEffect, useRef, useState } from 'react';
import { deleteUserAccount } from '../data/userActions';

const CONFIRM_WORD = 'DELETE';
const plural = (n, one, many) => `${n} ${n === 1 ? one : many}`;
const PROJECT_ID = import.meta.env.VITE_FIREBASE_PROJECT_ID;
const CONSOLE_URL = `https://console.firebase.google.com/project/${PROJECT_ID}/authentication/users`;

function CopyRow({ label, value }) {
  const [copied, setCopied] = useState(false);
  return (
    <div className="copy-row">
      <span>{label}</span>
      <code>{value || '—'}</code>
      {value && (
        <button
          type="button"
          className="copy-btn"
          onClick={async () => {
            try {
              await navigator.clipboard.writeText(value);
              setCopied(true);
              setTimeout(() => setCopied(false), 1500);
            } catch {
              /* clipboard blocked: ignore */
            }
          }}
        >
          {copied ? 'Copied' : 'Copy'}
        </button>
      )}
    </div>
  );
}

/**
 * Three steps: confirm (type DELETE) → working (progress) → done (remove the
 * sign-in in Firebase Console). Also used to finish a deletion that stopped.
 */
export default function DeleteUserDialog({ user, adminId, recordCounts, resuming = false, onCancel, onDeleted }) {
  const [phase, setPhase] = useState('confirm'); // confirm | working | done | error
  const [typed, setTyped] = useState('');
  const [progress, setProgress] = useState('');
  const inputRef = useRef(null);
  // Keep the sign-in details: the profile is wiped during deletion.
  const [identity] = useState({ id: user.id, email: user.email, name: user.displayName, isGuest: user.isGuest });

  useEffect(() => {
    if (phase === 'confirm') inputRef.current?.focus();
  }, [phase]);

  useEffect(() => {
    const onKey = (e) => {
      if (e.key !== 'Escape') return;
      e.stopPropagation();
      if (phase === 'confirm' || phase === 'error') onCancel();
    };
    window.addEventListener('keydown', onKey, true);
    return () => window.removeEventListener('keydown', onKey, true);
  }, [phase, onCancel]);

  async function run() {
    setPhase('working');
    try {
      await deleteUserAccount(identity.id, { adminId, onProgress: setProgress });
      setPhase('done');
    } catch (error) {
      console.warn('[delete user]', error);
      setProgress(
        error?.code === 'permission-denied'
          ? 'Firestore blocked part of the deletion. Make sure the latest rules are published, then try again.'
          : 'The deletion stopped before finishing. The account is locked, and you can try again to finish it.',
      );
      setPhase('error');
    }
  }

  const canConfirm = typed.trim().toUpperCase() === CONFIRM_WORD;

  return (
    <div className="modal-layer" role="alertdialog" aria-modal="true" aria-labelledby="delete-title">
      <button
        type="button"
        className="modal-backdrop"
        aria-label="Cancel"
        onClick={() => (phase === 'confirm' || phase === 'error') && onCancel()}
      />
      <div className="modal">
        {phase === 'confirm' && (
          <>
            <span className="modal-icon danger">!</span>
            <h3 id="delete-title">
              {resuming ? `Finish deleting ${identity.name}?` : `Delete ${identity.name}'s account?`}
            </h3>
            <p className="modal-message">
              This permanently erases their profile and progress from UMSQuest. It can't be undone.
            </p>
            <ul className="delete-summary">
              <li>Profile, photo, banner and student details</li>
              {recordCounts && (
                <li>
                  {plural(recordCounts.quests, 'completed quest', 'completed quests')},{' '}
                  {plural(recordCounts.badges, 'badge', 'badges')},{' '}
                  {plural(recordCounts.rewards, 'reward claim', 'reward claims')}
                </li>
              )}
              <li>Notifications and leaderboard entry</li>
              <li className="keep">Feedback they sent is kept, without their name</li>
              <li className="keep">Past event results keep their rank, shown as “Deleted player”</li>
            </ul>
            <label className="field modal-field">
              <span>
                Type <strong>{CONFIRM_WORD}</strong> to confirm
              </span>
              <input
                ref={inputRef}
                value={typed}
                onChange={(e) => setTyped(e.target.value)}
                onKeyDown={(e) => e.key === 'Enter' && canConfirm && run()}
                autoComplete="off"
                spellCheck={false}
              />
            </label>
            <div className="modal-actions">
              <button type="button" className="btn btn-ghost" onClick={onCancel}>
                Cancel
              </button>
              <button type="button" className="btn btn-danger" disabled={!canConfirm} onClick={run}>
                Delete account
              </button>
            </div>
          </>
        )}

        {phase === 'working' && (
          <div className="modal-working">
            <div className="spinner" />
            <h3 id="delete-title">Deleting account…</h3>
            <p className="modal-message">{progress}</p>
          </div>
        )}

        {phase === 'error' && (
          <>
            <span className="modal-icon danger">!</span>
            <h3 id="delete-title">Deletion not finished</h3>
            <p className="modal-message">{progress}</p>
            <div className="modal-actions">
              <button type="button" className="btn btn-ghost" onClick={onCancel}>
                Close
              </button>
              <button type="button" className="btn btn-danger" onClick={run}>
                Try again
              </button>
            </div>
          </>
        )}

        {phase === 'done' && (
          <>
            <span className="modal-icon primary">✓</span>
            <h3 id="delete-title">Account data deleted</h3>
            {identity.isGuest ? (
              <p className="modal-message">
                Last step: delete their guest sign-in in Firebase Console. Guests have no email, so search for the
                User ID, then choose <strong>Delete account</strong>.
              </p>
            ) : (
              <p className="modal-message">
                Last step: delete their sign-in in Firebase Console so the email address can be registered again.
                Search for the email or User ID, then choose <strong>Delete account</strong>.
              </p>
            )}
            <div className="copy-box">
              {!identity.isGuest && <CopyRow label="Email" value={identity.email} />}
              <CopyRow label="User ID" value={identity.id} />
            </div>
            <div className="modal-actions">
              <button type="button" className="btn btn-ghost" onClick={onDeleted}>
                Done
              </button>
              <a className="btn btn-primary" href={CONSOLE_URL} target="_blank" rel="noreferrer">
                Open Firebase Console ↗
              </a>
            </div>
          </>
        )}
      </div>
    </div>
  );
}
