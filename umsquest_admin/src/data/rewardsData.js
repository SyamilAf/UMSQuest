import { useEffect, useMemo, useState } from 'react';
import { collection, doc, getDoc } from 'firebase/firestore';
import { db } from '../firebase';
import { useLiveQuery } from './useLive';
import { toDate } from './usersData';
import { msOf } from './translations';

// ---------------------------------------------------------------------------
// Firestore shape: rewards/{id}. Fields the mobile app already reads stay as
// they are (name, description, type, pointsCost, icon, isStudentOnly,
// isActive). New fields from Reward Management:
//   rewardType   'certificate' | 'profile_frame' | 'challenge_access'
//                | 'memory_album' | 'app_theme'
//   status       'draft' | 'active' | 'inactive' (isActive mirrors 'active')
//   displayOrder catalogue position (lowest first)
//   imageThumb + hasImage   reward image (full size in rewardImages/{id})
//   hasAsset + assetThumb + assetMime   the certificate design or frame PNG,
//                full size in rewardAssets/{id} { image, mime, width, height }.
//                With no reward image, assetThumb is shown instead.
//   config       settings for the reward type (see DEFAULT_CONFIG)
//   translations.ms { name, description }   optional Bahasa Melayu (translations.js)
//   createdAt/By, updatedAt/By
//
// userRewards/{userId}_{rewardId} gains pointsSpent: the cost when claimed,
// so a later price change never changes a player's balance.
// ---------------------------------------------------------------------------

export const REWARD_TYPES = [
  {
    key: 'certificate',
    label: 'Certificate',
    icon: '📜',
    legacyIcon: 'certificate',
    blurb: 'Personalised, downloadable',
    action: 'View / Download',
  },
  {
    key: 'profile_frame',
    label: 'Profile Frame',
    icon: '🖼️',
    legacyIcon: 'frame',
    blurb: 'Decorates the profile photo',
    action: 'Equip / Unequip',
  },
  {
    key: 'challenge_access',
    label: 'Challenge Access',
    icon: '🔓',
    legacyIcon: 'access',
    blurb: 'Unlocks extra quests',
    action: 'Open unlocked challenges',
  },
  {
    key: 'memory_album',
    label: 'Memory Album',
    icon: '📔',
    legacyIcon: 'album',
    blurb: 'Keeps quest photos',
    action: 'Open album',
  },
  {
    key: 'app_theme',
    label: 'App Theme',
    icon: '🎨',
    legacyIcon: 'theme',
    blurb: 'New colours for the app',
    action: 'Apply / Switch theme',
  },
];
const TYPE_BY_KEY = Object.fromEntries(REWARD_TYPES.map((t) => [t.key, t]));
const TYPE_BY_LEGACY_ICON = Object.fromEntries(REWARD_TYPES.map((t) => [t.legacyIcon, t.key]));
export const rewardTypeOf = (key) => TYPE_BY_KEY[key] ?? TYPE_BY_KEY.certificate;

export const REWARD_STATUS_LABEL = { active: 'Available', draft: 'Draft', inactive: 'Inactive' };

export const CERT_FONTS = [
  { key: 'serif', label: 'Classic', css: 'Georgia, "Times New Roman", serif' },
  { key: 'sans', label: 'Modern', css: 'Roboto, "Helvetica Neue", Arial, sans-serif' },
];
export const certFontCss = (key) => (CERT_FONTS.find((f) => f.key === key) ?? CERT_FONTS[0]).css;

export const THEME_PRESETS = [
  { name: 'Rainforest', primary: '#127c58', headerStart: '#1f6b52', headerEnd: '#12384a' },
  { name: 'Ocean', primary: '#0e7490', headerStart: '#0e7490', headerEnd: '#1e3a8a' },
  { name: 'Sunset', primary: '#c2410c', headerStart: '#ea580c', headerEnd: '#9d174d' },
  { name: 'Royal', primary: '#6d28d9', headerStart: '#6d28d9', headerEnd: '#1e1b4b' },
  { name: 'Borneo Gold', primary: '#a16207', headerStart: '#b45309', headerEnd: '#422006' },
  { name: 'Midnight', primary: '#2563eb', headerStart: '#1e293b', headerEnd: '#020617' },
];

