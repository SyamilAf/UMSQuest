import { useEffect, useMemo, useState } from 'react';
import { collection, doc, getCountFromServer, getDoc, limit, orderBy, query, where } from 'firebase/firestore';
import { db } from '../firebase';
import { msOf } from './translations';
import { useLiveQuery } from './useLive';
import { toDate } from './usersData';

// Admin announcements (broadcastNotifications/{id}) -- shown in every
// matching player's notification inbox -- and the notifications the app
// sends automatically to one player (notifications/{id}).
// Banner images: small thumb inline, full image in broadcastImages/{id}.

export const NOTIF_CATEGORIES = [
  { key: 'announcement', label: 'Announcement', icon: '📢', color: '#475569' },
  { key: 'quest_available', label: 'New Quest', icon: '🎯', color: '#14a06e' },
  { key: 'location_added', label: 'New Location', icon: '📍', color: '#0891b2' },
  { key: 'reward_available', label: 'New Reward', icon: '🎁', color: '#db2777' },
  { key: 'special_event', label: 'Event', icon: '🎉', color: '#e11d48' },
  { key: 'system_update', label: 'Maintenance', icon: '🛠️', color: '#2563eb' },
];
const CATEGORY_BY_KEY = Object.fromEntries(NOTIF_CATEGORIES.map((c) => [c.key, c]));
export const notifCategoryOf = (k) => CATEGORY_BY_KEY[k] ?? CATEGORY_BY_KEY.announcement;

/** What the app sends on its own, keyed by the category it writes. */
export const SYSTEM_TYPES = [
  { key: 'quest_completed', label: 'Quest completed', icon: '🎉', color: '#22c55e' },
  { key: 'badge_unlocked', label: 'Badge unlocked', icon: '🏅', color: '#ca8a04' },
  { key: 'reward_claimed', label: 'Reward claimed', icon: '🎁', color: '#db2777' },
  { key: 'milestone_reached', label: 'Level up', icon: '⭐', color: '#f2a93b' },
  { key: 'student_features_unlocked', label: 'Student features', icon: '🎓', color: '#6d28d9' },
  { key: 'feedback_update', label: 'Feedback update', icon: '💬', color: '#2563eb' },
];
const SYSTEM_BY_KEY = Object.fromEntries(SYSTEM_TYPES.map((t) => [t.key, t]));
export const systemTypeOf = (k) => SYSTEM_BY_KEY[k] ?? { key: k, label: k?.replace(/_/g, ' ') ?? 'Other', icon: '🔔', color: '#94a49e' };

export const AUDIENCES = [
  { key: 'all', label: 'All Users', short: 'All users' },
  { key: 'student', label: 'Students Only', short: 'Students only' },
  { key: 'external', label: 'External Users Only', short: 'External users only' },
];
export const audienceOf = (k) => AUDIENCES.find((a) => a.key === k) ?? AUDIENCES[0];

/**
 * Where tapping the notification takes the player. `item` = needs an ID.
 * The app (Notifications Stage 2) opens each of these.
 */
export const ACTIONS = [
  { key: '', label: 'No action (information only)' },
  { key: 'quest_detail', label: 'A quest', item: 'quest', button: 'View quest' },
  { key: 'location_detail', label: 'A location', item: 'location', button: 'View on map' },
  { key: 'reward_detail', label: 'A reward', item: 'reward', button: 'View reward' },
  { key: 'leaderboard_event', label: 'A seasonal leaderboard', item: 'event', button: 'View leaderboard' },
  { key: 'quests_tab', label: 'Quests screen', button: 'Browse quests' },
  { key: 'map', label: 'Campus map', button: 'Open map' },
  { key: 'rewards', label: 'Rewards screen', button: 'See rewards' },
  { key: 'leaderboard', label: 'Leaderboard screen', button: 'Open leaderboard' },
  { key: 'badges', label: 'Badges screen', button: 'See badges' },
  { key: 'feedback', label: 'Feedback form', button: 'Send feedback' },
];
export const actionOf = (k) => ACTIONS.find((a) => a.key === (k ?? '')) ?? ACTIONS[0];

export function normalizeAnnouncement(d) {
  const status = ['draft', 'published', 'inactive'].includes(d.status)
    ? d.status
    : d.isActive === false
      ? 'inactive'
      : 'published'; // older announcements made before this module
  return {
    id: d.id,
    title: d.title || 'Untitled notification',
    body: d.body ?? '',
    category: CATEGORY_BY_KEY[d.category] ? d.category : 'announcement',
    audience: ['all', 'student', 'external'].includes(d.audience) ? d.audience : 'all',
    actionTarget: d.actionTarget ?? '',
    actionId: d.actionId ?? null,
    actionLabel: d.actionLabel ?? '',
    ms: msOf(d), // Bahasa Melayu title / body / actionLabel
    hasImage: d.hasImage === true,
    imageThumb: d.imageThumb ?? null,
    pinned: d.pinned === true,
    status,
    publishAt: toDate(d.publishAt) ?? (status === 'published' ? toDate(d.createdAt) : null),
    expireAt: toDate(d.expireAt),
    createdAt: toDate(d.createdAt),
    updatedAt: toDate(d.updatedAt),
  };
}

