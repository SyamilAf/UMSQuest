import { useMemo } from 'react';
import { useLocations } from './locationsData';
import { QUEST_CATEGORIES, useQuestsLive } from './questsData';
import { badgeIssue, requirementText } from './badgesData';

/** Quest/location names for requirement sentences, and issue checks. */
export function useBadgeLookups() {
  const { quests, loading: questsLoading } = useQuestsLive();
  const { locations, loading: locationsLoading } = useLocations();
  return useMemo(() => {
    const questById = Object.fromEntries(quests.map((q) => [q.id, q]));
    const locationById = Object.fromEntries(locations.map((l) => [l.id, l]));
    const categoryLabel = Object.fromEntries(QUEST_CATEGORIES.map((c) => [c.key, c.label]));
    const loading = questsLoading || locationsLoading;
    const lookups = {
      questName: (id) => questById[id]?.name,
      locationName: (id) => locationById[id]?.name,
      questCategoryLabel: (key) => categoryLabel[key],
    };
    const sets = loading ? {} : { questIds: new Set(quests.map((q) => q.id)), locationIds: new Set(locations.map((l) => l.id)) };
    return {
      quests,
      locations,
      loading,
      requirement: (badge) => requirementText(badge, lookups),
      issue: (badge) => badgeIssue(badge, sets),
    };
  }, [quests, locations, questsLoading, locationsLoading]);
}