// Ready-made App Theme rewards the portal offers to add (Rainforest is the
// app's standard look, so it isn't one).
const THEME_BLURBS = {
  Ocean: ['Cool ocean blues across the whole app.', 1000],
  Sunset: ['Warm sunset orange with berry tones.', 1000],
  Royal: ['Deep royal purple for the whole app.', 1200],
  'Borneo Gold': ['Rich golden browns inspired by Borneo.', 1500],
  Midnight: ['A night-sky header with bright blue buttons.', 1500],
};
export const STARTER_THEMES = THEME_PRESETS.filter((p) => THEME_BLURBS[p.name]).map((p) => ({
  id: `reward_theme_${p.name.toLowerCase().replace(/[^a-z]+/g, '_')}`,
  name: `${p.name} Theme`,
  description: THEME_BLURBS[p.name][0],
  rewardType: 'app_theme',
  pointsCost: THEME_BLURBS[p.name][1],
  config: { primary: p.primary, headerStart: p.headerStart, headerEnd: p.headerEnd },
}));

export const ALBUM_CAPACITY = { min: 10, max: 200, default: 50 };

// Positions are fractions of the template (0-1, text centred on the point);
// sizes are fractions of the template width, so the app draws the name in
// exactly the same place at any resolution.
export const DEFAULT_CONFIG = {
  certificate: {
    nameX: 0.5,
    nameY: 0.5,
    nameSize: 0.05,
    nameColor: '#1f2937',
    nameFont: 'serif',
    nameBold: true,
    showDate: true,
    dateX: 0.5,
    dateY: 0.68,
    dateSize: 0.022,
    dateColor: '#374151',
  },
  profile_frame: { photoScale: 0.78 },
  challenge_access: { questIds: [] },
  memory_album: { capacity: ALBUM_CAPACITY.default },
  app_theme: { ...THEME_PRESETS[1] },
};

export const configFor = (type, config) => ({ ...DEFAULT_CONFIG[type], ...(config ?? {}) });

// The five rewards the app was built with (lib/data/campus_rewards.dart),
// with the same document IDs, so existing claims stay attached to them.
export const STARTER_REWARDS = [
  {
    id: 'reward_digital_certificate',
    name: 'Digital Certificate',
    description: 'Download your campus achievement certificate.',
    rewardType: 'certificate',
    pointsCost: 600,
  },
  {
    id: 'reward_profile_frame',
    name: 'Profile Frame',
    description: 'Unlock a decorative frame for your profile picture.',
    rewardType: 'profile_frame',
    pointsCost: 900,
  },
  {
    id: 'reward_access',
    name: 'More Challenge Access',
    description: 'Unlock extra seasonal quests.',
    rewardType: 'challenge_access',
    pointsCost: 400,
  },
  {
    id: 'reward_memory_album',
    name: 'Memory Album',
    description: 'Save your quest photos and memories.',
    rewardType: 'memory_album',
    pointsCost: 1600,
  },
  {
    id: 'reward_custom_theme',
    name: 'Custom App Theme',
    description: 'Apply a new UMSQuest theme.',
    rewardType: 'app_theme',
    pointsCost: 2000,
  },
];

export function normalizeReward(d) {
  const status = ['draft', 'active', 'inactive'].includes(d.status)
    ? d.status
    : d.isActive === false
      ? 'inactive'
      : 'active';
  const rewardType = TYPE_BY_KEY[d.rewardType] ? d.rewardType : TYPE_BY_LEGACY_ICON[d.icon] ?? 'certificate';
  return {
    id: d.id,
    name: d.name || 'Untitled reward',
    description: d.description ?? '',
    rewardType,
    pointsCost: typeof d.pointsCost === 'number' ? d.pointsCost : 0,
    isStudentOnly: d.isStudentOnly === true,
    status,
    displayOrder: typeof d.displayOrder === 'number' ? d.displayOrder : null,
    imageThumb: d.imageThumb ?? null,
    hasImage: d.hasImage === true,
    hasAsset: d.hasAsset === true,
    assetThumb: d.assetThumb ?? null,
    assetMime: d.assetMime ?? 'image/jpeg',
    config: configFor(rewardType, d.config),
    isLegacy: !d.rewardType,
    ms: msOf(d),
    createdAt: toDate(d.createdAt),
    updatedAt: toDate(d.updatedAt),
  };
}

/** Catalogue order: displayOrder, then cost, then name. */
export function sortRewards(list) {
  return [...list].sort((a, b) => {
    const ao = a.displayOrder ?? Number.MAX_SAFE_INTEGER;
    const bo = b.displayOrder ?? Number.MAX_SAFE_INTEGER;
    if (ao !== bo) return ao - bo;
    if (a.pointsCost !== b.pointsCost) return a.pointsCost - b.pointsCost;
    return a.name.localeCompare(b.name);
  });
}

