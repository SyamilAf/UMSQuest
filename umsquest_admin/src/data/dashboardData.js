import { useEffect, useMemo, useState } from 'react';
import {
  Timestamp,
  collection,
  doc,
  getDoc,
  limit,
  orderBy,
  query,
  where,
} from 'firebase/firestore';
import { db } from '../firebase';
import { useLiveQuery, useServerCount } from './useLive';

// Field names below match the mobile app's models exactly
// (UserProfile, CampusQuest, CampusReward, UserReward, QuestProgress,
// FeedbackSubmission, LeaderboardEntry, AppStatus).

function startOfWeek() {
  const d = new Date();
  const day = (d.getDay() + 6) % 7; // Monday = 0
  d.setHours(0, 0, 0, 0);
  d.setDate(d.getDate() - day);
  return d;
}

const toDate = (value) => (value?.toDate ? value.toDate() : value instanceof Date ? value : null);

/** Shared by the header bell and the dashboard. */
export function useNewFeedback() {
  return useLiveQuery(() => query(collection(db, 'feedback'), where('status', '==', 'New')), []);
}

/** Looks up display names for a set of user IDs, caching across renders. */
const nameCache = new Map();
const guestIds = new Set(); // ids whose profile says isGuest: true
function useUserNames(userIds) {
  const key = [...new Set(userIds)].sort().join(',');
  const [, force] = useState(0);

  useEffect(() => {
    const missing = key ? key.split(',').filter((id) => id && !nameCache.has(id)) : [];
    if (missing.length === 0) return;
    let cancelled = false;
    Promise.all(
      missing.map(async (id) => {
        try {
          const snap = await getDoc(doc(db, 'users', id));
          const data = snap.exists() ? snap.data() : null;
          if (data?.isGuest === true) guestIds.add(id);
          else guestIds.delete(id);
          nameCache.set(id, data?.displayName || 'Player');
        } catch {
          nameCache.set(id, 'Player');
        }
      }),
    ).then(() => !cancelled && force((n) => n + 1));
    return () => {
      cancelled = true;
    };
  }, [key]);

  return (id) => nameCache.get(id);
}

