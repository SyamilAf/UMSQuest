import { useEffect, useState } from 'react';
import { collection, doc, getDocs, onSnapshot, query, where } from 'firebase/firestore';
import { db } from '../firebase';
import { msOf } from './translations';

/*
 * App-wide settings live in three small admin-owned documents:
 *   appConfig/general  - system name, contact, language, time zone
 *   appConfig/status   - maintenance mode (read live by the mobile app)
 *   appConfig/legal    - Terms of Service and Privacy Policy text
 * The player-facing texts have their Bahasa Melayu in translations.ms
 * (see translations.js).
 */

export const DEFAULT_GENERAL = {
  appName: 'UMSQuest',
  tagline: 'Explore the UMS campus, complete quests and earn rewards.',
  organization: 'Universiti Malaysia Sabah',
  supportEmail: '',
  defaultLanguage: 'en',
  timeZone: 'Asia/Kuala_Lumpur',
};

export const DEFAULT_MAINTENANCE = {
  title: 'We’ll be back soon',
  message: 'UMSQuest is temporarily unavailable while we carry out maintenance. Please check back later.',
};

/** The same defaults in Bahasa Melayu, filled in until the first save. */
export const DEFAULT_MAINTENANCE_MS = {
  title: 'Kami akan kembali sebentar lagi',
  message: 'UMSQuest tidak dapat digunakan buat sementara waktu kerana kerja penyelenggaraan. Sila cuba lagi nanti.',
};

export const LANGUAGES = [
  { key: 'en', label: 'English' },
  { key: 'ms', label: 'Bahasa Melayu' },
];

export const TIME_ZONES = [
  { key: 'Asia/Kuala_Lumpur', label: 'Malaysia (Asia/Kuala_Lumpur) · GMT+8' },
  { key: 'Asia/Singapore', label: 'Singapore (Asia/Singapore) · GMT+8' },
  { key: 'Asia/Brunei', label: 'Brunei (Asia/Brunei) · GMT+8' },
  { key: 'Asia/Jakarta', label: 'Indonesia, west (Asia/Jakarta) · GMT+7' },
  { key: 'UTC', label: 'Coordinated Universal Time (UTC)' },
];

export const SETTINGS_SECTIONS = [
  { key: 'general', label: 'General', title: 'General Settings', desc: 'Basic application-wide configuration.' },
  { key: 'maintenance', label: 'System & Maintenance', title: 'System & Maintenance', desc: 'Controls for temporary service interruptions.' },
  { key: 'security', label: 'Security & Access', title: 'Security & Access', desc: 'Protect the admin portal and its configuration.' },
  { key: 'about', label: 'About', title: 'About UMSQuest', desc: 'Information about the application.' },
];

const toDate = (v) => (v?.toDate ? v.toDate() : v instanceof Date ? v : null);

/** One live document from appConfig. */
function useConfigDoc(id) {
  const [state, setState] = useState({ data: null, loading: true, error: null });
  useEffect(
    () =>
      onSnapshot(
        doc(db, 'appConfig', id),
        (snap) => setState({ data: snap.exists() ? snap.data() : null, loading: false, error: null }),
        (error) => {
          console.warn(`[appConfig/${id}]`, error.code, error.message);
          setState({ data: null, loading: false, error });
        },
      ),
    [id],
  );
  return state;
}

export function normalizeGeneral(d) {
  const g = { ...DEFAULT_GENERAL };
  for (const k of Object.keys(DEFAULT_GENERAL)) if (typeof d?.[k] === 'string' && d[k].trim()) g[k] = d[k];
  if (typeof d?.supportEmail === 'string') g.supportEmail = d.supportEmail;
  return { ...g, updatedAt: toDate(d?.updatedAt), updatedBy: d?.updatedBy ?? null };
}

export function useGeneralSettings() {
  const { data, loading, error } = useConfigDoc('general');
  return { general: normalizeGeneral(data), saved: !!data, loading, error };
}

