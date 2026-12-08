import { useCallback, useMemo } from 'react';
import { useEventsLive } from './leaderboardEvents';
import { useLocations } from './locationsData';
import { useQuestsLive } from './questsData';
import { useRewardsLive } from './rewardsData';
import { text } from './translations';

/**
 * Quests, locations, rewards and seasonal leaderboards a notification can open.
 * nameMs: the Bahasa Melayu name ('' when there is none).
 */
export function useNotificationTargets() {
  const { quests } = useQuestsLive();
  const { locations } = useLocations();
  const { rewards } = useRewardsLive();
  const { events } = useEventsLive();

  const lists = useMemo(
    () => ({
      quest: quests.map((q) => ({ id: q.id, name: q.name, nameMs: text(q.ms?.name), status: q.status, note: q.status === 'active' ? '' : q.status })),
      location: locations.map((l) => ({ id: l.id, name: l.name, nameMs: text(l.ms?.name), status: l.status, note: l.status === 'active' ? '' : l.status })),
      reward: rewards.map((r) => ({ id: r.id, name: r.name, nameMs: text(r.ms?.name), status: r.status, note: r.status === 'active' ? '' : r.status })),
      event: events.map((e) => ({
        id: e.id,
        name: e.season > 1 ? `${e.name} · Season ${e.season}` : e.name,
        nameMs: text(e.ms?.name) ? (e.season > 1 ? `${text(e.ms.name)} · Musim ${e.season}` : text(e.ms.name)) : '',
        status: e.status,
        note: e.status === 'draft' ? 'draft' : '',
      })),
    }),
    [quests, locations, rewards, events],
  );

  // lang 'ms': the Malay name where there is one
  const nameOf = useCallback(
    (kind, id, lang = 'en') => {
      const item = kind && id ? lists[kind]?.find((x) => x.id === id) : null;
      if (!item) return null;
      return (lang === 'ms' && item.nameMs) || item.name;
    },
    [lists],
  );

  return { lists, nameOf, quests, locations, rewards, events };
}
