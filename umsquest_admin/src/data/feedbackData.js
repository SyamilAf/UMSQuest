import { useEffect, useMemo, useState } from 'react';
import { collection, doc, onSnapshot } from 'firebase/firestore';
import { db } from '../firebase';
import { useLiveQuery } from './useLive';
import { toDate } from './usersData';

// Player feedback (feedback/{id}), sent from the app's Feedback screen.
// Matches the app's FeedbackSubmission model.

export const FEEDBACK_TYPES = [
  { key: 'general', label: 'General Feedback', short: 'General', icon: '💬', color: '#3b82f6' },
  { key: 'suggestion', label: 'Suggestion', short: 'Suggestion', icon: '💡', color: '#f59e0b' },
  { key: 'bug', label: 'Bug / Technical Issue', short: 'Bug', icon: '🐞', color: '#ef4444' },
  { key: 'quest', label: 'Quest Problem', short: 'Quest', icon: '🎯', color: '#16b97a' },
  { key: 'location', label: 'Location Info', short: 'Location', icon: '📍', color: '#8b5cf6' },
];
const TYPE_BY_KEY = Object.fromEntries(FEEDBACK_TYPES.map((t) => [t.key, t]));
export const feedbackTypeOf = (key) => TYPE_BY_KEY[key] ?? TYPE_BY_KEY.general;

// Stored exactly like this (the app writes 'New').
export const FEEDBACK_STATUSES = [
  { key: 'New', label: 'New', chip: 'chip-danger', hint: 'Not looked at yet' },
  { key: 'Reviewed', label: 'Reviewed', chip: 'chip-student', hint: 'Read by an admin' },
  { key: 'In Progress', label: 'In Progress', chip: 'chip-warn', hint: 'Being worked on' },
  { key: 'Resolved', label: 'Resolved', chip: 'chip-ok', hint: 'Fixed or answered' },
];
const STATUS_BY_KEY = Object.fromEntries(FEEDBACK_STATUSES.map((s) => [s.key, s]));
export const feedbackStatusOf = (key) => STATUS_BY_KEY[key] ?? STATUS_BY_KEY.New;

function normalizeStatus(v) {
  const s = String(v ?? '').toLowerCase().replace(/[_-]/g, ' ').trim();
  if (s === 'reviewed') return 'Reviewed';
  if (s === 'in progress') return 'In Progress';
  if (s === 'resolved' || s === 'closed') return 'Resolved';
  return 'New';
}

/** The first line of the message, for older feedback sent without a title. */
function titleFrom(message) {
  const first = (message ?? '').trim().split(/\n/)[0];
  return first.length > 70 ? `${first.slice(0, 67).trimEnd()}…` : first || 'No message';
}

export function normalizeFeedback(d) {
  const message = typeof d.message === 'string' ? d.message : '';
  const rating = Number(d.rating);
  return {
    id: d.id,
    userId: d.userId ?? null,
    userName: d.userName || 'Unknown player',
    userType: d.userType === 'student' ? 'student' : 'external',
    type: TYPE_BY_KEY[d.type] ? d.type : 'general',
    title: (typeof d.title === 'string' && d.title.trim()) || titleFrom(message),
    hasTitle: typeof d.title === 'string' && d.title.trim().length > 0,
    message,
    rating: rating >= 1 && rating <= 5 ? Math.round(rating) : null,
    status: normalizeStatus(d.status),
    createdAt: toDate(d.createdAt),
    relatedQuestId: d.relatedQuestId ?? null,
    relatedQuestName: d.relatedQuestName ?? null,
    relatedLocationId: d.relatedLocationId ?? null,
    relatedLocationName: d.relatedLocationName ?? null,
    platform: d.platform ?? null,
    statusUpdatedAt: toDate(d.statusUpdatedAt),
    statusHistory: (Array.isArray(d.statusHistory) ? d.statusHistory : [])
      .map((h) => ({ status: normalizeStatus(h.status), at: toDate(h.at), by: h.by ?? null }))
      .sort((a, b) => (a.at?.getTime() ?? 0) - (b.at?.getTime() ?? 0)),
    replies: (Array.isArray(d.replies) ? d.replies : [])
      .map((r) => ({ text: r.text ?? '', at: toDate(r.at), by: r.by ?? null }))
      .sort((a, b) => (a.at?.getTime() ?? 0) - (b.at?.getTime() ?? 0)),
  };
}

/** Every feedback document, newest first, live. */
export function useFeedbackLive() {
  const live = useLiveQuery(() => collection(db, 'feedback'), []);
  const feedback = useMemo(
    () =>
      live.docs.map(normalizeFeedback).sort((a, b) => (b.createdAt?.getTime() ?? 0) - (a.createdAt?.getTime() ?? 0)),
    [live.docs],
  );
  return { feedback, loading: live.loading, error: live.error };
}

/** The private admin note for one feedback item (feedbackNotes/{id}). */
export function useFeedbackNote(id) {
  const [state, setState] = useState({ loading: true, note: '', updatedAt: null });
  useEffect(() => {
    if (!id) return undefined;
    setState({ loading: true, note: '', updatedAt: null });
    return onSnapshot(
      doc(db, 'feedbackNotes', id),
      (snap) => {
        const d = snap.exists() ? snap.data() : null;
        setState({ loading: false, note: d?.note ?? '', updatedAt: toDate(d?.updatedAt) });
      },
      (error) => {
        console.warn('[feedback note]', error.code);
        setState({ loading: false, note: '', updatedAt: null, error });
      },
    );
  }, [id]);
  return state;
}

export function averageRating(list) {
  const rated = list.filter((f) => f.rating != null);
  if (rated.length === 0) return null;
  return rated.reduce((s, f) => s + f.rating, 0) / rated.length;
}