export function normalizeStatus(d) {
  const ms = msOf(d);
  // Before anything was saved, both languages start from the defaults; after
  // that, Malay left empty stays empty (the app then shows the English).
  const saved = !!(d?.maintenanceTitle || d?.maintenanceMessage);
  return {
    on: d?.maintenanceMode === true,
    title: d?.maintenanceTitle || DEFAULT_MAINTENANCE.title,
    message: d?.maintenanceMessage || DEFAULT_MAINTENANCE.message,
    titleMs: ms.maintenanceTitle || (saved ? '' : DEFAULT_MAINTENANCE_MS.title),
    messageMs: ms.maintenanceMessage || (saved ? '' : DEFAULT_MAINTENANCE_MS.message),
    startAt: toDate(d?.maintenanceStartAt),
    endAt: toDate(d?.maintenanceEndAt),
    expectedAt: toDate(d?.maintenanceExpectedAt),
    activatedAt: toDate(d?.activatedAt),
    deactivatedAt: toDate(d?.deactivatedAt),
    updatedAt: toDate(d?.updatedAt),
    updatedBy: d?.updatedBy ?? null,
    updatedByEmail: d?.updatedByEmail ?? null,
  };
}

/**
 * off       - the app is open
 * scheduled - switched on, but the start time hasn't come yet
 * active    - players are locked out right now
 * ended     - switched on with an end time that has passed (the app unlocked itself)
 * Must match AppStatus.isLockedAt in the mobile app and appOpen() in firestore.rules.
 */
export function maintenancePhase(s, now = new Date()) {
  if (!s?.on) return 'off';
  if (s.endAt && now >= s.endAt) return 'ended';
  if (s.startAt && now < s.startAt) return 'scheduled';
  return 'active';
}

export function useAppStatus() {
  const { data, loading, error } = useConfigDoc('status');
  return { status: normalizeStatus(data), loading, error };
}

export function useLegalDocs() {
  const { data, loading, error } = useConfigDoc('legal');
  const ms = msOf(data);
  return {
    legal: {
      terms: data?.termsOfService ?? '',
      privacy: data?.privacyPolicy ?? '',
      termsUpdatedAt: toDate(data?.termsUpdatedAt),
      privacyUpdatedAt: toDate(data?.privacyUpdatedAt),
      // Bahasa Melayu, each with its own "last updated" date
      termsMs: typeof ms.termsOfService === 'string' ? ms.termsOfService : '',
      privacyMs: typeof ms.privacyPolicy === 'string' ? ms.privacyPolicy : '',
      termsMsUpdatedAt: toDate(ms.termsUpdatedAt),
      privacyMsUpdatedAt: toDate(ms.privacyUpdatedAt),
    },
    loading,
    error,
  };
}

/** Accounts with the admin role (read once; there are only a few). */
export function useAdminAccounts() {
  const [state, setState] = useState({ admins: [], loading: true });
  useEffect(() => {
    let cancelled = false;
    getDocs(query(collection(db, 'users'), where('role', '==', 'admin')))
      .then((snap) => {
        if (!cancelled) setState({ admins: snap.docs.map((d) => ({ id: d.id, ...d.data() })), loading: false });
      })
      .catch((err) => {
        console.warn('[admins]', err.code, err.message);
        if (!cancelled) setState({ admins: [], loading: false });
      });
    return () => {
      cancelled = true;
    };
  }, []);
  return state;
}

/** "Mon, 27 Oct 2026, 10:00 PM" in the chosen time zone. */
export function formatInZone(date, timeZone, opts = {}) {
  if (!date) return '';
  try {
    return date.toLocaleString('en-MY', {
      weekday: 'short',
      day: 'numeric',
      month: 'short',
      year: 'numeric',
      hour: 'numeric',
      minute: '2-digit',
      timeZone,
      ...opts,
    });
  } catch {
    return date.toLocaleString('en-MY');
  }
}

export const browserTimeZone = () => {
  try {
    return Intl.DateTimeFormat().resolvedOptions().timeZone || '';
  } catch {
    return '';
  }
};

/** True when two zones show the same clock time right now (e.g. KL and Singapore). */
export function sameClock(a, b, at = new Date()) {
  if (!a || !b) return true;
  try {
    const f = (tz) => at.toLocaleString('en-GB', { timeZone: tz, hour12: false });
    return f(a) === f(b);
  } catch {
    return true;
  }
}