/** draft · scheduled · live · expired · inactive */
export function phaseOf(n, now = Date.now()) {
  if (n.status === 'draft') return 'draft';
  if (n.status === 'inactive') return 'inactive';
  if (n.publishAt && n.publishAt.getTime() > now) return 'scheduled';
  if (n.expireAt && n.expireAt.getTime() <= now) return 'expired';
  return 'live';
}

export const PHASES = {
  live: { label: 'Published', chip: 'chip-ok' },
  scheduled: { label: 'Scheduled', chip: 'chip-student' },
  draft: { label: 'Draft', chip: 'chip-warn' },
  expired: { label: 'Ended', chip: 'chip-muted' },
  inactive: { label: 'Inactive', chip: 'chip-muted' },
};

export const imageSrc = (thumbOrFull, mime = 'image/jpeg') => (thumbOrFull ? `data:${mime};base64,${thumbOrFull}` : null);

export function useAnnouncementsLive() {
  const live = useLiveQuery(() => collection(db, 'broadcastNotifications'), []);
  const announcements = useMemo(
    () =>
      live.docs
        .map(normalizeAnnouncement)
        .sort((a, b) => ((b.publishAt ?? b.createdAt)?.getTime() ?? 0) - ((a.publishAt ?? a.createdAt)?.getTime() ?? 0)),
    [live.docs],
  );
  return { announcements, loading: live.loading, error: live.error };
}

/** The full banner image (broadcastImages/{id}). */
export function useAnnouncementImage(id, hasImage) {
  const [src, setSrc] = useState(null);
  useEffect(() => {
    if (!id || !hasImage) {
      setSrc(null);
      return undefined;
    }
    let cancelled = false;
    getDoc(doc(db, 'broadcastImages', id))
      .then((snap) => !cancelled && setSrc(snap.exists() ? imageSrc(snap.data().image) : null))
      .catch(() => !cancelled && setSrc(null));
    return () => {
      cancelled = true;
    };
  }, [id, hasImage]);
  return src;
}

/** How many players have opened each announcement (userBroadcastReads), by ID. */
export function useReadCounts(ids) {
  const key = ids.join(',');
  const [counts, setCounts] = useState({});
  useEffect(() => {
    let cancelled = false;
    if (!key) return undefined;
    Promise.all(
      key.split(',').map((id) =>
        getCountFromServer(query(collection(db, 'userBroadcastReads'), where('broadcastId', '==', id)))
          .then((s) => [id, s.data().count])
          .catch(() => [id, null]),
      ),
    ).then((pairs) => !cancelled && setCounts(Object.fromEntries(pairs)));
    return () => {
      cancelled = true;
    };
  }, [key]);
  return counts;
}

/** The latest automatic notifications, live. */
export function useRecentSystemNotifications(n = 12) {
  return useLiveQuery(() => query(collection(db, 'notifications'), orderBy('createdAt', 'desc'), limit(n)), [n]);
}

/** All-time count per automatic notification type (count queries, ~1 read each). */
export function useSystemCounts() {
  const [state, setState] = useState({ loading: true, counts: {}, total: null });
  useEffect(() => {
    let cancelled = false;
    Promise.all([
      getCountFromServer(collection(db, 'notifications')).then((s) => ['__total', s.data().count]),
      ...SYSTEM_TYPES.map((t) =>
        getCountFromServer(query(collection(db, 'notifications'), where('category', '==', t.key)))
          .then((s) => [t.key, s.data().count])
          .catch(() => [t.key, null]),
      ),
    ])
      .then((pairs) => {
        if (cancelled) return;
        const counts = Object.fromEntries(pairs);
        setState({ loading: false, total: counts.__total, counts });
      })
      .catch((error) => {
        console.warn('[system counts]', error.code);
        if (!cancelled) setState({ loading: false, counts: {}, total: null, error });
      });
    return () => {
      cancelled = true;
    };
  }, []);
  return state;
}

/** Re-renders every minute so Scheduled / Published / Ended stay correct. */
export function useMinuteTick() {
  const [now, setNow] = useState(() => Date.now());
  useEffect(() => {
    const t = setInterval(() => setNow(Date.now()), 60_000);
    return () => clearInterval(t);
  }, []);
  return now;
}

