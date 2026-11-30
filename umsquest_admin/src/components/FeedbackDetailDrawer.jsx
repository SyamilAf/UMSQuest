import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import Avatar from './Avatar';
import ConfirmDialog from './ConfirmDialog';
import { FeedbackStatusChip, Stars, timeAgo } from './FeedbackBits';
import { TypeChip } from './UserChips';
import { useAuth } from '../auth/AuthContext';
import { deleteFeedback, replyToFeedback, saveFeedbackNote, setFeedbackStatus } from '../data/feedbackActions';
import { FEEDBACK_STATUSES, feedbackTypeOf, useFeedbackNote } from '../data/feedbackData';

const REPLY_MAX = 500;
const dateTime = (d) =>
  d ? d.toLocaleString('en-MY', { day: 'numeric', month: 'short', year: 'numeric', hour: 'numeric', minute: '2-digit' }) : '—';
const PLATFORM = { android: 'Android', ios: 'iPhone / iPad', web: 'Web', macos: 'macOS', windows: 'Windows', linux: 'Linux' };

export default function FeedbackDetailDrawer({ feedback, loading, user, otherCount, onSearchUser, onClose, onToast }) {
  const { user: admin } = useAuth();
  const adminId = admin?.uid ?? null;
  const note = useFeedbackNote(feedback?.id);

  const [notify, setNotify] = useState(true);
  const [busy, setBusy] = useState('');
  const [reply, setReply] = useState('');
  const [noteText, setNoteText] = useState('');
  const [noteDirty, setNoteDirty] = useState(false);
  const [confirmDelete, setConfirmDelete] = useState(false);

  useEffect(() => {
    const onKey = (e) => e.key === 'Escape' && !confirmDelete && onClose();
    window.addEventListener('keydown', onKey);
    const previous = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => {
      window.removeEventListener('keydown', onKey);
      document.body.style.overflow = previous;
    };
  }, [onClose, confirmDelete]);

  useEffect(() => {
    if (!noteDirty) setNoteText(note.note);
  }, [note.note, noteDirty]);

  useEffect(() => {
    setReply('');
    setNoteDirty(false);
  }, [feedback?.id]);

  async function run(kind, fn, done) {
    setBusy(kind);
    try {
      await fn();
      if (done) onToast(done);
    } catch (err) {
      console.warn(`[feedback ${kind}]`, err);
      onToast(err.code === 'permission-denied' ? 'Not allowed. Publish the latest Firestore rules first.' : 'Something went wrong. Try again.');
    } finally {
      setBusy('');
    }
  }

  const type = feedback ? feedbackTypeOf(feedback.type) : null;
  const currentIndex = feedback ? FEEDBACK_STATUSES.findIndex((s) => s.key === feedback.status) : -1;
  const notifiable = (status) => status === 'In Progress' || status === 'Resolved';

  return (
    <div className="drawer-layer" role="dialog" aria-modal="true" aria-label="Feedback details">
      <button type="button" className="drawer-backdrop" aria-label="Close" onClick={onClose} />
      <aside className="drawer">
        <button type="button" className="drawer-close" aria-label="Close" onClick={onClose}>
          ✕
        </button>

        {!feedback ? (
          <div className="drawer-body">
            <p className="empty">{loading ? 'Loading…' : 'This feedback could not be found. It may have been deleted.'}</p>
          </div>
        ) : (
          <div className="drawer-body">
            <header className="fb-detail-head">
              <span className="fb-type-tile" style={{ '--cat': type.color }} aria-hidden>
                {type.icon}
              </span>
              <div>
                <h2>{feedback.title}</h2>
                <div className="drawer-chips">
                  <FeedbackStatusChip status={feedback.status} />
                  <span className="fb-cat" style={{ '--cat': type.color }}>
                    {type.label}
                  </span>
                </div>
                <p className="fb-detail-meta">Sent {dateTime(feedback.createdAt)}</p>
              </div>
            </header>

            <section className="drawer-section">
              <div className="drawer-section-head">
                <h4>Status</h4>
                {feedback.statusUpdatedAt && <span className="fb-small">Updated {timeAgo(feedback.statusUpdatedAt)}</span>}
              </div>
              <div className="fb-steps" role="group" aria-label="Status">
                {FEEDBACK_STATUSES.map((s, i) => (
                  <button
                    key={s.key}
                    type="button"
                    className={`${i < currentIndex ? 'done' : ''} ${i === currentIndex ? 'on' : ''}`}
                    disabled={!!busy || i === currentIndex}
                    onClick={() =>
                      run('status', () => setFeedbackStatus(feedback, s.key, adminId, { notify: notify && notifiable(s.key) }), `Marked as ${s.label}`)
                    }
                  >
                    <i>{i < currentIndex ? '✓' : i + 1}</i>
                    <span>{s.label}</span>
                  </button>
                ))}
              </div>
              {feedback.userId && (
                <label className="fb-check">
                  <input type="checkbox" checked={notify} onChange={(e) => setNotify(e.target.checked)} />
                  Let the player know when it moves to In Progress or Resolved
                </label>
              )}
            </section>

            <section className="drawer-section">
              <div className="drawer-section-head">
                <h4>Message</h4>
                <Stars value={feedback.rating} size={16} />
              </div>
              <p className="fb-message">{feedback.message || 'No message.'}</p>
              {(feedback.relatedQuestId || feedback.relatedLocationId || feedback.relatedQuestName || feedback.relatedLocationName) && (
                <div className="fb-related">
                  {(feedback.relatedQuestId || feedback.relatedQuestName) && (
                    <span>
                      🎯 Quest:{' '}
                      {feedback.relatedQuestId ? (
                        <Link to={`/quests/${feedback.relatedQuestId}`}>{feedback.relatedQuestName ?? 'Open quest'}</Link>
                      ) : (
                        feedback.relatedQuestName
                      )}
                    </span>
                  )}
                  {(feedback.relatedLocationId || feedback.relatedLocationName) && (
                    <span>
                      📍 Location:{' '}
                      {feedback.relatedLocationId ? (
                        <Link to={`/locations/${feedback.relatedLocationId}`}>{feedback.relatedLocationName ?? 'Open location'}</Link>
                      ) : (
                        feedback.relatedLocationName
                      )}
                    </span>
                  )}
                </div>
              )}
              {feedback.platform && <p className="fb-small">Sent from {PLATFORM[feedback.platform] ?? feedback.platform}</p>}
            </section>

            <section className="drawer-section">
              <div className="drawer-section-head">
                <h4>Player</h4>
              </div>
              <div className="fb-player">
                <Avatar name={user?.displayName ?? feedback.userName} photoBase64={user?.photoBase64} size={44} />
                <span className="fb-player-text">
                  <strong>{user?.displayName ?? feedback.userName}</strong>
                  <small>{user?.email ?? (feedback.userId ? 'Account removed' : '')}</small>
                </span>
                <TypeChip type={feedback.userType} />
              </div>
              <div className="fb-links">
                {user && (
                  <Link to={`/users/${user.id}`} className="link-btn">
                    Open user profile
                  </Link>
                )}
                {otherCount > 0 && (
                  <button type="button" className="link-btn" onClick={() => onSearchUser(user?.displayName ?? feedback.userName)}>
                    {otherCount} other {otherCount === 1 ? 'message' : 'messages'} from this player
                  </button>
                )}
              </div>
            </section>

            <section className="drawer-section">
              <div className="drawer-section-head">
                <h4>Reply to player</h4>
                {feedback.replies.length > 0 && <span className="pill small">{feedback.replies.length}</span>}
              </div>
              {feedback.replies.length > 0 && (
                <ul className="fb-replies">
                  {feedback.replies.map((r, i) => (
                    <li key={i}>
                      <p>{r.text}</p>
                      <time>{dateTime(r.at)}</time>
                    </li>
                  ))}
                </ul>
              )}
              {feedback.userId ? (
                <>
                  <textarea
                    className="fb-textarea"
                    rows={3}
                    maxLength={REPLY_MAX}
                    placeholder="Write a reply. The player sees it under My Feedback and gets a notification."
                    value={reply}
                    onChange={(e) => setReply(e.target.value)}
                  />
                  <div className="fb-actions-row">
                    <small className="fb-small">
                      {reply.trim().length}/{REPLY_MAX}
                    </small>
                    <button
                      type="button"
                      className="btn btn-primary"
                      disabled={!!busy || !reply.trim()}
                      onClick={() =>
                        run(
                          'reply',
                          async () => {
                            await replyToFeedback(feedback, reply.trim(), adminId);
                            setReply('');
                          },
                          'Reply sent to the player',
                        )
                      }
                    >
                      {busy === 'reply' ? 'Sending…' : 'Send reply'}
                    </button>
                  </div>
                </>
              ) : (
                <p className="empty">This player’s account no longer exists.</p>
              )}
            </section>

            <section className="drawer-section">
              <div className="drawer-section-head">
                <h4>Admin note</h4>
                <span className="fb-small">Only admins see this</span>
              </div>
              <textarea
                className="fb-textarea"
                rows={3}
                placeholder="e.g. Sent to the GPS team, fixed in the next update"
                value={noteText}
                onChange={(e) => {
                  setNoteText(e.target.value);
                  setNoteDirty(true);
                }}
              />
              <div className="fb-actions-row">
                <small className="fb-small">{note.updatedAt ? `Saved ${timeAgo(note.updatedAt)}` : ' '}</small>
                <button
                  type="button"
                  className="btn btn-ghost"
                  disabled={!!busy || !noteDirty}
                  onClick={() =>
                    run(
                      'note',
                      async () => {
                        await saveFeedbackNote(feedback.id, noteText.trim(), adminId);
                        setNoteDirty(false);
                      },
                      'Note saved',
                    )
                  }
                >
                  {busy === 'note' ? 'Saving…' : 'Save note'}
                </button>
              </div>
            </section>

            {feedback.statusHistory.length > 0 && (
              <section className="drawer-section">
                <div className="drawer-section-head">
                  <h4>History</h4>
                </div>
                <ul className="fb-history">
                  <li>
                    <i />
                    <span>Sent by the player</span>
                    <time>{dateTime(feedback.createdAt)}</time>
                  </li>
                  {feedback.statusHistory.map((h, i) => (
                    <li key={i}>
                      <i />
                      <span>Marked as {h.status}</span>
                      <time>{dateTime(h.at)}</time>
                    </li>
                  ))}
                </ul>
              </section>
            )}

            <div className="drawer-actions">
              <button type="button" className="btn btn-ghost-danger" onClick={() => setConfirmDelete(true)} disabled={!!busy}>
                Delete feedback
              </button>
            </div>
          </div>
        )}
      </aside>

      {confirmDelete && feedback && (
        <ConfirmDialog
          title="Delete this feedback?"
          message="Use this for spam or test messages. The player will no longer see it under My Feedback. This can’t be undone."
          confirmLabel="Delete"
          onCancel={() => setConfirmDelete(false)}
          onConfirm={async () => {
            await deleteFeedback(feedback.id);
            setConfirmDelete(false);
            onToast('Feedback deleted');
            onClose();
          }}
        />
      )}
    </div>
  );
}
