import { useEffect, useMemo, useState } from 'react';
import { collection, doc, getDoc, getDocs, query, where } from 'firebase/firestore';
import { db } from '../firebase';
import { useLiveQuery } from './useLive';

// Field names match the mobile app's UserProfile model (users/{uid}).

export const toDate = (v) =>
  v?.toDate ? v.toDate() : v instanceof Date ? v : typeof v === 'string' || typeof v === 'number' ? new Date(v) : null;

function normalizeUser(d) {
  return {
    id: d.id,
    displayName: d.displayName || 'Unnamed player',
    email: d.email || '',
    userType: d.userType === 'student' ? 'student' : 'external',
    accountStatus: d.accountStatus || 'active',
    registrationStatus: d.registrationStatus ?? null,
    studentId: d.studentId ?? null,
    faculty: d.faculty ?? null,
    emailVerificationStatus: d.emailVerificationStatus ?? null,
    createdAt: toDate(d.createdAt),
    verifiedAt: toDate(d.verifiedAt),
    lastSignInAt: toDate(d.lastSignInAt),
    suspendedAt: toDate(d.suspendedAt),
    suspensionReason: d.suspensionReason ?? null,
    deletionPending: d.deletionPending === true,
    bio: d.bio ?? null,
    photoBase64: d.photoBase64 ?? null,
    role: d.role ?? null,
    // "Play as Guest" accounts (Firebase Anonymous Auth). userType stays
    // 'external'; isGuest turns false when the player saves their account.
    isGuest: d.isGuest === true,
    convertedFromGuestAt: toDate(d.convertedFromGuestAt),
    // Written by the app once a day while a guest plays (guests never sign in again).
    lastActiveAt: toDate(d.lastActiveAt),
  };
}

/**
 * Every player account, live. Admin documents and deleted-account
 * placeholders are left out, except a deletion that stopped halfway, which
 * stays listed so it can be finished. Search and filters run in the browser, which
 * stays fast up to a few thousand users.
 */
export function useUsers() {
  const live = useLiveQuery(() => collection(db, 'users'), []);
  const users = useMemo(
    () =>
      live.docs
        .filter((d) => d.role !== 'admin' && (d.accountStatus !== 'deleted' || d.deletionPending === true))
        .map(normalizeUser)
        .sort((a, b) => (b.createdAt?.getTime() ?? 0) - (a.createdAt?.getTime() ?? 0)),
    [live.docs],
  );
  return { users, loading: live.loading, error: live.error };
}

/** Names for quests, badges and rewards, so a user's records show titles, not IDs. */
export function useCatalog() {
  const quests = useLiveQuery(() => collection(db, 'quests'), []);
  const badges = useLiveQuery(() => collection(db, 'badges'), []);
  const rewards = useLiveQuery(() => collection(db, 'rewards'), []);
  return useMemo(
    () => ({
      quests: Object.fromEntries(quests.docs.map((q) => [q.id, q])),
      badges: Object.fromEntries(badges.docs.map((b) => [b.id, b])),
      rewards: Object.fromEntries(rewards.docs.map((r) => [r.id, r])),
    }),
    [quests.docs, badges.docs, rewards.docs],
  );
}

const isCompleted = (p) => p.isCompleted === true || p.status === 'completed' || p.completedAt != null;

/** Everything shown in the details panel for one user. */
export function useUserDetails(userId) {
  const [state, setState] = useState({ loading: true, error: null, data: null });
  const [reloadKey, setReloadKey] = useState(0);

  useEffect(() => {
    if (!userId) return undefined;
    let cancelled = false;
    setState({ loading: true, error: null, data: null });

    const byUser = (name) => getDocs(query(collection(db, name), where('userId', '==', userId)));

    Promise.all([
      getDoc(doc(db, 'leaderboardEntries', userId)),
      getDoc(doc(db, 'students', userId)).catch(() => null),
      byUser('questProgress'),
      byUser('userBadges'),
      byUser('userRewards'),
    ])
      .then(([board, student, progress, badges, rewards]) => {
        if (cancelled) return;
        const entry = board.exists() ? board.data() : null;
        setState({
          loading: false,
          error: null,
          data: {
            leaderboard: entry && {
              totalPoints: entry.totalPoints ?? 0,
              studentPoints: entry.studentPoints ?? 0,
              level: entry.level ?? 1,
              updatedAt: toDate(entry.updatedAt),
            },
            student: student?.exists() ? student.data() : null,
            completedQuests: progress.docs
              .map((d) => d.data())
              .filter(isCompleted)
              .map((p) => ({
                questId: p.questId,
                at: toDate(p.completedAt),
                // Reward snapshots saved by the app for each completion.
                completions: Array.isArray(p.completions) ? p.completions : null,
                isStudentOnly: typeof p.isStudentOnly === 'boolean' ? p.isStudentOnly : null,
                questName: p.questName ?? null,
              }))
              .sort((a, b) => (b.at?.getTime() ?? 0) - (a.at?.getTime() ?? 0)),
            badges: badges.docs
              .map((d) => d.data())
              .map((b) => ({ badgeId: b.badgeId, at: toDate(b.earnedAt) }))
              .sort((a, b) => (b.at?.getTime() ?? 0) - (a.at?.getTime() ?? 0)),
            rewards: rewards.docs
              .map((d) => d.data())
              .map((r) => ({
                rewardId: r.rewardId,
                at: toDate(r.claimedAt),
                pointsSpent: typeof r.pointsSpent === 'number' ? r.pointsSpent : null,
              }))
              .sort((a, b) => (b.at?.getTime() ?? 0) - (a.at?.getTime() ?? 0)),
          },
        });
      })
      .catch((error) => {
        console.warn('[user details]', error.code, error.message);
        if (!cancelled) setState({ loading: false, error, data: null });
      });

    return () => {
      cancelled = true;
    };
  }, [userId, reloadKey]);

  return { ...state, reload: () => setReloadKey((k) => k + 1) };
}
