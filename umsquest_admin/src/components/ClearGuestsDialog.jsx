import { useEffect, useRef, useState } from 'react';
import { clearGuests, findInactiveGuests } from '../data/userActions';

const CONFIRM_WORD = 'CLEAR';
const DAY_OPTIONS = [30, 60, 90];
const fmt = (n) => n.toLocaleString('en-MY');
const plural = (n, one, many) => `${fmt(n)} ${n === 1 ? one : many}`;
const day = (d) => (d ? d.toLocaleDateString('en-MY', { day: 'numeric', month: 'short', year: 'numeric' }) : '—');

/**
 * Clear inactive guests: pick 30/60/90 days → preview the list → type CLEAR →
 * each guest is deleted the same way as Delete account.
 */
export default function ClearGuestsDialog({ users, adminId, onClose }) {
  // Snapshot: cleared guests drop out of the live list while this runs.
  const [snapshot] = useState(users);
  const [days, setDays] = useState(30);
  const [phase, setPhase] = useState('pick'); // pick | working | done
  const [found, setFound] = useState({ loading: true, error: null, inactive: [], unfinished: [] });
  const [typed, setTyped] = useState('');
  const [progress, setProgress] = useState({ done: 0, total: 0 });
  const [result, setResult] = useState(null);
  const inputRef = useRef(null);

  useEffect(() => {
    let cancelled = false;
    setFound((f) => ({ ...f, loading: true, error: null }));
    findInactiveGuests(snapshot, days)
      .then((r) => !cancelled && setFound({ loading: false, error: null, ...r }))
      .catch((error) => {
        console.warn('[clear guests]', error);
        if (!cancelled) setFound({ loading: false, error, inactive: [], unfinished: [] });
      });
    return () => {
      cancelled = true;
    };
  }, [snapshot, days]);

  useEffect(() => {
    const onKey = (e) => {
      if (e.key !== 'Escape') return;
      e.stopPropagation();
      if (phase !== 'working') onClose();
    };
    window.addEventListener('keydown', onKey, true);
    return () => window.removeEventListener('keydown', onKey, true);
  }, [phase, onClose]);

  const ids = [...found.inactive.map((g) => g.user.id), ...found.unfinished.map((u) => u.id)];
  const canConfirm = !found.loading && ids.length > 0 && typed.trim().toUpperCase() === CONFIRM_WORD;

  async function run() {
    setPhase('working');
    const r = await clearGuests(ids, { adminId, onProgress: (done, total) => setProgress({ done, total }) });
    setResult(r);
    setPhase('done');
  }

  return (
    <div className="modal-layer" role="alertdialog" aria-modal="true" aria-labelledby="clear-guests-title">
      <button type="button" className="modal-backdrop" aria-label="Close" onClick={() => phase !== 'working' && onClose()} />
      <div className="modal wide">
        {phase === 'pick' && (
          <>
            <span className="modal-icon danger">!</span>
            <h3 id="clear-guests-title">Clear inactive guests</h3>
            <p className="modal-message">
              Removes guest players who haven't played for a while, the same way Delete account does. Registered users
              and guests who saved their account are never included. It can't be undone.
            </p>
            <div className="clear-guests-days">
              <span>No activity for</span>
              <div className="segmented" role="tablist" aria-label="Inactive for">
                {DAY_OPTIONS.map((d) => (
                  <button
                    key={d}
                    type="button"
                    role="tab"
                    aria-selected={days === d}
                    className={days === d ? 'on' : ''}
                    onClick={() => setDays(d)}
                    disabled={found.loading}
                  >
                    {d}+ days
                  </button>
                ))}
              </div>
            </div>

            {found.error ? (
              <p className="empty">Could not check guest activity ({found.error.code ?? 'error'}).</p>
            ) : found.loading ? (
              <p className="empty">Checking guest activity…</p>
            ) : ids.length === 0 ? (
              <p className="empty">No guests have been inactive for {days}+ days.</p>
            ) : (
              <>
                <p className="modal-message">
                  <strong>{plural(found.inactive.length, 'guest has', 'guests have')}</strong> had no activity for{' '}
                  {days}+ days
                  {found.unfinished.length > 0 &&
                    `, plus ${plural(found.unfinished.length, 'guest deletion', 'guest deletions')} that didn't finish`}
                  .
                </p>
                <ul className="clear-guests-list">
                  {found.inactive.map((g) => (
                    <li key={g.user.id}>
                      <strong>{g.user.displayName}</strong>
                      <span>
                        Started {day(g.user.createdAt)} · last active {day(g.lastActive)} ·{' '}
                        {plural(g.quests, 'quest', 'quests')}
                      </span>
                    </li>
                  ))}
                  {found.unfinished.map((u) => (
                    <li key={u.id}>
                      <strong>{u.displayName}</strong>
                      <span className="chip chip-danger">Deletion unfinished</span>
                    </li>
                  ))}
                </ul>
                <ul className="delete-summary">
                  <li>Profile, quest progress, badges, rewards, notifications and photos</li>
                  <li className="keep">Feedback they sent is kept, without their name</li>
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
              </>
            )}

            <div className="modal-actions">
              <button type="button" className="btn btn-ghost" onClick={onClose}>
                Cancel
              </button>
              <button type="button" className="btn btn-danger" disabled={!canConfirm} onClick={run}>
                {ids.length > 0 && !found.loading ? `Clear ${plural(ids.length, 'guest', 'guests')}` : 'Clear guests'}
              </button>
            </div>
          </>
        )}

        {phase === 'working' && (
          <div className="modal-working">
            <div className="spinner" />
            <h3 id="clear-guests-title">Clearing guests…</h3>
            <p className="modal-message">
              {fmt(Math.min(progress.done + 1, progress.total))} of {fmt(progress.total)}. Keep this page open.
            </p>
          </div>
        )}

        {phase === 'done' && result && (
          <>
            <span className={`modal-icon ${result.failed.length ? 'danger' : 'primary'}`}>
              {result.failed.length ? '!' : '✓'}
            </span>
            <h3 id="clear-guests-title">{plural(result.cleared, 'guest', 'guests')} cleared</h3>
            {result.failed.length > 0 && (
              <p className="modal-message">
                {plural(result.failed.length, "guest wasn't", "guests weren't")} fully cleared and{' '}
                {result.failed.length === 1 ? 'is' : 'are'} marked "Deletion unfinished".{' '}
                {result.permissionDenied
                  ? 'Firestore blocked part of it. Make sure the latest rules are published, then run Clear again.'
                  : 'Run Clear inactive guests again to finish.'}
              </p>
            )}
            <p className="modal-message">
              Their guest sign-ins stay in Firebase Authentication. That's harmless: guests have no email, and if the
              device opens the app again it shows "Account Removed" and they can start a new guest.
            </p>
            <div className="modal-actions">
              <button type="button" className="btn btn-primary" onClick={onClose}>
                Done
              </button>
            </div>
          </>
        )}
      </div>
    </div>
  );
}
