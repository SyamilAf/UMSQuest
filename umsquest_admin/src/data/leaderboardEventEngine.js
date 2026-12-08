import { useEffect } from 'react';
import {
  Timestamp,
  collection,
  deleteField,
  doc,
  documentId,
  getDoc,
  getDocs,
  onSnapshot,
  query,
  runTransaction,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';
import { db } from '../firebase';
import { MAX_STORED_ROWS, nextPeriod, normalizeEvent, phaseOf } from './leaderboardEvents';
import { cleanMs, msForCreate, msOf, text } from './translations';

// Calculates seasonal leaderboard standings from players' completion records
// (questProgress), so a score can never be sent in by the app. Without a paid
// backend this runs in the admin portal: whenever any admin has the portal
// open, live events are recalculated every 30 minutes (or on Refresh) and
// events that have ended get their final results saved (and prizes given)
// automatically.
//
// Cost: a recalculation reads the progress records that changed since the
// event started, plus each new participant's profile once an hour.

const STALE_MS = 30 * 60 * 1000;
const LOCK_MS = 5 * 60 * 1000;
const QUESTS_MS = 10 * 60 * 1000;
const USERS_MS = 60 * 60 * 1000;
// Guest profiles are re-read sooner, so a guest who saves their account
// starts counting on the next refresh instead of up to an hour later.
const GUEST_USERS_MS = 5 * 60 * 1000;

const millis = (v) => (v?.toMillis ? v.toMillis() : v instanceof Date ? v.getTime() : typeof v === 'number' ? v : null);

// ---------- players and quests (cached) ----------
let questsCache = null;
const userCache = new Map(); // uid -> { data, at }

async function loadQuests(force) {
  if (!force && questsCache && Date.now() - questsCache.at < QUESTS_MS) return questsCache.byId;
  const snap = await getDocs(collection(db, 'quests'));
  questsCache = { at: Date.now(), byId: new Map(snap.docs.map((d) => [d.id, d.data()])) };
  return questsCache.byId;
}

/** Profiles of just these players (30 per read), cached for an hour. */
async function loadUsers(ids, force) {
  const now = Date.now();
  const missing = ids.filter((id) => {
    const c = userCache.get(id);
    const ttl = c?.data?.isGuest === true ? GUEST_USERS_MS : USERS_MS;
    return force || !c || now - c.at > ttl;
  });
  for (let i = 0; i < missing.length; i += 30) {
    const chunk = missing.slice(i, i + 30);
    const snap = await getDocs(query(collection(db, 'users'), where(documentId(), 'in', chunk)));
    const found = new Map(snap.docs.map((d) => [d.id, d.data()]));
    chunk.forEach((id) => userCache.set(id, { data: found.get(id) ?? null, at: now }));
  }
  return new Map(ids.map((id) => [id, userCache.get(id)?.data ?? null]));
}

function eligible(user, eligibility) {
  if (!user || user.role === 'admin') return false;
  if ((user.accountStatus ?? 'active') !== 'active') return false;
  // Guests are left out of standings and prizes while they are still guests;
  // once they save their account (isGuest false) they count normally.
  if (user.isGuest === true) return false;
  const type = user.userType === 'student' ? 'student' : 'external';
  return eligibility === 'all' || eligibility === type;
}

/**
 * Every eligible player's score from completions inside the event window
 * (start inclusive, end exclusive). Ties go to whoever reached the score first.
 */
export async function calculateStandings(event, { fresh = false } = {}) {
  const start = event.startAt.getTime();
  const end = event.endAt.getTime();
  const only = event.scoring === 'challenges' ? new Set(event.questIds) : null;

  // A record's completedAt is its latest completion, so any record with a
  // completion inside the window has completedAt >= the start.
  const snap = await getDocs(
    query(collection(db, 'questProgress'), where('completedAt', '>=', Timestamp.fromDate(event.startAt))),
  );

  const records = snap.docs.map((d) => d.data()).filter((p) => p.userId && (!only || only.has(p.questId)));
  const [questsById, usersById] = await Promise.all([
    loadQuests(fresh),
    loadUsers([...new Set(records.map((p) => p.userId))], fresh),
  ]);

  const byUser = new Map();
  for (const p of records) {
    const user = usersById.get(p.userId);
    if (!eligible(user, event.eligibility)) continue;

    const quest = questsById.get(p.questId);
    // Records from before reward snapshots: one completion at the quest's points.
    const list =
      Array.isArray(p.completions) && p.completions.length > 0
        ? p.completions
        : p.completedAt && quest
          ? [{ completedAt: p.completedAt, points: quest.points ?? 0 }]
          : [];

    for (const c of list) {
      const at = millis(c.completedAt);
      if (at == null || at < start || at >= end) continue;
      const points = Number(c.points) || 0;
      let row = byUser.get(p.userId);
      if (!row) {
        row = {
          userId: p.userId,
          name: user.displayName || 'Explorer',
          userType: user.userType === 'student' ? 'student' : 'external',
          score: 0,
          quests: 0,
          points: 0,
          reachedAt: 0,
        };
        byUser.set(p.userId, row);
      }
      row.quests += 1;
      row.points += points;
      const gained = event.scoring === 'quests' ? 1 : points;
      row.score += gained;
      if (gained > 0) row.reachedAt = Math.max(row.reachedAt, at);
    }
  }

  const rows = [...byUser.values()]
    .map((r) => ({ ...r, reachedAt: r.reachedAt || null }))
    .sort((a, b) => b.score - a.score || (a.reachedAt ?? Infinity) - (b.reachedAt ?? Infinity) || a.name.localeCompare(b.name))
    .map((r, i) => ({ ...r, rank: i + 1 }));

  return {
    rows,
    participants: rows.length,
    totalScore: rows.reduce((s, r) => s + r.score, 0),
    recordsRead: snap.size,
  };
}

async function publishStandings(event, standings, { final, adminId, prizes }) {
  const stored = standings.rows.slice(0, MAX_STORED_ROWS).map((r) => ({
    ...r,
    reachedAt: r.reachedAt ? Timestamp.fromMillis(r.reachedAt) : null,
  }));
  const top = standings.rows[0] ?? null;
  const batch = writeBatch(db);
  batch.set(doc(db, 'leaderboardEventResults', event.id), {
    eventId: event.id,
    final,
    calculatedAt: serverTimestamp(),
    calculatedBy: adminId ?? null,
    windowStart: Timestamp.fromDate(event.startAt),
    windowEnd: Timestamp.fromDate(event.endAt),
    participants: standings.participants,
    totalScore: standings.totalScore,
    truncated: standings.rows.length > MAX_STORED_ROWS,
    rows: stored,
    ...(prizes ? { prizes, prizesAwardedAt: serverTimestamp() } : {}),
  });
  batch.update(doc(db, 'leaderboardEvents', event.id), {
    participants: standings.participants,
    topScore: top?.score ?? 0,
    leaderName: top?.name ?? null,
    calculatedAt: serverTimestamp(),
    ...(final ? { finalized: true, finalizedAt: serverTimestamp(), finalizingAt: deleteField() } : {}),
  });
  await batch.commit();
}

/** Gives the event's prize to the top players. Players who already have it are skipped. */
async function awardPrizes(event, rows) {
  const winners = rows.filter((r) => r.score > 0).slice(0, event.prizeTopN);
  if (winners.length === 0) return [];
  const isBadge = event.prizeKind === 'badge';
  const itemId = isBadge ? event.prizeBadgeId : event.prizeRewardId;
  if (!itemId) return [];
  const item = await getDoc(doc(db, isBadge ? 'badges' : 'rewards', itemId));
  if (!item.exists()) return [];
  const itemName = item.data().name ?? (isBadge ? 'badge' : 'reward');
  // For players using the app in Bahasa Melayu (Malay names where there are some)
  const itemNameMs = text(msOf(item.data()).name) || itemName;
  const eventNameMs = text(event.ms?.name) || event.name;

  const results = [];
  const batch = writeBatch(db);
  for (const w of winners) {
    const ref = doc(db, isBadge ? 'userBadges' : 'userRewards', `${w.userId}_${itemId}`);
    const existing = await getDoc(ref);
    if (existing.exists()) {
      results.push({ userId: w.userId, name: w.name, rank: w.rank, status: 'alreadyHad' });
      continue;
    }
    const source = { source: 'leaderboardEvent', eventId: event.id, eventRank: w.rank };
    if (isBadge) {
      batch.set(ref, { userId: w.userId, badgeId: itemId, earnedAt: serverTimestamp(), ...source });
    } else {
      batch.set(ref, {
        userId: w.userId,
        rewardId: itemId,
        claimedAt: serverTimestamp(),
        pointsSpent: 0,
        rewardName: itemName,
        rewardType: item.data().rewardType ?? null,
        ...source,
      });
    }
    batch.set(doc(collection(db, 'notifications')), {
      userId: w.userId,
      type: isBadge ? 'actionable' : 'informational',
      category: isBadge ? 'badge_unlocked' : 'reward_claimed',
      title: 'Leaderboard prize',
      body: `You finished #${w.rank} in “${event.name}” and won the “${itemName}” ${isBadge ? 'badge' : 'reward'}!`,
      translations: {
        ms: {
          title: 'Hadiah carta kedudukan',
          body: `Anda menduduki tempat ke-${w.rank} dalam “${eventNameMs}” dan memenangi ${isBadge ? 'lencana' : 'ganjaran'} “${itemNameMs}”!`,
        },
      },
      ...(isBadge ? { actionTarget: 'badge_detail', actionId: itemId } : {}),
      isRead: false,
      createdAt: serverTimestamp(),
    });
    results.push({ userId: w.userId, name: w.name, rank: w.rank, status: 'awarded' });
  }
  await batch.commit();
  return results;
}

/** Creates the next season of a repeating event (once, even if two admins race). */
async function createNextSeason(event, adminId) {
  const range = nextPeriod(event);
  if (!range) return null;
  const nextId = `${event.seriesId}_s${event.season + 1}`;
  const ref = doc(db, 'leaderboardEvents', nextId);
  if ((await getDoc(ref)).exists()) return nextId;
  await setDoc(ref, {
    name: event.name,
    description: event.description,
    ...msForCreate(cleanMs(event.ms)), // the Bahasa Melayu name and description carry over too
    icon: event.icon,
    type: event.type,
    eligibility: event.eligibility,
    scoring: event.scoring,
    questIds: event.questIds,
    duration: event.duration,
    startAt: Timestamp.fromDate(range[0]),
    endAt: Timestamp.fromDate(range[1]),
    autoRepeat: true,
    season: event.season + 1,
    seriesId: event.seriesId,
    prizeEnabled: event.prizeEnabled,
    prizeTopN: event.prizeTopN,
    prizeKind: event.prizeKind,
    ...(event.prizeBadgeId ? { prizeBadgeId: event.prizeBadgeId } : {}),
    ...(event.prizeRewardId ? { prizeRewardId: event.prizeRewardId } : {}),
    status: 'published',
    finalized: false,
    createdAt: serverTimestamp(),
    createdBy: adminId ?? null,
    createdAutomatically: true,
    updatedAt: serverTimestamp(),
    updatedBy: adminId ?? null,
  });
  await updateDoc(doc(db, 'leaderboardEvents', event.id), { nextEventId: nextId });
  return nextId;
}

/** Recalculates a live (or ended, not yet final) event's standings. */
export async function refreshEvent(event, adminId) {
  const standings = await calculateStandings(event);
  await publishStandings(event, standings, { final: false, adminId });
  return standings;
}

/**
 * Saves an ended event's final results, gives its prizes and starts its next
 * season. Returns null if it isn't ready or another admin is already doing it.
 */
export async function finalizeEvent(eventId, adminId) {
  const ref = doc(db, 'leaderboardEvents', eventId);
  const event = await runTransaction(db, async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists()) return null;
    const e = normalizeEvent({ id: snap.id, ...snap.data() });
    if (e.status !== 'published' || e.finalized || !e.endAt || Date.now() < e.endAt.getTime()) return null;
    const lock = millis(snap.data().finalizingAt);
    if (lock && Date.now() - lock < LOCK_MS) return null;
    tx.update(ref, { finalizingAt: serverTimestamp() });
    return e;
  });
  if (!event) return null;

  try {
    const standings = await calculateStandings(event, { fresh: true });
    const prizes = event.prizeEnabled ? await awardPrizes(event, standings.rows) : null;
    await publishStandings(event, standings, { final: true, adminId, prizes });
    if (event.autoRepeat) await createNextSeason(event, adminId);
    return standings;
  } catch (error) {
    await updateDoc(ref, { finalizingAt: deleteField() }).catch(() => {});
    throw error;
  }
}

