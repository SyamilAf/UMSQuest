import {
  collection,
  deleteDoc,
  deleteField,
  doc,
  getDoc,
  getDocs,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';
import { db } from '../firebase';

// Every collection where a player's own records are keyed by a userId field.
const PLAYER_COLLECTIONS = [
  'questProgress',
  'userBadges',
  'userRewards',
  'notifications',
  'userBroadcastReads',
  'memoryPhotos',
  'memoryPhotoImages',
  'tourProgress',
];
// Collections added after launch: until their rules are published nobody can
// have written to them, so a blocked read just means there's nothing to delete.
const OPTIONAL_PLAYER_COLLECTIONS = new Set(['tourProgress']);
const BATCH_SIZE = 200;

/**
 * Permanently deletes a player's data. Safe to run again if it stops halfway.
 *
 * 1. Lock: accountStatus 'deleted' + deletionPending. The app signs the user
 *    out (same watcher as suspension) and the rules block their writes, so
 *    nothing new appears while we clean up. deletionPending keeps the account
 *    visible in the portal until the job finishes.
 * 2. Erase every record that belongs to them (profile banner included);
 *    feedback is kept but anonymised, and their name in saved event results
 *    becomes "Deleted player".
 * 3. Replace the profile with a bare marker: no name, email or photo. The app
 *    shows "Account Removed" if the old sign-in is ever used again.
 *
 * The Firebase Auth sign-in itself can only be removed with Firebase's server
 * tools (paid plan), so the portal hands that last click to Firebase Console.
 */
export async function deleteUserAccount(userId, { adminId, onProgress = () => {} }) {
  const userRef = doc(db, 'users', userId);

  onProgress('Signing the user out…');
  await updateDoc(userRef, {
    accountStatus: 'deleted',
    deletionPending: true,
    deletionStartedAt: serverTimestamp(),
    deletedBy: adminId,
  });

  onProgress('Finding their records…');
  const operations = [
    { kind: 'delete', ref: doc(db, 'leaderboardEntries', userId) },
    { kind: 'delete', ref: doc(db, 'students', userId) },
  ];
  for (const name of PLAYER_COLLECTIONS) {
    let snap;
    try {
      snap = await getDocs(query(collection(db, name), where('userId', '==', userId)));
    } catch (err) {
      if (OPTIONAL_PLAYER_COLLECTIONS.has(name) && err?.code === 'permission-denied') continue;
      throw err;
    }
    snap.forEach((d) => operations.push({ kind: 'delete', ref: d.ref }));
  }
  const feedback = await getDocs(query(collection(db, 'feedback'), where('userId', '==', userId)));
  feedback.forEach((d) =>
    operations.push({ kind: 'update', ref: d.ref, data: { userName: 'Deleted user', userDeleted: true } }),
  );
  // Their profile banner lives in its own document, keyed by their id.
  operations.push({ kind: 'delete', ref: doc(db, 'profileBanners', userId) });
  operations.push(...(await eventResultRenames(userId)));

  for (let i = 0; i < operations.length; i += BATCH_SIZE) {
    onProgress(`Deleting records… ${Math.min(i + BATCH_SIZE, operations.length)} of ${operations.length}`);
    const batch = writeBatch(db);
    for (const op of operations.slice(i, i + BATCH_SIZE)) {
      if (op.kind === 'delete') batch.delete(op.ref);
      else batch.update(op.ref, op.data);
    }
    await batch.commit();
  }

  onProgress('Removing profile…');
  // Full overwrite (no merge): every personal field is dropped.
  await setDoc(userRef, {
    accountStatus: 'deleted',
    deletedAt: serverTimestamp(),
    deletedBy: adminId,
  });

  return { recordsRemoved: operations.length };
}

const DELETED_PLAYER = 'Deleted player';

/**
 * Saved event standings (leaderboardEventResults/{eventId}) keep each
 * player's name in their rows and prize list, and the event keeps its
 * leader's name. The rank and score stay so nobody else moves; only the
 * name is replaced. Live events would drop the player at the next
 * recalculation anyway, finished ones are never recalculated.
 */
async function eventResultRenames(userId) {
  const operations = [];
  const rename = (row) => (row?.userId === userId ? { ...row, name: DELETED_PLAYER } : row);
  const results = await getDocs(collection(db, 'leaderboardEventResults'));
  for (const d of results.docs) {
    const data = d.data();
    const rows = Array.isArray(data.rows) ? data.rows : [];
    const prizes = Array.isArray(data.prizes) ? data.prizes : [];
    const named = (list) => list.some((r) => r?.userId === userId && r?.name !== DELETED_PLAYER);
    if (named(rows) || named(prizes)) {
      operations.push({
        kind: 'update',
        ref: d.ref,
        data: { rows: rows.map(rename), ...(prizes.length > 0 ? { prizes: prizes.map(rename) } : {}) },
      });
    }
    if (rows[0]?.userId === userId) {
      // The results document has the event's id. Skip events that were deleted.
      const eventRef = doc(db, 'leaderboardEvents', d.id);
      const event = await getDoc(eventRef);
      if (event.exists() && event.data().leaderName !== DELETED_PLAYER) {
        operations.push({ kind: 'update', ref: eventRef, data: { leaderName: DELETED_PLAYER } });
      }
    }
  }
  return operations;
}

/**
 * Suspends an account. The mobile app watches users/{uid}.accountStatus, so
 * the player is signed out immediately (or at next launch if offline), and
 * Firestore rules block every write from a suspended account.
 * The leaderboard entry is removed so a suspended player isn't ranked.
 */
export async function suspendUser(userId, { reason, adminId }) {
  await updateDoc(doc(db, 'users', userId), {
    accountStatus: 'suspended',
    suspendedAt: serverTimestamp(),
    suspendedBy: adminId,
    suspensionReason: reason?.trim() ? reason.trim() : deleteField(),
  });

  // Separate step: a missing leaderboard entry must not stop the suspension.
  try {
    await deleteDoc(doc(db, 'leaderboardEntries', userId));
  } catch (error) {
    console.warn('[suspend] leaderboard entry not removed', error.code);
  }
}

/**
 * Reactivates an account. The player can sign in again; their leaderboard
 * entry is rebuilt by the app the next time they open the dashboard.
 */
export async function reactivateUser(userId, { adminId }) {
  await updateDoc(doc(db, 'users', userId), {
    accountStatus: 'active',
    reactivatedAt: serverTimestamp(),
    reactivatedBy: adminId,
    suspendedAt: deleteField(),
    suspendedBy: deleteField(),
    suspensionReason: deleteField(),
  });
}

// ---------- Clear inactive guests ----------
const DAY_MS = 24 * 60 * 60 * 1000;
const millisOf = (v) => (v?.toMillis ? v.toMillis() : v instanceof Date ? v.getTime() : null);
function latestMillis(...values) {
  let best = null;
  for (const v of values) {
    const ms = millisOf(v);
    if (ms != null && ms > 0 && (best == null || ms > best)) best = ms;
  }
  return best;
}

/**
 * Guests ("Play as Guest", isGuest) with no activity for `days` days.
 * Activity = the latest of: account started, last sign-in, lastActiveAt (the
 * app writes it once a day while a guest plays), any quest started or
 * completed, any quiz attempt and any reward claimed. A guest with no dates
 * at all is left alone. Registered users (and guests who saved their
 * account) are never included.
 *
 * users: from useUsers(). Returns { inactive: [{ user, lastActive, quests }],
 * unfinished: [user] } where unfinished are guests whose deletion stopped.
 */
export async function findInactiveGuests(users, days) {
  const cutoff = Date.now() - days * DAY_MS;
  const unfinished = users.filter((u) => u.isGuest && u.accountStatus === 'deleted');
  const activity = new Map();
  for (const u of users) {
    if (!u.isGuest || u.accountStatus === 'deleted') continue;
    const last = latestMillis(u.createdAt, u.lastSignInAt, u.lastActiveAt);
    // Only guests whose profile already looks old need their records checked.
    if (last != null && last < cutoff) activity.set(u.id, { user: u, last, quests: 0 });
  }

  const ids = [...activity.keys()];
  for (let i = 0; i < ids.length; i += 30) {
    const chunk = ids.slice(i, i + 30);
    const [progress, rewards] = await Promise.all([
      getDocs(query(collection(db, 'questProgress'), where('userId', 'in', chunk))),
      getDocs(query(collection(db, 'userRewards'), where('userId', 'in', chunk))),
    ]);
    progress.forEach((d) => {
      const p = d.data();
      const a = activity.get(p.userId);
      if (!a) return;
      const ms = latestMillis(
        p.startedAt,
        p.completedAt,
        p.updatedAt,
        ...(Array.isArray(p.completions) ? p.completions.map((c) => c?.completedAt) : []),
        ...(Array.isArray(p.quizAttempts) ? p.quizAttempts.flatMap((t) => [t?.startedAt, t?.finishedAt]) : []),
      );
      if (ms != null && ms > a.last) a.last = ms;
      if (p.isCompleted === true) a.quests += 1;
    });
    rewards.forEach((d) => {
      const r = d.data();
      const a = activity.get(r.userId);
      const ms = latestMillis(r.claimedAt);
      if (a && ms != null && ms > a.last) a.last = ms;
    });
  }

  const inactive = [...activity.values()]
    .filter((a) => a.last < cutoff)
    .map((a) => ({ user: a.user, lastActive: new Date(a.last), quests: a.quests }))
    .sort((x, y) => x.lastActive - y.lastActive);
  return { inactive, unfinished };
}

/**
 * Deletes each guest with deleteUserAccount (the same as Delete account),
 * one after another. A guest that fails stays locked as "Deletion
 * unfinished" and is picked up by the next run.
 */
export async function clearGuests(userIds, { adminId, onProgress = () => {} }) {
  const failed = [];
  let permissionDenied = false;
  for (let i = 0; i < userIds.length; i += 1) {
    onProgress(i, userIds.length);
    try {
      await deleteUserAccount(userIds[i], { adminId });
    } catch (error) {
      console.warn('[clear guests]', userIds[i], error);
      if (error?.code === 'permission-denied') permissionDenied = true;
      failed.push(userIds[i]);
    }
  }
  onProgress(userIds.length, userIds.length);
  return { cleared: userIds.length - failed.length, failed, permissionDenied };
}
