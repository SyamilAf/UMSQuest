import { useEffect, useMemo, useState } from 'react';
import Avatar from './Avatar';
import ConfirmDialog from './ConfirmDialog';
import DeleteUserDialog from './DeleteUserDialog';
import { StatusChip, TypeChip } from './UserChips';
import { useAuth } from '../auth/AuthContext';
import { useCatalog, useUserDetails } from '../data/usersData';
import { reactivateUser, suspendUser } from '../data/userActions';

const dateTime = (d) =>
  d
    ? d.toLocaleString('en-MY', { day: 'numeric', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit' })
    : '—';
const dateOnly = (d) => (d ? d.toLocaleDateString('en-MY', { day: 'numeric', month: 'short', year: 'numeric' }) : '—');
const fmt = (n) => (n ?? 0).toLocaleString('en-MY');

function emailVerificationLabel(user) {
  if (user.isGuest) return 'Not required';
  if (user.emailVerificationStatus === 'verified') {
    return user.verifiedAt ? `Verified · ${dateOnly(user.verifiedAt)}` : 'Verified';
  }
  if (user.emailVerificationStatus === 'pending') return 'Pending';
  return user.userType === 'external' ? 'Not required' : '—';
}

function CopyButton({ text }) {
  const [copied, setCopied] = useState(false);
  return (
    <button
      type="button"
      className="copy-btn"
      onClick={async () => {
        try {
          await navigator.clipboard.writeText(text);
          setCopied(true);
          setTimeout(() => setCopied(false), 1500);
        } catch {
          /* clipboard blocked: ignore */
        }
      }}
    >
      {copied ? 'Copied' : 'Copy'}
    </button>
  );
}

function RecordList({ title, items, emptyText, render }) {
  const [expanded, setExpanded] = useState(false);
  const shown = expanded ? items : items.slice(0, 5);
  return (
    <section className="drawer-section">
      <div className="drawer-section-head">
        <h4>{title}</h4>
        <span className="pill small">{items.length}</span>
      </div>
      {items.length === 0 ? (
        <p className="empty">{emptyText}</p>
      ) : (
        <>
          <ul className="record-list">
            {shown.map((item, i) => (
              <li key={i}>{render(item)}</li>
            ))}
          </ul>
          {items.length > 5 && (
            <button type="button" className="link-btn" onClick={() => setExpanded((v) => !v)}>
              {expanded ? 'Show less' : `Show all ${items.length}`}
            </button>
          )}
        </>
      )}
    </section>
  );
}

export default function UserDetailDrawer({ userId, user, usersLoading, onClose }) {
  const details = useUserDetails(userId);
  const catalog = useCatalog();
  const { user: admin } = useAuth();
  const [confirm, setConfirm] = useState(null); // 'suspend' | 'reactivate' | null
  // Snapshot of the user being deleted: they vanish from the live list mid-way.
  const [deleteTarget, setDeleteTarget] = useState(null);
  const [toast, setToast] = useState('');

  useEffect(() => {
    if (!toast) return undefined;
    const timer = setTimeout(() => setToast(''), 2600);
    return () => clearTimeout(timer);
  }, [toast]);

  async function runSuspend(reason) {
    await suspendUser(userId, { reason, adminId: admin?.uid ?? null });
    setConfirm(null);
    setToast('Account suspended');
    details.reload();
  }

  async function runReactivate() {
    await reactivateUser(userId, { adminId: admin?.uid ?? null });
    setConfirm(null);
    setToast('Account reactivated');
  }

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

  const data = details.data;

  // Same formula as the mobile app's computeUserStats(): points and XP are
  // summed from the snapshot saved with each completion (repeats included),
  // so later quest edits don't change them; level = XP / 200 + 1. Available
  // points = total points minus what was paid for claimed rewards.
  const stats = useMemo(() => {
    if (!data) return null;
    let points = 0;
    let xp = 0;
    let studentPoints = 0;
    for (const q of data.completedQuests) {
      const quest = catalog.quests[q.questId];
      const list = q.completions?.length ? q.completions : quest ? [{ points: quest.points ?? 0, xp: quest.xpReward ?? 0 }] : [];
      const studentQuest = q.isStudentOnly ?? quest?.isStudentOnly ?? false;
      for (const c of list) {
        points += Number(c.points) || 0;
        xp += Number(c.xp) || 0;
        if (studentQuest) studentPoints += Number(c.points) || 0;
      }
    }
    const spent = data.rewards.reduce((sum, r) => sum + (r.pointsSpent ?? catalog.rewards[r.rewardId]?.pointsCost ?? 0), 0);
    return { points, level: Math.floor(xp / 200) + 1, studentPoints, available: Math.max(0, points - spent) };
  }, [data, catalog]);
  const isStudent = user?.userType === 'student';
  const studentId = user?.studentId ?? data?.student?.studentId ?? null;
  const faculty = user?.faculty ?? data?.student?.faculty ?? null;

  return (
    <div className="drawer-layer" role="dialog" aria-modal="true" aria-label="User details">
      <button type="button" className="drawer-backdrop" aria-label="Close" onClick={onClose} />
      <aside className="drawer">
        <button type="button" className="drawer-close" aria-label="Close" onClick={onClose}>
          ✕
        </button>

        {!user ? (
          <div className="drawer-body">
            <p className="empty">{usersLoading ? 'Loading…' : 'This user could not be found.'}</p>
          </div>
        ) : (
          <div className="drawer-body">
            <header className="drawer-profile">
              <Avatar name={user.displayName} photoBase64={user.photoBase64} size={76} />
              <div>
                <h2>{user.displayName}</h2>
                <div className="drawer-chips">
                  <TypeChip type={user.userType} guest={user.isGuest} />
                  <StatusChip status={user.accountStatus} />
                  {user.registrationStatus && user.registrationStatus !== 'complete' && (
                    <span className="chip chip-warn">Registration incomplete</span>
                  )}
                </div>
              </div>
            </header>
            {user.bio && <p className="drawer-bio">“{user.bio}”</p>}

            {user.accountStatus === 'deleted' && (
              <div className="suspended-banner">
                <strong>Deletion didn't finish</strong>
                <span>The account is locked. Finish deleting to remove the rest of their data.</span>
              </div>
            )}

            {user.accountStatus === 'suspended' && (
              <div className="suspended-banner">
                <strong>Suspended{user.suspendedAt ? ` · ${dateTime(user.suspendedAt)}` : ''}</strong>
                {user.suspensionReason && <span>Reason: {user.suspensionReason}</span>}
              </div>
            )}

            <div className="drawer-actions">
              {user.accountStatus === 'deleted' ? (
                <button type="button" className="btn btn-danger" onClick={() => setDeleteTarget(user)}>
                  Finish deleting
                </button>
              ) : (
                <>
                  {user.accountStatus === 'suspended' ? (
                    <button type="button" className="btn btn-primary" onClick={() => setConfirm('reactivate')}>
                      Reactivate account
                    </button>
                  ) : (
                    <button type="button" className="btn btn-danger-outline" onClick={() => setConfirm('suspend')}>
                      Suspend account
                    </button>
                  )}
                  <button type="button" className="btn btn-ghost-danger" onClick={() => setDeleteTarget(user)}>
                    Delete account
                  </button>
                </>
              )}
            </div>

            <section className="drawer-section">
              <div className="progress-tiles">
                <div>
                  <span>Points</span>
                  <strong>{stats ? fmt(stats.points) : '—'}</strong>
                </div>
                <div>
                  <span>Level</span>
                  <strong>{stats ? stats.level : '—'}</strong>
                </div>
                <div>
                  <span>Quests</span>
                  <strong>{stats ? fmt(data.completedQuests.length) : '—'}</strong>
                </div>
                <div>
                  <span>Badges</span>
                  <strong>{stats ? fmt(data.badges.length) : '—'}</strong>
                </div>
              </div>
              {stats && (
                <p className="tile-note">
                  {fmt(stats.available)} available to spend
                  {isStudent && ` · ${fmt(stats.studentPoints)} from student quests`}
                </p>
              )}
            </section>

            <section className="drawer-section">
              <div className="drawer-section-head">
                <h4>Account</h4>
              </div>
              <dl className="info-grid">
                <dt>User ID</dt>
                <dd className="mono">
                  <span>{user.id}</span>
                  <CopyButton text={user.id} />
                </dd>
                <dt>Full name</dt>
                <dd>{user.displayName}</dd>
                <dt>Email address</dt>
                <dd>{user.email || (user.isGuest ? 'None (guest)' : '—')}</dd>
                <dt>Account type</dt>
                <dd>{isStudent ? 'Student' : user.isGuest ? 'Guest (account not saved yet)' : 'External user'}</dd>
                {user.convertedFromGuestAt && (
                  <>
                    <dt>Saved from guest</dt>
                    <dd>{dateTime(user.convertedFromGuestAt)}</dd>
                  </>
                )}
                {isStudent && (
                  <>
                    <dt>Student ID</dt>
                    <dd>{studentId || '—'}</dd>
                    <dt>Faculty</dt>
                    <dd>{faculty || '—'}</dd>
                  </>
                )}
                <dt>Account created</dt>
                <dd>{dateTime(user.createdAt)}</dd>
                <dt>Email verification</dt>
                <dd>{emailVerificationLabel(user)}</dd>
                <dt>Account status</dt>
                <dd className="capitalize">{user.accountStatus}</dd>
                <dt>Last sign-in</dt>
                <dd>{dateTime(user.lastSignInAt)}</dd>
                <dt>Last active</dt>
                {/* Guests have no leaderboard entry: fall back to their latest quest. */}
                <dd>
                  {details.loading
                    ? '—'
                    : dateTime(data?.leaderboard?.updatedAt ?? data?.completedQuests?.[0]?.at ?? null)}
                </dd>
              </dl>
            </section>

            {details.error ? (
              <p className="empty">Could not load this user's progress ({details.error.code}).</p>
            ) : details.loading ? (
              <p className="empty">Loading progress…</p>
            ) : (
              <>
                <RecordList
                  title="Completed quests"
                  items={data.completedQuests}
                  emptyText="No quests completed yet."
                  render={(q) => (
                    <>
                      <span className="record-icon">🎯</span>
                      <span className="record-name">
                        {catalog.quests[q.questId]?.name ?? q.questName ?? 'Removed quest'}
                        {q.completions?.length > 1 && <small> · ×{q.completions.length}</small>}
                      </span>
                      <time>{dateOnly(q.at)}</time>
                    </>
                  )}
                />
                <RecordList
                  title="Badges earned"
                  items={data.badges}
                  emptyText="No badges earned yet."
                  render={(b) => (
                    <>
                      <span className="record-icon">🏅</span>
                      <span className="record-name">{catalog.badges[b.badgeId]?.name ?? 'Removed badge'}</span>
                      <time>{dateOnly(b.at)}</time>
                    </>
                  )}
                />
                <RecordList
                  title="Rewards claimed"
                  items={data.rewards}
                  emptyText="No rewards claimed yet."
                  render={(r) => {
                    const reward = catalog.rewards[r.rewardId];
                    return (
                      <>
                        <span className="record-icon">🎁</span>
                        <span className="record-name">
                          {reward?.name ?? 'Removed reward'}
                          {(r.pointsSpent ?? reward?.pointsCost) != null && <small> · {fmt(r.pointsSpent ?? reward.pointsCost)} pts</small>}
                        </span>
                        <time>{dateOnly(r.at)}</time>
                      </>
                    );
                  }}
                />
              </>
            )}
          </div>
        )}
        {toast && <div className="toast" role="status">{toast}</div>}
      </aside>

      {confirm === 'suspend' && user && (
        <ConfirmDialog
          title={`Suspend ${user.displayName}?`}
          message="They will be signed out of the app straight away and can't sign in again until you reactivate the account. They'll also be removed from the leaderboard while suspended."
          confirmLabel="Suspend account"
          tone="danger"
          withReason
          reasonLabel="Reason (shown to the user)"
          reasonPlaceholder="e.g. Submitting fake quest photos"
          onConfirm={runSuspend}
          onCancel={() => setConfirm(null)}
        />
      )}
      {deleteTarget && (
        <DeleteUserDialog
          user={deleteTarget}
          adminId={admin?.uid ?? null}
          resuming={deleteTarget.accountStatus === 'deleted'}
          recordCounts={
            data && {
              quests: data.completedQuests.length,
              badges: data.badges.length,
              rewards: data.rewards.length,
            }
          }
          onCancel={() => setDeleteTarget(null)}
          onDeleted={() => {
            setDeleteTarget(null);
            onClose();
          }}
        />
      )}
      {confirm === 'reactivate' && user && (
        <ConfirmDialog
          title={`Reactivate ${user.displayName}?`}
          message="They'll be able to sign in again. Their points and progress are unchanged, and they'll reappear on the leaderboard the next time they open the app."
          confirmLabel="Reactivate account"
          tone="primary"
          onConfirm={runReactivate}
          onCancel={() => setConfirm(null)}
        />
      )}
    </div>
  );
}
