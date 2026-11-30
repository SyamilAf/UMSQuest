import { useEffect, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import ConfirmDialog from './ConfirmDialog';
import { NotifIcon, NotifPhaseChip, PhonePreview, audienceSize, notifDateTime as dateTime } from './NotificationBits';
import { useAuth } from '../auth/AuthContext';
import { deleteAnnouncement, duplicateAnnouncement, publishNow, setAnnouncementStatus } from '../data/notificationActions';
import { actionOf, audienceOf, imageSrc, notifCategoryOf, phaseOf, useAnnouncementImage, useReadCounts } from '../data/notificationsData';

const fmt = (n) => (n ?? 0).toLocaleString('en-MY');

export default function NotificationDetailDrawer({ n, loading, now, users, nameOf, onClose, onToast }) {
  const navigate = useNavigate();
  const { user: admin } = useAuth();
  const adminId = admin?.uid ?? null;
  const banner = useAnnouncementImage(n?.id, n?.hasImage);
  const reads = useReadCounts(n ? [n.id] : []);
  const [busy, setBusy] = useState('');
  const [confirm, setConfirm] = useState(null);
  const [showPreview, setShowPreview] = useState(false);

  useEffect(() => {
    const onKey = (e) => e.key === 'Escape' && !confirm && onClose();
    window.addEventListener('keydown', onKey);
    const previous = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => {
      window.removeEventListener('keydown', onKey);
      document.body.style.overflow = previous;
    };
  }, [onClose, confirm]);

  async function run(kind, fn, done) {
    setBusy(kind);
    try {
      await fn();
      if (done) onToast(done);
    } catch (err) {
      console.warn(`[notification ${kind}]`, err);
      onToast(err.code === 'permission-denied' ? 'Not allowed. Publish the latest Firestore rules first.' : 'Something went wrong. Try again.');
    } finally {
      setBusy('');
    }
  }

  const phase = n ? phaseOf(n, now) : null;
  const action = n ? actionOf(n.actionTarget) : null;
  const target = n && action.item ? nameOf(action.item, n.actionId) : null;
  const size = n ? audienceSize(n.audience, users) : 0;
  const read = n ? reads[n.id] : null;

  return (
    <div className="drawer-layer" role="dialog" aria-modal="true" aria-label="Notification details">
      <button type="button" className="drawer-backdrop" aria-label="Close" onClick={onClose} />
      <aside className="drawer">
        <button type="button" className="drawer-close" aria-label="Close" onClick={onClose}>
          ✕
        </button>
        {!n ? (
          <div className="drawer-body">
            <p className="empty">{loading ? 'Loading…' : 'This notification could not be found. It may have been deleted.'}</p>
          </div>
        ) : (
          <div className="drawer-body">
            {banner && <img className="nt-drawer-banner" src={banner} alt="" />}
            <header className="fb-detail-head">
              {!banner && <NotifIcon category={n.category} size={52} />}
              <div>
                <h2>
                  {n.pinned && <span title="Pinned">📌 </span>}
                  {n.title}
                </h2>
                <div className="drawer-chips">
                  <NotifPhaseChip phase={phase} />
                  <span className="nt-cat-chip" style={{ '--cat': notifCategoryOf(n.category).color }}>
                    {notifCategoryOf(n.category).icon} {notifCategoryOf(n.category).label}
                  </span>
                  <span className="chip chip-muted">{audienceOf(n.audience).label}</span>
                </div>
              </div>
            </header>

            <div className="drawer-actions">
              <Link to={`/notifications/${n.id}/edit`} className="btn btn-primary">
                Edit
              </Link>
              <button type="button" className="btn btn-ghost" onClick={() => setShowPreview((v) => !v)}>
                {showPreview ? 'Hide preview' : 'Preview'}
              </button>
              {(phase === 'draft' || phase === 'scheduled') && (
                <button type="button" className="btn btn-ghost" disabled={!!busy} onClick={() => setConfirm('publish')}>
                  Publish now
                </button>
              )}
              {(phase === 'live' || phase === 'scheduled') && (
                <button
                  type="button"
                  className="btn btn-ghost"
                  disabled={!!busy}
                  onClick={() => run('off', () => setAnnouncementStatus(n.id, 'inactive', adminId), 'Turned off. Players no longer see it.')}
                >
                  Deactivate
                </button>
              )}
              {(phase === 'inactive' || phase === 'expired') && (
                <button
                  type="button"
                  className="btn btn-ghost"
                  disabled={!!busy}
                  onClick={() =>
                    phase === 'expired'
                      ? navigate(`/notifications/${n.id}/edit`)
                      : run('on', () => setAnnouncementStatus(n.id, 'published', adminId), 'Turned back on')
                  }
                >
                  {phase === 'expired' ? 'Extend end date' : 'Reactivate'}
                </button>
              )}
              <button
                type="button"
                className="btn btn-ghost"
                disabled={!!busy}
                onClick={() =>
                  run(
                    'copy',
                    async () => {
                      const id = await duplicateAnnouncement(n.id, adminId);
                      navigate(`/notifications/${id}/edit`);
                    },
                    'Copied as a new draft',
                  )
                }
              >
                Duplicate
              </button>
              <button type="button" className="btn btn-ghost-danger" disabled={!!busy} onClick={() => setConfirm('delete')}>
                Delete
              </button>
            </div>

            {showPreview && (
              <section className="drawer-section nt-drawer-preview">
                <PhonePreview n={n} bannerSrc={banner ?? imageSrc(n.imageThumb)} targetName={target} />
              </section>
            )}

            {(phase === 'live' || phase === 'expired' || phase === 'inactive') && (
              <section className="drawer-section">
                <div className="progress-tiles three">
                  <div>
                    <span>Opened by</span>
                    <strong>{read == null ? '—' : fmt(read)}</strong>
                  </div>
                  <div>
                    <span>Audience</span>
                    <strong>{fmt(size)}</strong>
                  </div>
                  <div>
                    <span>Open rate</span>
                    <strong>{read == null || !size ? '—' : `${Math.round(Math.min(100, (read / size) * 100))}%`}</strong>
                  </div>
                </div>
                <p className="tile-note">Players who tapped it in their notification inbox.</p>
              </section>
            )}

            <section className="drawer-section">
              <div className="drawer-section-head">
                <h4>Message</h4>
              </div>
              <p className="fb-message">{n.body || 'No message.'}</p>
            </section>

            <section className="drawer-section">
              <dl className="info-grid">
                <dt>Tap opens</dt>
                <dd>
                  {n.actionTarget ? (
                    <>
                      {action.label}
                      {action.item && `: ${target ?? 'not found'}`}
                      <small className="nt-muted"> · button “{n.actionLabel || action.button}”</small>
                    </>
                  ) : (
                    'Nothing (information only)'
                  )}
                </dd>
                <dt>Shows from</dt>
                <dd>{n.publishAt ? dateTime(n.publishAt) : 'When published'}</dd>
                <dt>Shows until</dt>
                <dd>{n.expireAt ? dateTime(n.expireAt) : 'No end date'}</dd>
                <dt>Pinned</dt>
                <dd>{n.pinned ? 'Yes, stays at the top of the inbox' : 'No'}</dd>
                <dt>Created</dt>
                <dd>{dateTime(n.createdAt)}</dd>
                <dt>Last updated</dt>
                <dd>{dateTime(n.updatedAt)}</dd>
              </dl>
            </section>
          </div>
        )}
      </aside>

      {confirm === 'publish' && n && (
        <ConfirmDialog
          title="Publish now?"
          message={`It appears straight away in the inbox of ${audienceOf(n.audience).short.toLowerCase()} (${fmt(size)} players).`}
          confirmLabel="Publish now"
          tone="primary"
          onCancel={() => setConfirm(null)}
          onConfirm={async () => {
            await publishNow(n.id, adminId);
            setConfirm(null);
            onToast('Published');
          }}
        />
      )}
      {confirm === 'delete' && n && (
        <ConfirmDialog
          title={`Delete “${n.title}”?`}
          message={phase === 'live' ? 'It disappears from players’ inboxes straight away. This can’t be undone.' : 'This can’t be undone.'}
          confirmLabel="Delete"
          onCancel={() => setConfirm(null)}
          onConfirm={async () => {
            await deleteAnnouncement(n.id);
            setConfirm(null);
            onToast('Deleted');
            onClose();
          }}
        />
      )}
    </div>
  );
}
