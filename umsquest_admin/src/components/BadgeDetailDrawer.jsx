import { useEffect, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { useAuth } from '../auth/AuthContext';
import ConfirmDialog from './ConfirmDialog';
import BadgePreview from './BadgePreview';
import { BadgeArt, BadgeStatusChip, RarityChip } from './BadgeBits';
import { EligibilityChip } from './QuestBits';
import { badgeCategoryOf, badgeImageSrc, criteriaOf, rarityOf, useBadgeImage } from '../data/badgesData';
import { deleteBadge, duplicateBadge, nextBadgeOrder, saveBadgeOrder, setBadgeStatus } from '../data/badgeActions';
import { usePlayerNames } from '../data/usePlayerNames';

const dateTime = (d) =>
  d
    ? d.toLocaleString('en-MY', { day: 'numeric', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit' })
    : '—';
const dateOnly = (d) => (d ? d.toLocaleDateString('en-MY', { day: 'numeric', month: 'short', year: 'numeric' }) : '—');
const fmt = (n) => (n ?? 0).toLocaleString('en-MY');

export default function BadgeDetailDrawer({ badge, badges, loading, stats, statsLoading, requirement, issue, onClose, onToast }) {
  const navigate = useNavigate();
  const { user: admin } = useAuth();
  const [confirm, setConfirm] = useState(null); // publish | activate | deactivate | delete
  const [previewOpen, setPreviewOpen] = useState(false);
  const [busy, setBusy] = useState(false);
  const art = useBadgeImage(badge?.id, badge?.hasImage);
  const nameOf = usePlayerNames(stats.recent.map((r) => r.userId));

  useEffect(() => {
    const onKey = (e) => e.key === 'Escape' && onClose();
    window.addEventListener('keydown', onKey);
    const previous = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => {
      window.removeEventListener('keydown', onKey);
      document.body.style.overflow = previous;
    };
  }, [onClose]);

  if (!badge) {
    return (
      <div className="drawer-layer" role="dialog" aria-modal="true" aria-label="Badge details">
        <button type="button" className="drawer-backdrop" aria-label="Close" onClick={onClose} />
        <aside className="drawer">
          <button type="button" className="drawer-close" aria-label="Close" onClick={onClose}>
            ✕
          </button>
          <div className="drawer-body">
            <p className="empty">{loading ? 'Loading…' : 'This badge could not be found.'}</p>
          </div>
        </aside>
      </div>
    );
  }

  const src = badgeImageSrc(art.image);
  const rarity = rarityOf(badge.rarity);
  const category = badgeCategoryOf(badge.category);
  const position = badges.findIndex((b) => b.id === badge.id);
  const lastEarned = stats.recent[0]?.at ?? null;

  async function run(fn, message) {
    setBusy(true);
    try {
      await fn();
      if (message) onToast(message);
    } catch (err) {
      console.warn('[badge]', err);
      onToast(err?.code === 'permission-denied' ? 'Firestore blocked this. Check that the latest rules are published.' : 'Something went wrong. Please try again.');
    } finally {
      setBusy(false);
      setConfirm(null);
    }
  }

  function move(delta) {
    const ids = badges.map((b) => b.id);
    const from = ids.indexOf(badge.id);
    const to = from + delta;
    if (to < 0 || to >= ids.length) return;
    [ids[from], ids[to]] = [ids[to], ids[from]];
    run(() => saveBadgeOrder(ids, admin?.uid ?? null));
  }

  async function handleDuplicate() {
    setBusy(true);
    try {
      const newId = await duplicateBadge(badge.id, nextBadgeOrder(badges), admin?.uid ?? null);
      navigate(`/badges/${newId}/edit`, { state: { toast: 'Copy created as a draft' } });
    } catch (err) {
      console.warn('[duplicate badge]', err);
      onToast('Could not duplicate this badge.');
      setBusy(false);
    }
  }

  return (
    <div className="drawer-layer" role="dialog" aria-modal="true" aria-label="Badge details">
      <button type="button" className="drawer-backdrop" aria-label="Close" onClick={onClose} />
      <aside className="drawer">
        <button type="button" className="drawer-close" aria-label="Close" onClick={onClose}>
          ✕
        </button>

        <div className="loc-cover badge-cover" style={{ '--rarity': rarity.color }}>
          <BadgeArt badge={badge} src={src} size={150} />
        </div>
        <div className="drawer-body">
          <header>
            <h2 className="loc-title">{badge.name}</h2>
            <div className="drawer-chips">
              <span className="chip chip-muted">
                {category.icon} {category.label}
              </span>
              <BadgeStatusChip status={badge.status} />
              <RarityChip rarity={badge.rarity} />
              <EligibilityChip studentOnly={badge.isStudentOnly} />
              {badge.isSecret && <span className="chip chip-tag">🤫 Secret</span>}
              {badge.animated && <span className="chip chip-tag">✨ Animated</span>}
            </div>
          </header>

          <div className="drawer-actions">
            <Link to={`/badges/${badge.id}/edit`} className="btn btn-primary">
              Edit
            </Link>
            <button type="button" className="btn btn-ghost" onClick={() => setPreviewOpen(true)}>
              Preview
            </button>
            <button type="button" className="btn btn-ghost" onClick={handleDuplicate} disabled={busy}>
              Duplicate
            </button>
            {badge.status === 'draft' && (
              <button type="button" className="btn btn-ghost" onClick={() => setConfirm('publish')} disabled={busy || !!issue}>
                Publish
              </button>
            )}
            {badge.status === 'active' && (
              <button type="button" className="btn btn-danger-outline" onClick={() => setConfirm('deactivate')} disabled={busy}>
                Deactivate
              </button>
            )}
            {badge.status === 'inactive' && (
              <button type="button" className="btn btn-ghost" onClick={() => setConfirm('activate')} disabled={busy || !!issue}>
                Activate
              </button>
            )}
            {!statsLoading && stats.earned === 0 && (
              <button type="button" className="btn btn-ghost-danger" onClick={() => setConfirm('delete')} disabled={busy}>
                Delete
              </button>
            )}
          </div>

          {issue && (
            <div className="history-note warn">
              <strong>{issue}</strong>
              <span>
                {badge.status === 'active' ? 'Players can’t earn this badge until it’s fixed. Edit it to finish.' : 'It can be published once this is done.'}
              </span>
            </div>
          )}

          <section className="drawer-section">
            <div className="drawer-section-head">
              <h4>Requirement</h4>
              <span className="pill small">
                {criteriaOf(badge.criteriaType).icon} {criteriaOf(badge.criteriaType).label}
              </span>
            </div>
            <p className="badge-requirement">{requirement}</p>
            {badge.description && <p className="loc-full">{badge.description}</p>}
          </section>

          <section className="drawer-section">
            <div className="drawer-section-head">
              <h4>Statistics</h4>
            </div>
            <div className="progress-tiles">
              <div>
                <span>Earned by</span>
                <strong>{statsLoading ? '—' : fmt(stats.earned)}</strong>
              </div>
              <div>
                <span>Last earned</span>
                <strong className="small-value">
                  {statsLoading || !lastEarned ? '—' : lastEarned.toLocaleDateString('en-MY', { day: 'numeric', month: 'short' })}
                </strong>
              </div>
              <div>
                <span>Rarity</span>
                <strong className="small-value" style={{ color: rarity.color }}>
                  {rarity.label}
                </strong>
              </div>
              <div>
                <span>Art</span>
                <strong className="small-value">{badge.hasImage ? (badge.animated ? 'Animated' : 'Still') : 'Icon'}</strong>
              </div>
            </div>
            {stats.recent.length > 0 && (
              <ul className="record-list">
                {stats.recent.map((r, i) => (
                  <li key={`${r.userId}-${i}`}>
                    <span className="record-icon">🏅</span>
                    <span className="record-name">
                      <Link to={`/users/${r.userId}`} className="plain-link">
                        {nameOf(r.userId)}
                      </Link>
                    </span>
                    <time>{dateOnly(r.at)}</time>
                  </li>
                ))}
              </ul>
            )}
          </section>

          <section className="drawer-section">
            <div className="drawer-section-head">
              <h4>Order in the app</h4>
              <span className="order-buttons">
                <button type="button" className="btn btn-ghost small" onClick={() => move(-1)} disabled={busy || position <= 0}>
                  ↑ Move up
                </button>
                <button
                  type="button"
                  className="btn btn-ghost small"
                  onClick={() => move(1)}
                  disabled={busy || position < 0 || position >= badges.length - 1}
                >
                  ↓ Move down
                </button>
              </span>
            </div>
            <dl className="info-grid">
              <dt>Position</dt>
              <dd>
                {position + 1} of {badges.length}
              </dd>
              <dt>Badge ID</dt>
              <dd className="mono">{badge.id}</dd>
              <dt>Created</dt>
              <dd>{dateTime(badge.createdAt)}</dd>
              <dt>Last updated</dt>
              <dd>{dateTime(badge.updatedAt)}</dd>
            </dl>
          </section>
        </div>
      </aside>

      {previewOpen && <BadgePreview badge={badge} src={src} requirement={requirement} onClose={() => setPreviewOpen(false)} />}

      {confirm === 'publish' && (
        <ConfirmDialog
          title={`Publish ${badge.name}?`}
          message={`Players${badge.isStudentOnly ? ' with student accounts' : ''} will see it in the Badges tab and earn it automatically when they: ${requirement.charAt(0).toLowerCase()}${requirement.slice(1)}.`}
          confirmLabel="Publish"
          tone="primary"
          onConfirm={() => run(() => setBadgeStatus(badge.id, 'active', admin?.uid ?? null), 'Badge published')}
          onCancel={() => setConfirm(null)}
        />
      )}
      {confirm === 'activate' && (
        <ConfirmDialog
          title={`Activate ${badge.name}?`}
          message="Players can earn it again."
          confirmLabel="Activate"
          tone="primary"
          onConfirm={() => run(() => setBadgeStatus(badge.id, 'active', admin?.uid ?? null), 'Badge activated')}
          onCancel={() => setConfirm(null)}
        />
      )}
      {confirm === 'deactivate' && (
        <ConfirmDialog
          title={`Deactivate ${badge.name}?`}
          message={`No one new can earn it.${stats.earned ? ` The ${fmt(stats.earned)} ${stats.earned === 1 ? 'player who earned it keeps' : 'players who earned it keep'} it.` : ''}`}
          confirmLabel="Deactivate"
          tone="danger"
          onConfirm={() => run(() => setBadgeStatus(badge.id, 'inactive', admin?.uid ?? null), 'Badge deactivated')}
          onCancel={() => setConfirm(null)}
        />
      )}
      {confirm === 'delete' && (
        <ConfirmDialog
          title={`Delete ${badge.name}?`}
          message="No one has earned it, so nothing else is affected. This can’t be undone."
          confirmLabel="Delete badge"
          tone="danger"
          onConfirm={() =>
            run(async () => {
              await deleteBadge(badge.id);
              onClose();
            }, 'Badge deleted')
          }
          onCancel={() => setConfirm(null)}
        />
      )}
    </div>
  );
}
