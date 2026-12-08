import { useEffect, useMemo, useState } from 'react';
import { collection, doc, getDoc } from 'firebase/firestore';
import { db } from '../firebase';
import { useLiveQuery } from './useLive';
import { toDate } from './usersData';
import { msOf } from './translations';

// ---------------------------------------------------------------------------
// Firestore shape: badges/{id}. Fields the mobile app already reads stay as
// they are (name, description, category, icon, criteriaType,
// criteriaThreshold, criteriaQuestId, criteriaMode, criteriaAfterHour,
// criteriaBeforeHour, isActive). New fields from Badge Management:
//   status        'draft' | 'active' | 'inactive' (isActive mirrors 'active')
//   rarity        'common' | 'rare' | 'epic' | 'legendary'
//   isStudentOnly only student accounts can earn it
//   isSecret      shown as "???" until earned
//   displayOrder  position in the app's badge grid (lowest first)
//   criteriaCategory    quest category, for 'categoryCount'
//   criteriaLocationId  location, for 'specificLocation'
//   criteriaType 'toursCompleted': criteriaThreshold = finished campus tours
//     (tourProgress records with status 'completed', curated or personal)
//   hasImage + imageThumb (static PNG) + animated; the uploaded file, kept
//     exactly as uploaded (animated GIF/WebP included), is in
//     badgeImages/{id} { image, mime, animated, width, height }
//   createdAt/By, updatedAt/By
// ---------------------------------------------------------------------------

export const BADGE_CATEGORIES = [
  { key: 'exploration', label: 'Exploration', icon: '🧭' },
  { key: 'eco', label: 'Eco', icon: '🌿' },
  { key: 'academic', label: 'Academic', icon: '🎓' },
  { key: 'special', label: 'Special', icon: '✨' },
];
const CATEGORY_BY_KEY = Object.fromEntries(BADGE_CATEGORIES.map((c) => [c.key, c]));
export const badgeCategoryOf = (key) => CATEGORY_BY_KEY[key] ?? CATEGORY_BY_KEY.exploration;

export const RARITIES = [
  { key: 'common', label: 'Common', color: '#94a3b8' },
  { key: 'rare', label: 'Rare', color: '#3b82f6' },
  { key: 'epic', label: 'Epic', color: '#a855f7' },
  { key: 'legendary', label: 'Legendary', color: '#f59e0b' },
];
const RARITY_BY_KEY = Object.fromEntries(RARITIES.map((r) => [r.key, r]));
export const rarityOf = (key) => RARITY_BY_KEY[key] ?? RARITY_BY_KEY.common;

// What each requirement type needs from the form.
//   value: the "requirement value" (a count) and its label
//   quest / location / mode / category / hour: the extra picker it uses
export const CRITERIA_TYPES = [
  { key: 'questCount', label: 'Quests completed', icon: '🎯', value: 'Quests to complete' },
  { key: 'points', label: 'Points earned', icon: '⭐', value: 'Points to earn' },
  { key: 'level', label: 'Level reached', icon: '📈', value: 'Level to reach' },
  { key: 'uniqueLocations', label: 'Unique locations visited', icon: '📍', value: 'Different locations' },
  { key: 'specificLocation', label: 'Visit a specific location', icon: '🏛️', location: true },
  { key: 'specificQuest', label: 'Complete a specific quest', icon: '🏁', quest: true },
  { key: 'modeCount', label: 'Quests of a type', icon: '🧩', value: 'Quests to complete', mode: true },
  { key: 'categoryCount', label: 'Quests in a category', icon: '🗂️', value: 'Quests to complete', category: true },
  { key: 'streak', label: 'Day streak', icon: '🔥', value: 'Days in a row' },
  { key: 'timeOfDay', label: 'Time of day', icon: '🌙', hour: true },
  { key: 'badgeCount', label: 'Badges collected', icon: '🏅', value: 'Other badges to earn' },
  {
    key: 'toursCompleted',
    label: 'Tours completed',
    icon: '🗺️',
    value: 'Tours to finish',
    hint: 'Counts every campus tour a player finishes: a curated tour or their own personal tour (tourProgress with status “completed”).',
  },
  { key: 'eventPrize', label: 'Leaderboard prize', icon: '🏆', award: true },
];
const CRITERIA_BY_KEY = Object.fromEntries(CRITERIA_TYPES.map((c) => [c.key, c]));
export const criteriaOf = (key) => CRITERIA_BY_KEY[key] ?? CRITERIA_BY_KEY.questCount;

export const QUEST_MODE_LABEL = { gps: 'GPS Check-in', photo: 'Photo Challenge', explore: 'Exploration', quiz: 'Quiz' };

// The app's original icons, for badges made before Badge Management.
export const LEGACY_ICON_EMOJI = {
  book: '📖',
  leaf: '🍃',
  beach: '🏖️',
  library: '📚',
  compass: '🧭',
  sunrise: '🌅',
  moon: '🌙',
  camera: '📷',
  trophy: '🏆',
};