/** Ends a live event now (it won't repeat) and saves its final results. */
export async function endEventNow(event, adminId) {
  await updateDoc(doc(db, 'leaderboardEvents', event.id), {
    endAt: Timestamp.fromDate(new Date()),
    autoRepeat: false,
    updatedAt: serverTimestamp(),
    updatedBy: adminId ?? null,
  });
  return finalizeEvent(event.id, adminId);
}

/**
 * Mounted once in the admin layout: keeps live standings fresh and closes
 * events as they end, for as long as the portal is open.
 */
export function useEventAutomation(adminId) {
  useEffect(() => {
    if (!adminId) return undefined;
    let events = [];
    let running = false;
    let stopped = false;
    let timer = null;

    async function tick() {
      if (running || stopped) return;
      running = true;
      try {
        for (const e of events) {
          const now = Date.now();
          const phase = phaseOf(e, now);
          if (phase === 'ended') {
            await finalizeEvent(e.id, adminId).catch((err) => console.warn('[event finalize]', e.id, err.code ?? err));
          } else if (
            phase === 'live' &&
            document.visibilityState === 'visible' &&
            (!e.calculatedAt || now - e.calculatedAt.getTime() > STALE_MS)
          ) {
            await refreshEvent(e, adminId).catch((err) => console.warn('[event refresh]', e.id, err.code ?? err));
          }
        }
      } finally {
        running = false;
      }
    }

    function schedule() {
      clearTimeout(timer);
      if (stopped) return;
      const now = Date.now();
      // Wake up when the next event ends or starts, and at least every 5 minutes.
      let next = now + 5 * 60 * 1000;
      for (const e of events) {
        for (const t of [e.startAt?.getTime(), e.endAt?.getTime()]) {
          if (t && t > now && t < next) next = t + 2000;
        }
      }
      timer = setTimeout(async () => {
        await tick();
        schedule();
      }, next - now);
    }

    const unsubscribe = onSnapshot(
      query(collection(db, 'leaderboardEvents'), where('status', '==', 'published'), where('finalized', '==', false)),
      (snap) => {
        events = snap.docs.map((d) => normalizeEvent({ id: d.id, ...d.data() }));
        tick().then(schedule);
      },
      (error) => console.warn('[event automation]', error.code, error.message),
    );
    const onVisible = () => document.visibilityState === 'visible' && tick();
    document.addEventListener('visibilitychange', onVisible);

    return () => {
      stopped = true;
      clearTimeout(timer);
      unsubscribe();
      document.removeEventListener('visibilitychange', onVisible);
    };
  }, [adminId]);
}
