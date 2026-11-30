import { useCallback, useMemo } from 'react';
import { useEventsLive } from './leaderboardEvents';
import { useLocations } from './locationsData';
import { useQuestsLive } from './questsData';
import { useRewardsLive } from './rewardsData';

/** Quests, locations, rewards and seasonal leaderboards a notification can open. */
export function useNotificationTargets() {
  const { quests } = useQuestsLive();
  const { locations } = useLocations();
  const { rewards } = useRewardsLive();
  const { events } = useEventsLive();

  const lists = useMemo(
    () => ({
      quest: quests.map((q) => ({ id: q.id, name: q.name, status: q.status, note: q.status === 'active' ? '' : q.status })),
      location: locations.map((l) => ({ id: l.id, name: l.name, status: l.status, note: l.status === 'active' ? '' : l.status })),
      reward: rewards.map((r) => ({ id: r.id, name: r.name, status: r.status, note: r.status === 'active' ? '' : r.status })),
      event: events.map((e) => ({
        id: e.id,
        name: e.season > 1 ? `${e.name} · Season ${e.season}` : e.name,
        status: e.status,
        note: e.status === 'draft' ? 'draft' : '',
      })),
    }),
    [quests, locations, rewards, events],
  );

  const nameOf = useCallback(
    (kind, id) => (kind && id ? lists[kind]?.find((x) => x.id === id)?.name ?? null : null),
    [lists],
  );

  return { lists, nameOf, quests, locations, rewards, events };
}
