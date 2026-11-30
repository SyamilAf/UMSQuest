import { useEffect, useState } from 'react';
import { doc, getDoc } from 'firebase/firestore';
import { db } from '../firebase';

const nameCache = new Map();

/** Display names for a few user IDs (cached for the session). */
export function usePlayerNames(userIds) {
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