const MODE_NOUN = { gps: 'GPS check-in', photo: 'photo challenge', explore: 'exploration quest', quiz: 'quiz' };

const hourLabel = (h) => {
  if (h == null) return '';
  const hour = ((h + 11) % 12) + 1;
  return `${hour}${h < 12 ? 'am' : 'pm'}`;
};

/**
 * The requirement in plain words, as players see it.
 * lookups: { questName(id), locationName(id), questCategoryLabel(key) }
 */
export function requirementText(b, lookups = {}) {
  const n = b.criteriaThreshold;
  const plural = (word) => `${n} ${word}${n === 1 ? '' : 's'}`;
  switch (b.criteriaType) {
    case 'questCount':
      return `Complete ${plural('quest')}`;
    case 'points':
      return `Earn ${n.toLocaleString('en-MY')} points`;
    case 'level':
      return `Reach level ${n}`;
    case 'uniqueLocations':
      return `Visit ${n} different location${n === 1 ? '' : 's'}`;
    case 'specificLocation':
      return `Complete a quest at ${lookups.locationName?.(b.criteriaLocationId) ?? 'a chosen location'}`;
    case 'specificQuest':
      return `Complete "${lookups.questName?.(b.criteriaQuestId) ?? 'a chosen quest'}"`;
    case 'modeCount': {
      const label = MODE_NOUN[b.criteriaMode] ?? 'quest';
      return `Complete ${n} ${n === 1 ? label : label === 'quiz' ? 'quizzes' : `${label}s`}`;
    }
    case 'categoryCount':
      return `Complete ${plural(`${lookups.questCategoryLabel?.(b.criteriaCategory) ?? 'category'} quest`)}`;
    case 'streak':
      return `Complete a quest ${n} day${n === 1 ? '' : 's'} in a row`;
    case 'timeOfDay':
      if (b.criteriaBeforeHour != null) return `Complete a quest before ${hourLabel(b.criteriaBeforeHour)}`;
      if (b.criteriaAfterHour != null) return `Complete a quest after ${hourLabel(b.criteriaAfterHour)}`;
      return 'Complete a quest at a special time';
    case 'badgeCount':
      return `Earn ${plural('other badge')}`;
    case 'toursCompleted':
      return `Finish ${plural('campus tour')}`;
    case 'eventPrize':
      return 'Finish at the top of a seasonal leaderboard';
    default:
      return '';
  }
}

export function normalizeBadge(d) {
  const status = ['draft', 'active', 'inactive'].includes(d.status)
    ? d.status
    : d.isActive === false
      ? 'inactive'
      : 'active';
  return {
    id: d.id,
    name: d.name || 'Untitled badge',
    description: d.description ?? '',
    category: CATEGORY_BY_KEY[d.category] ? d.category : 'exploration',
    icon: d.icon ?? 'trophy',
    rarity: RARITY_BY_KEY[d.rarity] ? d.rarity : 'common',
    criteriaType: CRITERIA_BY_KEY[d.criteriaType] ? d.criteriaType : 'questCount',
    criteriaThreshold: typeof d.criteriaThreshold === 'number' ? d.criteriaThreshold : 0,
    criteriaQuestId: d.criteriaQuestId ?? null,
    criteriaLocationId: d.criteriaLocationId ?? null,
    criteriaMode: d.criteriaMode ?? null,
    criteriaCategory: d.criteriaCategory ?? null,
    criteriaAfterHour: typeof d.criteriaAfterHour === 'number' ? d.criteriaAfterHour : null,
    criteriaBeforeHour: typeof d.criteriaBeforeHour === 'number' ? d.criteriaBeforeHour : null,
    isStudentOnly: d.isStudentOnly === true,
    isSecret: d.isSecret === true,
    status,
    displayOrder: typeof d.displayOrder === 'number' ? d.displayOrder : null,
    hasImage: d.hasImage === true,
    imageThumb: d.imageThumb ?? null,
    ms: msOf(d),
    animated: d.animated === true,
    isLegacy: !d.status,
    createdAt: toDate(d.createdAt),
    updatedAt: toDate(d.updatedAt),
  };
}

export function sortBadges(list) {
  return [...list].sort((a, b) => {
    const ao = a.displayOrder ?? Number.MAX_SAFE_INTEGER;
    const bo = b.displayOrder ?? Number.MAX_SAFE_INTEGER;
    if (ao !== bo) return ao - bo;
    return a.name.localeCompare(b.name);
  });
}

/**
 * Problems that stop players from earning the badge (shown as "Needs
 * attention"), or null. quests/locations: current lists, to catch removed ones.
 */
