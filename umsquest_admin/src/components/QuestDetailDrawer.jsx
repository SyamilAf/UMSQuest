import { useEffect, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { doc, getDoc } from 'firebase/firestore';
import { db } from '../firebase';
import { useAuth } from '../auth/AuthContext';
import ConfirmDialog from './ConfirmDialog';
import QuestPreview from './QuestPreview';
import { AvailabilityChip, EligibilityChip, QuestStatusChip, RewardLockChip } from './QuestBits';
import { useRewardsLive } from '../data/rewardsData';
import { imageSrc } from '../data/locationsData';
import { deleteQuest, duplicateQuest, setQuestStatus } from '../data/questActions';
import {
  DIFFICULTIES,
  availabilityOf,
  questCategoryOf,
  repeatLabel,
  typeOf,
  useQuestImage,
} from '../data/questsData';

const dateTime = (d) =>
  d
    ? d.toLocaleString('en-MY', { day: 'numeric', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit' })
    : '—';
const dateOnly = (d) => (d ? d.toLocaleDateString('en-MY', { day: 'numeric', month: 'short', year: 'numeric' }) : '—');
const fmt = (n) => (n ?? 0).toLocaleString('en-MY');

const nameCache = new Map();
function usePlayerNames(userIds) {
  const key = userIds.join(',');
  const [, force] = useState(0);
  useEffect(() => {
    const missing = userIds.filter((id) => id && !nameCache.has(id));
    if (!missing.length) return undefined;
    let cancelled = false;
    Promise.all(
      missing.map(async (id) => {
        try {
          const snap = await getDoc(doc(db, 'users', id));
          nameCache.set(id, snap.exists() ? snap.data().displayName || 'Player' : 'Deleted user');
        } catch {
          nameCache.set(id, 'Player');
        }
      }),
    ).then(() => !cancelled && force((n) => n + 1));
    return () => {
      cancelled = true;
    };
  }, [key]); // eslint-disable-line react-hooks/exhaustive-deps
  return (id) => nameCache.get(id) ?? '…';
}

export default function QuestDetailDrawer({ questId, quest, loading, stats, statsLoading, locations, onClose, onToast }) {
  const navigate = useNavigate();
  const { user: admin } = useAuth();
  const [confirm, setConfirm] = useState(null); // publish | activate | deactivate | delete
  const [previewOpen, setPreviewOpen] = useState(false);
  const [duplicating, setDuplicating] = useState(false);
  const cover = useQuestImage(quest?.id, quest?.hasCoverImage);
  const { rewards } = useRewardsLive();
  const rewardName = rewards.find((r) => r.id === quest?.requiresRewardId)?.name;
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

  const coverSrc = imageSrc(cover.image) ?? imageSrc(quest?.coverThumb);
  const type = quest ? typeOf(quest.mode) : null;
  const category = quest?.category ? questCategoryOf(quest.category) : null;
  const linked = quest?.locationId ? locations.find((l) => l.id === quest.locationId) : null;
  const rate = stats.participants ? Math.round((stats.completers / stats.participants) * 100) : null;

  async function changeStatus(status, message) {
    await setQuestStatus(quest.id, status, admin?.uid ?? null);
    setConfirm(null);
    onToast(message);
  }

  async function runDelete() {
    await deleteQuest(quest.id);
    setConfirm(null);
    onToast('Quest deleted');
    onClose();
  }

  async function handleDuplicate() {
    setDuplicating(true);
    try {
      const newId = await duplicateQuest(quest.id, admin?.uid ?? null);
      navigate(`/quests/${newId}/edit`, { state: { toast: 'Copy created as a draft' } });
    } catch (err) {
      console.warn('[duplicate quest]', err);
      onToast('Could not duplicate this quest.');
      setDuplicating(false);
    }
  }

  return (
    <div className="drawer-layer" role="dialog" aria-modal="true" aria-label="Quest details">
      <button type="button" className="drawer-backdrop" aria-label="Close" onClick={onClose} />
      <aside className="drawer">
        <button type="button" className="drawer-close" aria-label="Close" onClick={onClose}>
          ✕
        </button>

        {!quest ? (
          <div className="drawer-body">
            <p className="empty">{loading ? 'Loading…' : 'This quest could not be found.'}</p>
          </div>
        ) : (
          <>
            <div className="loc-cover">
              {coverSrc ? <img src={coverSrc} alt="" /> : <span aria-hidden>{category?.icon ?? type.icon}</span>}
            </div>
            <div className="drawer-body">
              <header>
                <h2 className="loc-title">{quest.name}</h2>
                <div className="drawer-chips">
                  <span className="chip chip-muted">
                    {type.icon} {type.label}
                  </span>
                  <QuestStatusChip status={quest.status} />
                  <EligibilityChip studentOnly={quest.isStudentOnly} />
                  <AvailabilityChip availability={availabilityOf(quest)} />
                  <RewardLockChip quest={quest} />
                </div>
              </header>

              {quest.requiresRewardId && (
                <div className="history-note">
                  <strong>Reward-only quest</strong>
                  <span>
                    Players unlock it by claiming{' '}
                    <Link to={`/rewards/${quest.requiresRewardId}`} className="plain-link">
                      {rewardName ?? 'a Challenge Access reward'}
                    </Link>
                    . Change this in Reward Management.
                  </span>
                </div>
              )}

              <div className="drawer-actions">
                <Link to={`/quests/${quest.id}/edit`} className="btn btn-primary">
                  Edit
                </Link>
                <button type="button" className="btn btn-ghost" onClick={() => setPreviewOpen(true)}>
                  Preview
                </button>
                {quest.status === 'active' && (
                  <Link to={`/notifications/new?quest=${quest.id}`} className="btn btn-ghost" title="Send players a notification about this quest">
                    📢 Announce
                  </Link>
                )}
                <button type="button" className="btn btn-ghost" onClick={handleDuplicate} disabled={duplicating}>
                  {duplicating ? 'Copying…' : 'Duplicate'}
                </button>
                {quest.status === 'draft' && (
                  <button type="button" className="btn btn-ghost" onClick={() => setConfirm('publish')}>
                    Publish
                  </button>
                )}
                {quest.status === 'active' && (
                  <button type="button" className="btn btn-danger-outline" onClick={() => setConfirm('deactivate')}>
                    Deactivate
                  </button>
                )}
                {quest.status === 'inactive' && (
                  <button type="button" className="btn btn-ghost" onClick={() => setConfirm('activate')}>
                    Activate
                  </button>
                )}
                {!statsLoading && stats.participants === 0 && (
                  <button type="button" className="btn btn-ghost-danger" onClick={() => setConfirm('delete')}>
                    Delete
                  </button>
                )}
              </div>

              <section className="drawer-section">
                <div className="drawer-section-head">
                  <h4>Statistics</h4>
                </div>
                <div className="progress-tiles">
                  <div>
                    <span>Started</span>
                    <strong>{statsLoading ? '—' : fmt(stats.participants)}</strong>
                  </div>
                  <div>
                    <span>Completed</span>
                    <strong>{statsLoading ? '—' : fmt(stats.completers)}</strong>
                  </div>
                  <div>
                    <span>Rate</span>
                    <strong>{statsLoading || rate == null ? '—' : `${rate}%`}</strong>
                  </div>
                  <div>
                    <span>Points</span>
                    <strong>{fmt(quest.points)}</strong>
                  </div>
                </div>
                {!statsLoading && stats.participants > 0 && (
                  <div className="rate-bar" aria-hidden>
                    <span style={{ width: `${rate}%` }} />
                  </div>
                )}
                {!statsLoading && quest.mode === 'quiz' && stats.quizTries > 0 && (
                  <p className="stat-note">
                    {fmt(stats.quizTries)} {stats.quizTries === 1 ? 'try' : 'tries'} · {Math.round((stats.quizPasses / stats.quizTries) * 100)}% passed
                    · average score {Math.round(stats.quizScoreSum / stats.quizTries)}%
                  </p>
                )}
                {!statsLoading && stats.completions > stats.completers && (
                  <p className="stat-note">
                    {fmt(stats.completions)} completions in total, including repeats
                  </p>
                )}
                {stats.recent.length > 0 && (
                  <ul className="record-list">
                    {stats.recent.map((r, i) => (
                      <li key={`${r.userId}-${i}`}>
                        <span className="record-icon">🏁</span>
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

              {(quest.description || quest.instructions) && (
                <section className="drawer-section">
                  {quest.description && <p className="loc-short">{quest.description}</p>}
                  {quest.instructions && (
                    <>
                      <h4 className="mini-head">How to complete</h4>
                      <p className="loc-full">{quest.instructions}</p>
                    </>
                  )}
                </section>
              )}

              <section className="drawer-section">
                <div className="drawer-section-head">
                  <h4>Where</h4>
                </div>
                {quest.mode === 'explore' && quest.checkpoints.length > 0 ? (
                  <ol className="checkpoint-list">
                    {quest.checkpoints.map((c, i) => {
                      const loc = c.locationId ? locations.find((l) => l.id === c.locationId) : null;
                      return (
                        <li key={c.id ?? i}>
                          <span className="cp-num">{i + 1}</span>
                          {loc ? (
                            <Link to={`/locations/${loc.id}`} className="plain-link">
                              {c.name}
                            </Link>
                          ) : (
                            <span>{c.name}</span>
                          )}
                          {!loc && <small>custom point</small>}
                        </li>
                      );
                    })}
                  </ol>
                ) : linked ? (
                  <p className="where-line">
                    📍{' '}
                    <Link to={`/locations/${linked.id}`} className="plain-link">
                      {linked.name}
                    </Link>
                    {linked.status !== 'active' && <span className="chip chip-warn">Location {linked.status}</span>}
                  </p>
                ) : (
                  <p className="where-line">
                    📍 {quest.locationName || 'Custom point'}
                    {quest.latitude != null && (
                      <small>
                        {' '}
                        ({quest.latitude.toFixed(5)}, {quest.longitude.toFixed(5)})
                      </small>
                    )}
                  </p>
                )}
              </section>

              <section className="drawer-section">
                <div className="drawer-section-head">
                  <h4>Rules</h4>
                  <span className="pill small">v{quest.rulesVersion}</span>
                </div>
                <dl className="info-grid">
                  <dt>Category</dt>
                  <dd>{category ? `${category.icon} ${category.label}` : '—'}</dd>
                  <dt>Repeat</dt>
                  <dd>{repeatLabel(quest.frequency)}</dd>
                  <dt>Difficulty</dt>
                  <dd>{DIFFICULTIES.find((d) => d.key === quest.difficulty)?.label}</dd>
                  <dt>Rewards</dt>
                  <dd>
                    {fmt(quest.points)} points · {fmt(quest.xpReward)} XP
                  </dd>
                  <dt>Estimated time</dt>
                  <dd>{quest.estimatedMinutes} min</dd>
                  <dt>Available</dt>
                  <dd>
                    {quest.startAt || quest.endAt
                      ? `${quest.startAt ? dateTime(quest.startAt) : 'Now'} → ${quest.endAt ? dateTime(quest.endAt) : 'no end'}`
                      : 'Always'}
                  </dd>
                  <dt>Attempts</dt>
                  <dd>{quest.maxAttempts ? `Up to ${quest.maxAttempts}` : 'Unlimited'}</dd>
                  <dt>Time limit</dt>
                  <dd>{quest.timeLimitMinutes ? `${quest.timeLimitMinutes} min` : 'None'}</dd>
                  {quest.mode !== 'quiz' || quest.requireLocation ? (
                    <>
                      <dt>GPS radius</dt>
                      <dd>{quest.gpsRadiusMeters} m</dd>
                    </>
                  ) : null}
                  {quest.mode === 'photo' && (
                    <>
                      <dt>Photo needs</dt>
                      <dd>{quest.photoRequirements || '—'}</dd>
                    </>
                  )}
                  {quest.mode === 'explore' && (
                    <>
                      <dt>Complete when</dt>
                      <dd>
                        {quest.requiredCheckpoints
                          ? `${quest.requiredCheckpoints} of ${quest.checkpoints.length} visited`
                          : `All ${quest.checkpoints.length} visited`}
                        {quest.orderedCheckpoints ? ', in order' : ''}
                      </dd>
                    </>
                  )}
                  {quest.mode === 'quiz' && (
                    <>
                      <dt>Quiz</dt>
                      <dd>
                        {quest.quiz.questions.length} questions · pass {quest.quiz.passingScore}%
                        {quest.quiz.shuffleQuestions ? ' · shuffled' : ''}
                      </dd>
                    </>
                  )}
                  <dt>Quest ID</dt>
                  <dd className="mono">
                    <span>{quest.id}</span>
                  </dd>
                  <dt>Last updated</dt>
                  <dd>{dateTime(quest.updatedAt)}</dd>
                </dl>
              </section>

              {quest.mode === 'quiz' && quest.quiz.questions.length > 0 && (
                <section className="drawer-section">
                  <div className="drawer-section-head">
                    <h4>Questions</h4>
                    <span className="pill small">{quest.quiz.questions.length}</span>
                  </div>
                  <ol className="quiz-review">
                    {quest.quiz.questions.map((q, i) => (
                      <li key={q.id ?? i}>
                        <strong>{q.question}</strong>
                        <span>✓ {q.options?.[q.correctIndex] ?? '—'}</span>
                      </li>
                    ))}
                  </ol>
                </section>
              )}
            </div>
          </>
        )}
      </aside>

      {previewOpen && quest && (
        <QuestPreview quest={quest} coverSrc={coverSrc} locationName={linked?.name} onClose={() => setPreviewOpen(false)} />
      )}

      {confirm === 'publish' && (
        <ConfirmDialog
          title={`Publish ${quest.name}?`}
          message={`Eligible players${quest.isStudentOnly ? ' (students only)' : ''} will be able to start it${
            quest.startAt && quest.startAt > new Date() ? ` from ${dateTime(quest.startAt)}` : ' straight away'
          }.`}
          confirmLabel="Publish"
          tone="primary"
          onConfirm={() => changeStatus('active', 'Quest published')}
          onCancel={() => setConfirm(null)}
        />
      )}
      {confirm === 'activate' && (
        <ConfirmDialog
          title={`Activate ${quest.name}?`}
          message="Eligible players will be able to start it again."
          confirmLabel="Activate"
          tone="primary"
          onConfirm={() => changeStatus('active', 'Quest activated')}
          onCancel={() => setConfirm(null)}
        />
      )}
      {confirm === 'deactivate' && (
        <ConfirmDialog
          title={`Deactivate ${quest.name}?`}
          message={`Players won't be able to start it any more. ${
            stats.completions
              ? `The ${fmt(stats.completions)} ${stats.completions === 1 ? 'completion' : 'completions'} and the points players earned are kept.`
              : 'Nothing players have earned is affected.'
          }`}
          confirmLabel="Deactivate"
          tone="danger"
          onConfirm={() => changeStatus('inactive', 'Quest deactivated')}
          onCancel={() => setConfirm(null)}
        />
      )}
      {confirm === 'delete' && (
        <ConfirmDialog
          title={`Delete ${quest.name}?`}
          message="Nobody has started this quest yet, so it can be removed completely. This can't be undone."
          confirmLabel="Delete quest"
          tone="danger"
          onConfirm={runDelete}
          onCancel={() => setConfirm(null)}
        />
      )}
    </div>
  );
}