/**
 * What still has to be set up before players can use the reward, or null.
 * Publishing is blocked until this is null.
 */
export function setupIssue(reward) {
  const c = reward.config;
  switch (reward.rewardType) {
    case 'certificate':
      return reward.hasAsset ? null : 'Upload the certificate design.';
    case 'profile_frame':
      return reward.hasAsset ? null : 'Upload the frame image.';
    case 'challenge_access':
      return c.questIds?.length ? null : 'Choose the quests this reward unlocks.';
    case 'memory_album':
      return c.capacity >= ALBUM_CAPACITY.min ? null : 'Set how many photos the album holds.';
    case 'app_theme':
      return isHex(c.primary) && isHex(c.headerStart) && isHex(c.headerEnd) ? null : 'Choose the theme colours.';
    default:
      return null;
  }
}

export const isHex = (v) => typeof v === 'string' && /^#[0-9a-f]{6}$/i.test(v);

// WCAG contrast of white text on a colour, for the theme check.
function luminance(hex) {
  const [r, g, b] = [1, 3, 5].map((i) => {
    const c = parseInt(hex.slice(i, i + 2), 16) / 255;
    return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}
export const contrastWithWhite = (hex) => (isHex(hex) ? 1.05 / (luminance(hex) + 0.05) : 0);

export function useRewardsLive() {
  const live = useLiveQuery(() => collection(db, 'rewards'), []);
  const rewards = useMemo(() => sortRewards(live.docs.map(normalizeReward)), [live.docs]);
  return { rewards, loading: live.loading, error: live.error };
}

export const EMPTY_CLAIM_STATS = { claims: 0, pointsSpent: 0, recent: [] };

/** Live claim statistics per reward from userRewards. */
export function useRewardClaims(rewards) {
  const live = useLiveQuery(() => collection(db, 'userRewards'), []);
  const costById = useMemo(() => Object.fromEntries(rewards.map((r) => [r.id, r.pointsCost])), [rewards]);
  const byReward = useMemo(() => {
    const map = {};
    for (const c of live.docs) {
      if (!c.rewardId) continue;
      const s = (map[c.rewardId] ??= { claims: 0, pointsSpent: 0, recent: [] });
      s.claims += 1;
      s.pointsSpent += typeof c.pointsSpent === 'number' ? c.pointsSpent : costById[c.rewardId] ?? 0;
      s.recent.push({ userId: c.userId, at: toDate(c.claimedAt) });
    }
    for (const s of Object.values(map)) {
      s.recent.sort((a, b) => (b.at?.getTime() ?? 0) - (a.at?.getTime() ?? 0));
      s.recent = s.recent.slice(0, 5);
    }
    return map;
  }, [live.docs, costById]);
  const totalClaims = live.docs.length;
  return { byReward, totalClaims, loading: live.loading, error: live.error };
}

function useDocField(collectionName, id, enabled) {
  const [state, setState] = useState({ data: null, loading: false });
  useEffect(() => {
    if (!id || !enabled) {
      setState({ data: null, loading: false });
      return undefined;
    }
    let cancelled = false;
    setState({ data: null, loading: true });
    getDoc(doc(db, collectionName, id))
      .then((snap) => !cancelled && setState({ data: snap.exists() ? snap.data() : null, loading: false }))
      .catch(() => !cancelled && setState({ data: null, loading: false }));
    return () => {
      cancelled = true;
    };
  }, [collectionName, id, enabled]);
  return state;
}

/** Full-size reward image (rewardImages/{id}). */
export function useRewardImage(id, hasImage) {
  const { data, loading } = useDocField('rewardImages', id, hasImage);
  return { image: data?.image ?? null, loading };
}

/** Certificate template or frame PNG (rewardAssets/{id}). */
export function useRewardAsset(id, hasAsset) {
  const { data, loading } = useDocField('rewardAssets', id, hasAsset);
  return { asset: data, loading };
}

/** data: URL for a stored base64 image with its MIME type. */
export const assetSrc = (base64, mime = 'image/png') =>
  base64 ? (base64.startsWith('data:') ? base64 : `data:${mime};base64,${base64}`) : null;

/** Thumbnail for lists: the reward image, else the certificate/frame. */
export const rewardThumbSrc = (reward) =>
  reward.imageThumb ? assetSrc(reward.imageThumb, 'image/jpeg') : assetSrc(reward.assetThumb, reward.assetMime);