export function badgeIssue(b, { questIds, locationIds } = {}) {
  const c = criteriaOf(b.criteriaType);
  if (c.value && !(b.criteriaThreshold >= 1)) return 'Set the requirement value.';
  if (c.quest) {
    if (!b.criteriaQuestId) return 'Choose the quest.';
    if (questIds && !questIds.has(b.criteriaQuestId)) return 'Its quest no longer exists. Choose another one.';
  }
  if (c.location) {
    if (!b.criteriaLocationId) return 'Choose the location.';
    if (locationIds && !locationIds.has(b.criteriaLocationId)) return 'Its location no longer exists. Choose another one.';
  }
  if (c.mode && !b.criteriaMode) return 'Choose the quest type.';
  if (c.category && !b.criteriaCategory) return 'Choose the quest category.';
  if (c.hour && b.criteriaAfterHour == null && b.criteriaBeforeHour == null) return 'Choose the time.';
  return null;
}

export const badgeThumbSrc = (b) => (b.imageThumb ? `data:image/png;base64,${b.imageThumb}` : null);
export const badgeImageSrc = (image) => (image ? `data:${image.mime ?? 'image/png'};base64,${image.image}` : null);

export function useBadgesLive() {
  const live = useLiveQuery(() => collection(db, 'badges'), []);
  const badges = useMemo(() => sortBadges(live.docs.map(normalizeBadge)), [live.docs]);
  return { badges, loading: live.loading, error: live.error };
}

export const EMPTY_EARN_STATS = { earned: 0, recent: [] };

/** Live "who earned it" statistics from userBadges. */
export function useBadgeEarners() {
  const live = useLiveQuery(() => collection(db, 'userBadges'), []);
  const byBadge = useMemo(() => {
    const map = {};
    for (const e of live.docs) {
      if (!e.badgeId) continue;
      const s = (map[e.badgeId] ??= { earned: 0, recent: [] });
      s.earned += 1;
      s.recent.push({ userId: e.userId, at: toDate(e.earnedAt) });
    }
    for (const s of Object.values(map)) {
      s.recent.sort((a, b) => (b.at?.getTime() ?? 0) - (a.at?.getTime() ?? 0));
      s.recent = s.recent.slice(0, 5);
    }
    return map;
  }, [live.docs]);
  const players = useMemo(() => new Set(live.docs.map((e) => e.userId)).size, [live.docs]);
  return { byBadge, total: live.docs.length, players, loading: live.loading, error: live.error };
}

/** The uploaded badge file (badgeImages/{id}), animated ones included. */
export function useBadgeImage(id, hasImage) {
  const [state, setState] = useState({ image: null, loading: false });
  useEffect(() => {
    if (!id || !hasImage) {
      setState({ image: null, loading: false });
      return undefined;
    }
    let cancelled = false;
    setState({ image: null, loading: true });
    getDoc(doc(db, 'badgeImages', id))
      .then((snap) => !cancelled && setState({ image: snap.exists() ? snap.data() : null, loading: false }))
      .catch(() => !cancelled && setState({ image: null, loading: false }));
    return () => {
      cancelled = true;
    };
  }, [id, hasImage]);
  return state;
}

// The badges the app was built with (lib/data/campus_badges.dart), with the
// same document IDs so players keep the ones they've earned.
export const STARTER_BADGES = [
  { id: 'badge_first_explorer', name: 'First Explorer', description: 'Complete your first quest.', category: 'exploration', icon: 'book', criteriaType: 'questCount', criteriaThreshold: 1 },
  { id: 'badge_eco_campus', name: 'EcoCampus', description: 'Complete an exploration-style quest.', category: 'eco', icon: 'leaf', criteriaType: 'modeCount', criteriaMode: 'explore', criteriaThreshold: 1 },
  { id: 'badge_beach_lover', name: 'Beach Lover', description: 'Complete the Beach Explorer quest.', category: 'exploration', icon: 'beach', criteriaType: 'specificQuest', criteriaQuestId: 'quest_beach_explorer' },
  { id: 'badge_scholar', name: 'Scholar', description: 'Visit the library.', category: 'academic', icon: 'library', criteriaType: 'specificQuest', criteriaQuestId: 'quest_library_scholar' },
  { id: 'badge_trail_master', name: 'Trail Master', description: 'Complete eco trail.', category: 'eco', icon: 'compass', criteriaType: 'specificQuest', criteriaQuestId: 'quest_eco_trail_challenge' },
  { id: 'badge_sunrise_chaser', name: 'Sunrise Chaser', description: 'Complete sunrise quest.', category: 'special', icon: 'sunrise', criteriaType: 'timeOfDay', criteriaBeforeHour: 7 },
  { id: 'badge_night_owl', name: 'Night Owl', description: 'Quest after 9PM.', category: 'special', icon: 'moon', criteriaType: 'timeOfDay', criteriaAfterHour: 21 },
  { id: 'badge_photo_pro', name: 'Photo Pro', description: 'Upload 20 photos.', category: 'special', icon: 'camera', criteriaType: 'modeCount', criteriaMode: 'photo', criteriaThreshold: 20 },
  { id: 'badge_ums_legend', name: 'UMS Legend', description: 'Reach Level 20.', category: 'special', icon: 'trophy', criteriaType: 'level', criteriaThreshold: 20 },
];
