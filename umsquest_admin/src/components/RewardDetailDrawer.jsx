import { useEffect, useMemo, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { useAuth } from '../auth/AuthContext';
import ConfirmDialog from './ConfirmDialog';
import RewardPreview from './RewardPreview';
import { CertificateCanvas, FramedAvatar, RewardStatusChip, ThemeMock, certificateDate } from './RewardBits';
import { EligibilityChip } from './QuestBits';
import {
  assetSrc,
  rewardThumbSrc,
  rewardTypeOf,
  setupIssue,
  useRewardAsset,
  useRewardImage,
} from '../data/rewardsData';
import { deleteReward, duplicateReward, nextDisplayOrder, saveRewardOrder, setRewardStatus } from '../data/rewardActions';
import { usePlayerNames } from '../data/usePlayerNames';

const dateTime = (d) =>
  d
    ? d.toLocaleString('en-MY', { day: 'numeric', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit' })
    : '—';
const dateOnly = (d) => (d ? d.toLocaleDateString('en-MY', { day: 'numeric', month: 'short', year: 'numeric' }) : '—');
const fmt = (n) => (n ?? 0).toLocaleString('en-MY');

export default function RewardDetailDrawer({ reward, rewards, loading, stats, statsLoading, quests, onClose, onToast }) {
  const navigate = useNavigate();
  const { user: admin } = useAuth();
  const [confirm, setConfirm] = useState(null); // publish | activate | deactivate | delete
  const [previewOpen, setPreviewOpen] = useState(false);
  const [busy, setBusy] = useState(false);
  const image = useRewardImage(reward?.id, reward?.hasImage);
  const asset = useRewardAsset(reward?.id, reward?.hasAsset);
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

  const unlockedQuests = useMemo(() => {
    if (reward?.rewardType !== 'challenge_access') return [];
    const byId = Object.fromEntries(quests.map((q) => [q.id, q]));
    return (reward.config.questIds ?? []).map((id) => byId[id] ?? { id, name: 'Removed quest', missing: true });
  }, [reward, quests]);

  if (!reward) {
    return (
      <div className="drawer-layer" role="dialog" aria-modal="true" aria-label="Reward details">
        <button type="button" className="drawer-backdrop" aria-label="Close" onClick={onClose} />
        <aside className="drawer">
          <button type="button" className="drawer-close" aria-label="Close" onClick={onClose}>
            ✕
          </button>
          <div className="drawer-body">
            <p className="empty">{loading ? 'Loading…' : 'This reward could not be found.'}</p>
          </div>
        </aside>
      </div>
    );
  }

  const type = rewardTypeOf(reward.rewardType);
  const issue = setupIssue(reward);
  const fullAsset = assetSrc(asset.asset?.image, asset.asset?.mime);
  const coverSrc = image.image ? assetSrc(image.image, 'image/jpeg') : rewardThumbSrc(reward);
  const position = rewards.findIndex((r) => r.id === reward.id);
  const c = reward.config;
  const lastClaim = stats.recent[0]?.at ?? null;

  async function run(fn, message) {
    setBusy(true);
    try {
      await fn();
      if (message) onToast(message);
    } catch (err) {
      console.warn('[reward]', err);
      onToast(err?.code === 'permission-denied' ? 'Firestore blocked this. Check that the latest rules are published.' : 'Something went wrong. Please try again.');
    } finally {
      setBusy(false);
      setConfirm(null);
    }
  }

  const changeStatus = (status, message) => run(() => setRewardStatus(reward.id, status, admin?.uid ?? null), message);

  function move(delta) {
    const ids = rewards.map((r) => r.id);
    const from = ids.indexOf(reward.id);
    const to = from + delta;
    if (to < 0 || to >= ids.length) return;
    [ids[from], ids[to]] = [ids[to], ids[from]];
    run(() => saveRewardOrder(ids, admin?.uid ?? null));
  }

  async function handleDuplicate() {
    setBusy(true);
    try {
      const newId = await duplicateReward(reward.id, nextDisplayOrder(rewards), admin?.uid ?? null);
      navigate(`/rewards/${newId}/edit`, { state: { toast: 'Copy created as a draft' } });
    } catch (err) {
      console.warn('[duplicate reward]', err);
      onToast('Could not duplicate this reward.');
      setBusy(false);
    }
  }

  return (
    <div className="drawer-layer" role="dialog" aria-modal="true" aria-label="Reward details">
      <button type="button" className="drawer-backdrop" aria-label="Close" onClick={onClose} />
      <aside className="drawer">
        <button type="button" className="drawer-close" aria-label="Close" onClick={onClose}>
          ✕
        </button>

        <div className={`loc-cover reward-cover ${reward.rewardType === 'profile_frame' && !reward.hasImage ? 'checker' : ''}`}>
          {coverSrc ? <img src={coverSrc} alt="" /> : <span aria-hidden>{type.icon}</span>}
        </div>
        <div className="drawer-body">
          <header>
            <h2 className="loc-title">{reward.name}</h2>
            <div className="drawer-chips">
              <span className="chip chip-muted">
                {type.icon} {type.label}
              </span>
              <RewardStatusChip status={reward.status} />
              <EligibilityChip studentOnly={reward.isStudentOnly} />
              {issue && <span className="chip chip-warn">Setup needed</span>}
            </div>
          </header>

          <div className="drawer-actions">
            <Link to={`/rewards/${reward.id}/edit`} className="btn btn-primary">
              Edit
            </Link>
            <button type="button" className="btn btn-ghost" onClick={() => setPreviewOpen(true)}>
              Preview
            </button>
            {reward.status === 'active' && (
              <Link to={`/notifications/new?reward=${reward.id}`} className="btn btn-ghost" title="Send players a notification about this reward">
                📢 Announce
              </Link>
            )}
            <button type="button" className="btn btn-ghost" onClick={handleDuplicate} disabled={busy}>
              Duplicate
            </button>
            {reward.status === 'draft' && (
              <button type="button" className="btn btn-ghost" onClick={() => setConfirm('publish')} disabled={busy || !!issue}>
                Publish
              </button>
            )}
            {reward.status === 'active' && (
              <button type="button" className="btn btn-danger-outline" onClick={() => setConfirm('deactivate')} disabled={busy}>
                Deactivate
              </button>
            )}
            {reward.status === 'inactive' && (
              <button type="button" className="btn btn-ghost" onClick={() => setConfirm('activate')} disabled={busy || !!issue}>
                Activate
              </button>
            )}
            {!statsLoading && stats.claims === 0 && (
              <button type="button" className="btn btn-ghost-danger" onClick={() => setConfirm('delete')} disabled={busy}>
                Delete
              </button>
            )}
          </div>

          {issue && (
            <div className="history-note warn">
              <strong>{issue}</strong>
              <span>
                {reward.status === 'active'
                  ? 'Players can see this reward, but it won’t work properly until it’s set up. Edit it to finish.'
                  : 'It can be published once this is done.'}
              </span>
            </div>
          )}

          <section className="drawer-section">
            <div className="drawer-section-head">
              <h4>Statistics</h4>
            </div>
            <div className="progress-tiles">
              <div>
                <span>Claimed</span>
                <strong>{statsLoading ? '—' : fmt(stats.claims)}</strong>
              </div>
              <div>
                <span>Points spent</span>
                <strong>{statsLoading ? '—' : fmt(stats.pointsSpent)}</strong>
              </div>
              <div>
                <span>Cost</span>
                <strong>{fmt(reward.pointsCost)}</strong>
              </div>
              <div>
                <span>Last claimed</span>
                <strong className="small-value">
                  {statsLoading || !lastClaim ? '—' : lastClaim.toLocaleDateString('en-MY', { day: 'numeric', month: 'short' })}
                </strong>
              </div>
            </div>
            {stats.recent.length > 0 && (
              <ul className="record-list">
                {stats.recent.map((r, i) => (
                  <li key={`${r.userId}-${i}`}>
                    <span className="record-icon">🎁</span>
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

          {reward.description && (
            <section className="drawer-section">
              <p className="loc-short">{reward.description}</p>
            </section>
          )}

          <section className="drawer-section">
            <div className="drawer-section-head">
              <h4>{type.label}</h4>
              <span className="pill small">{type.action}</span>
            </div>

            {reward.rewardType === 'certificate' &&
              (reward.hasAsset ? (
                <CertificateCanvas
                  src={fullAsset ?? assetSrc(reward.assetThumb, reward.assetMime)}
                  width={asset.asset?.width}
                  height={asset.asset?.height}
                  config={c}
                  name="Nur Aisyah binti Ahmad"
                  date={certificateDate()}
                />
              ) : (
                <p className="empty small">No certificate design uploaded.</p>
              ))}

            {reward.rewardType === 'profile_frame' && (
              <div className="frame-row">
                <FramedAvatar frameSrc={fullAsset ?? assetSrc(reward.assetThumb, reward.assetMime)} photoScale={c.photoScale} size={120} />
                <span>Photo size inside frame: {Math.round(c.photoScale * 100)}%</span>
              </div>
            )}

            {reward.rewardType === 'challenge_access' &&
              (unlockedQuests.length ? (
                <ul className="record-list">
                  {unlockedQuests.map((q) => (
                    <li key={q.id}>
                      <span className="record-icon">🔓</span>
                      <span className="record-name">
                        {q.missing ? (
                          q.name
                        ) : (
                          <Link to={`/quests/${q.id}`} className="plain-link">
                            {q.name}
                          </Link>
                        )}
                      </span>
                      {!q.missing && q.status !== 'active' && <span className="chip chip-muted">Not published</span>}
                    </li>
                  ))}
                </ul>
              ) : (
                <p className="empty small">No quests chosen yet.</p>
              ))}

            {reward.rewardType === 'memory_album' && (
              <dl className="info-grid">
                <dt>Album size</dt>
                <dd>{fmt(c.capacity)} photos</dd>
              </dl>
            )}

            {reward.rewardType === 'app_theme' && (
              <div className="theme-row">
                <ThemeMock theme={c} compact />
                <dl className="info-grid">
                  <dt>Buttons</dt>
                  <dd className="mono">
                    <i className="swatch" style={{ background: c.primary }} /> {c.primary}
                  </dd>
                  <dt>Header</dt>
                  <dd className="mono">
                    <i className="swatch" style={{ background: c.headerStart }} /> {c.headerStart}
                  </dd>
                  <dt />
                  <dd className="mono">
                    <i className="swatch" style={{ background: c.headerEnd }} /> {c.headerEnd}
                  </dd>
                </dl>
              </div>
            )}
          </section>

          <section className="drawer-section">
            <div className="drawer-section-head">
              <h4>Catalogue order</h4>
              <span className="order-buttons">
                <button type="button" className="btn btn-ghost small" onClick={() => move(-1)} disabled={busy || position <= 0}>
                  ↑ Move up
                </button>
                <button
                  type="button"
                  className="btn btn-ghost small"
                  onClick={() => move(1)}
                  disabled={busy || position < 0 || position >= rewards.length - 1}
                >
                  ↓ Move down
                </button>
              </span>
            </div>
            <dl className="info-grid">
              <dt>Position</dt>
              <dd>
                {position + 1} of {rewards.length} in the app
              </dd>
              <dt>Reward ID</dt>
              <dd className="mono">{reward.id}</dd>
              <dt>Created</dt>
              <dd>{dateTime(reward.createdAt)}</dd>
              <dt>Last updated</dt>
              <dd>{dateTime(reward.updatedAt)}</dd>
            </dl>
          </section>
        </div>
      </aside>

      {previewOpen && (
        <RewardPreview
          reward={reward}
          thumbSrc={coverSrc}
          assetSrc={fullAsset ?? assetSrc(reward.assetThumb, reward.assetMime)}
          asset={asset.asset}
          unlockedQuests={unlockedQuests}
          onClose={() => setPreviewOpen(false)}
        />
      )}

      {confirm === 'publish' && (
        <ConfirmDialog
          title={`Publish ${reward.name}?`}
          message={`It will appear in the app's reward catalogue${reward.isStudentOnly ? ' for students' : ''}, and players with ${fmt(reward.pointsCost)} points can claim it.`}
          confirmLabel="Publish"
          tone="primary"
          onConfirm={() => changeStatus('active', 'Reward published')}
          onCancel={() => setConfirm(null)}
        />
      )}
      {confirm === 'activate' && (
        <ConfirmDialog
          title={`Activate ${reward.name}?`}
          message="It will appear in the reward catalogue again and can be claimed."
          confirmLabel="Activate"
          tone="primary"
          onConfirm={() => changeStatus('active', 'Reward activated')}
          onCancel={() => setConfirm(null)}
        />
      )}
      {confirm === 'deactivate' && (
        <ConfirmDialog
          title={`Deactivate ${reward.name}?`}
          message={`It will be removed from the catalogue, so no one new can claim it.${
            stats.claims ? ` The ${fmt(stats.claims)} ${stats.claims === 1 ? 'player who claimed it keeps' : 'players who claimed it keep'} it, and their points stay the same.` : ''
          }${reward.rewardType === 'challenge_access' && unlockedQuests.length ? ' Its quests stay locked for everyone else.' : ''}`}
          confirmLabel="Deactivate"
          tone="danger"
          onConfirm={() => changeStatus('inactive', 'Reward deactivated')}
          onCancel={() => setConfirm(null)}
        />
      )}
      {confirm === 'delete' && (
        <ConfirmDialog
          title={`Delete ${reward.name}?`}
          message={`No one has claimed it, so nothing else is affected.${
            reward.rewardType === 'challenge_access' && unlockedQuests.length
              ? ` Its ${unlockedQuests.length === 1 ? 'quest becomes' : `${unlockedQuests.length} quests become`} open to everyone.`
              : ''
          } This can’t be undone.`}
          confirmLabel="Delete reward"
          tone="danger"
          onConfirm={() =>
            run(async () => {
              // Only quests that still exist can be updated.
              const questIds = unlockedQuests.filter((q) => !q.missing).map((q) => q.id);
              await deleteReward({ ...reward, config: { ...reward.config, questIds } }, admin?.uid ?? null);
              onClose();
            }, 'Reward deleted')
          }
          onCancel={() => setConfirm(null)}
        />
      )}
    </div>
  );
}