export function useDashboardData() {
  // ---- live, small collections ----
  const quests = useLiveQuery(() => collection(db, 'quests'), []);
  const rewards = useLiveQuery(() => collection(db, 'rewards'), []);
  const badges = useLiveQuery(() => collection(db, 'badges'), []);
  const locations = useLiveQuery(() => collection(db, 'locations'), []);
  const shortcuts = useLiveQuery(() => collection(db, 'campusPaths'), []);
  const tours = useLiveQuery(() => collection(db, 'tours'), []);
  const broadcasts = useLiveQuery(() => collection(db, 'broadcastNotifications'), []);
  const newFeedback = useNewFeedback();

  // ---- server counts for large collections ----
  // Player accounts only: admin documents have no accountStatus, and deleted
  // accounts are left as 'deleted' markers, so both fall outside this filter.
  const playersCount = useServerCount(
    () => query(collection(db, 'users'), where('accountStatus', 'in', ['active', 'inactive', 'suspended'])),
    [],
  );
  const students = useServerCount(
    () => query(collection(db, 'users'), where('userType', '==', 'student')),
    [],
  );
  // "Play as Guest" accounts (isGuest: true, userType 'external').
  const guests = useServerCount(
    () =>
      query(
        collection(db, 'users'),
        where('isGuest', '==', true),
        where('accountStatus', 'in', ['active', 'inactive', 'suspended']),
      ),
    [],
  );
  const claimsTotal = useServerCount(() => collection(db, 'userRewards'), []);
  const weekStart = useMemo(() => Timestamp.fromDate(startOfWeek()), []);
  const claimsWeek = useServerCount(
    () => query(collection(db, 'userRewards'), where('claimedAt', '>=', weekStart)),
    [weekStart],
  );
  const feedbackTotal = useServerCount(() => collection(db, 'feedback'), []);

  // ---- latest activity (live, limited) ----
  const recentCompletions = useLiveQuery(
    () => query(collection(db, 'questProgress'), orderBy('completedAt', 'desc'), limit(8)),
    [],
  );
  const recentClaims = useLiveQuery(
    () => query(collection(db, 'userRewards'), orderBy('claimedAt', 'desc'), limit(8)),
    [],
  );
  const recentFeedback = useLiveQuery(
    () => query(collection(db, 'feedback'), orderBy('createdAt', 'desc'), limit(8)),
    [],
  );
  const recentSignups = useLiveQuery(
    () => query(collection(db, 'users'), orderBy('createdAt', 'desc'), limit(8)),
    [],
  );
  const topPlayers = useLiveQuery(
    // A few extra so the list still has five after guests are dropped.
    () => query(collection(db, 'leaderboardEntries'), orderBy('totalPoints', 'desc'), limit(10)),
    [],
  );

  // ---- derived numbers ----
  // players counts everyone (guests included); registered = students + visitors.
  const players = playersCount.count;
  const registered = players == null || guests.count == null ? null : players - guests.count;
  const visitors = registered == null || students.count == null ? null : registered - students.count;

  const activeQuests = quests.loading ? null : quests.docs.filter((q) => q.isActive !== false);
  const studentOnlyQuests = activeQuests?.filter((q) => q.isStudentOnly === true).length ?? null;

  const questName = useMemo(
    () => Object.fromEntries(quests.docs.map((q) => [q.id, q.name || q.title || 'a quest'])),
    [quests.docs],
  );
  const rewardName = useMemo(
    () => Object.fromEntries(rewards.docs.map((r) => [r.id, r.name || 'a reward'])),
    [rewards.docs],
  );

  // ---- merged activity feed ----
  const userIds = [
    ...recentCompletions.docs.map((d) => d.userId),
    ...recentClaims.docs.map((d) => d.userId),
    ...topPlayers.docs.map((d) => d.id),
  ].filter(Boolean);
  const nameOf = useUserNames(userIds);

  // Guests never appear in Top Players (wait until each profile is known).
  const topChecked = topPlayers.docs.every((p) => nameCache.has(p.id));
  const topNonGuests = topPlayers.docs.filter((p) => !guestIds.has(p.id)).slice(0, 5);

  const activity = useMemo(() => {
    const items = [];
    for (const p of recentCompletions.docs) {
      items.push({
        id: `q-${p.id}`,
        kind: 'quest',
        who: nameOf(p.userId),
        what: `completed ${questName[p.questId] ?? 'a quest'}`,
        at: toDate(p.completedAt),
      });
    }
    for (const c of recentClaims.docs) {
      items.push({
        id: `r-${c.id}`,
        kind: 'reward',
        who: nameOf(c.userId),
        what: `claimed ${rewardName[c.rewardId] ?? 'a reward'}`,
        at: toDate(c.claimedAt),
      });
    }
    for (const f of recentFeedback.docs) {
      items.push({
        id: `f-${f.id}`,
        kind: 'feedback',
        who: f.userName || 'Player',
        what: f.type === 'bug' ? 'reported a bug' : 'sent feedback',
        at: toDate(f.createdAt),
      });
    }
    for (const u of recentSignups.docs) {
      if (u.role === 'admin') continue;
      items.push({
        id: `u-${u.id}`,
        kind: 'signup',
        who: u.displayName || 'New player',
        what: u.userType === 'student' ? 'joined as a student' : 'joined as a visitor',
        at: toDate(u.createdAt),
      });
    }
    return items
      .filter((i) => i.at)
      .sort((a, b) => b.at - a.at)
      .slice(0, 8);
  }, [recentCompletions.docs, recentClaims.docs, recentFeedback.docs, recentSignups.docs, questName, rewardName, nameOf]);

  const activityLoading =
    recentCompletions.loading || recentClaims.loading || recentFeedback.loading || recentSignups.loading;

  return {
    stats: {
      players,
      students: students.count,
      visitors,
      registered,
      guests: guests.count,
      activeQuests: activeQuests?.length ?? null,
      studentOnlyQuests,
      claimsTotal: claimsTotal.count,
      claimsWeek: claimsWeek.count,
      newFeedback: newFeedback.loading ? null : newFeedback.docs.length,
      feedbackTotal: feedbackTotal.count,
    },
    moduleCounts: {
      users: players,
      locations: locations.loading ? null : locations.docs.length,
      // Hidden (null) until the campusPaths rules are published.
      shortcuts: shortcuts.loading || shortcuts.error ? null : shortcuts.docs.length,
      // Hidden (null) until the tours rules are published.
      tours: tours.loading || tours.error ? null : tours.docs.length,
      quests: quests.loading ? null : quests.docs.length,
      rewards: rewards.loading ? null : rewards.docs.length,
      badges: badges.loading ? null : badges.docs.length,
      leaderboard: 'Live',
      insights: newFeedback.loading ? null : newFeedback.docs.length,
      notifications: broadcasts.loading ? null : broadcasts.docs.length,
    },
    activity,
    activityLoading,
    topPlayers: topNonGuests,
    topPlayersLoading: topPlayers.loading || !topChecked,
  };
}
