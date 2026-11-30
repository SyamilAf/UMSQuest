import { useEffect, useState } from 'react';
import { getCountFromServer, onSnapshot } from 'firebase/firestore';

/**
 * Live Firestore query: re-renders whenever matching documents change.
 * Use for small collections (quests, rewards, badges...) and limited
 * "latest N" queries; never for whole large collections.
 */
export function useLiveQuery(buildQuery, deps = []) {
  const [state, setState] = useState({ docs: [], loading: true, error: null });

  useEffect(() => {
    const q = buildQuery();
    if (!q) return undefined;
    return onSnapshot(
      q,
      (snap) =>
        setState({
          docs: snap.docs.map((d) => ({ id: d.id, ...d.data() })),
          loading: false,
          error: null,
        }),
      (error) => {
        console.warn('[live query]', error.code, error.message);
        setState({ docs: [], loading: false, error });
      },
    );
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, deps);

  return state;
}

/**
 * Server-side count (cheap: about 1 read per 1,000 documents), refreshed on
 * an interval and whenever the tab regains focus. Used for big collections
 * like users and reward claims, where streaming every document would be wasteful.
 */
export function useServerCount(buildQuery, deps = [], refreshMs = 60_000) {
  const [state, setState] = useState({ count: null, error: null });

  useEffect(() => {
    let cancelled = false;
    const q = buildQuery();
    if (!q) return undefined;

    async function load() {
      try {
        const snap = await getCountFromServer(q);
        if (!cancelled) setState({ count: snap.data().count, error: null });
      } catch (error) {
        console.warn('[count]', error.code, error.message);
        if (!cancelled) setState((s) => ({ ...s, error }));
      }
    }

    load();
    const timer = setInterval(load, refreshMs);
    const onFocus = () => load();
    window.addEventListener('focus', onFocus);
    return () => {
      cancelled = true;
      clearInterval(timer);
      window.removeEventListener('focus', onFocus);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, deps);

  return state;
}
