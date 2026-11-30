import {
  collection,
  deleteDoc,
  deleteField,
  doc,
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
];
const BATCH_SIZE = 200;

/**
 * Permanently deletes a player's data. Safe to run again if it stops halfway.
 *
 * 1. Lock: accountStatus 'deleted' + deletionPending. The app signs the user
 *    out (same watcher as suspension) and the rules block their writes, so
 *    nothing new appears while we clean up. deletionPending keeps the account
 *    visible in the portal until the job finishes.
 * 2. Erase every record that belongs to them; feedback is kept but anonymised.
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
    const snap = await getDocs(query(collection(db, name), where('userId', '==', userId)));
    snap.forEach((d) => operations.push({ kind: 'delete', ref: d.ref }));
  }
  const feedback = await getDocs(query(collection(db, 'feedback'), where('userId', '==', userId)));
  feedback.forEach((d) =>
    operations.push({ kind: 'update', ref: d.ref, data: { userName: 'Deleted user', userDeleted: true } }),
  );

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
