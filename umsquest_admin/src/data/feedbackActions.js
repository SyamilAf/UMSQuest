import { Timestamp, arrayUnion, collection, doc, serverTimestamp, setDoc, writeBatch } from 'firebase/firestore';
import { db } from '../firebase';

const quote = (s) => (s.length > 60 ? `${s.slice(0, 57).trimEnd()}…` : s);

/**
 * Moves feedback to a new status. notify: also tells the player in the app
 * (a notification that opens their feedback).
 */
export async function setFeedbackStatus(feedback, status, adminId, { notify = false } = {}) {
  const batch = writeBatch(db);
  batch.update(doc(db, 'feedback', feedback.id), {
    status,
    statusUpdatedAt: serverTimestamp(),
    statusUpdatedBy: adminId ?? null,
    statusHistory: arrayUnion({ status, at: Timestamp.now(), by: adminId ?? null }),
  });
  if (notify && feedback.userId) {
    const body =
      status === 'Resolved'
        ? `Your feedback “${quote(feedback.title)}” has been resolved. Thank you for helping improve UMSQuest!`
        : status === 'In Progress'
          ? `We're working on your feedback “${quote(feedback.title)}”.`
          : `Your feedback “${quote(feedback.title)}” has been reviewed.`;
    // Bahasa Melayu for players using the app in Malay (translations.js)
    const bodyMs =
      status === 'Resolved'
        ? `Maklum balas anda “${quote(feedback.title)}” telah diselesaikan. Terima kasih kerana membantu menambah baik UMSQuest!`
        : status === 'In Progress'
          ? `Kami sedang meneliti maklum balas anda “${quote(feedback.title)}”.`
          : `Maklum balas anda “${quote(feedback.title)}” telah disemak.`;
    batch.set(doc(collection(db, 'notifications')), {
      userId: feedback.userId,
      type: 'actionable',
      category: 'feedback_update',
      title: 'Feedback update',
      body,
      translations: { ms: { title: 'Kemas kini maklum balas', body: bodyMs } },
      actionTarget: 'feedback_detail',
      actionId: feedback.id,
      isRead: false,
      createdAt: serverTimestamp(),
    });
  }
  await batch.commit();
}

/** Sends a reply the player can read under My Feedback in the app. */
export async function replyToFeedback(feedback, text, adminId) {
  const batch = writeBatch(db);
  batch.update(doc(db, 'feedback', feedback.id), {
    replies: arrayUnion({ text, at: Timestamp.now(), by: adminId ?? null }),
    lastReplyAt: serverTimestamp(),
  });
  if (feedback.userId) {
    batch.set(doc(collection(db, 'notifications')), {
      userId: feedback.userId,
      type: 'actionable',
      category: 'feedback_update',
      title: 'Reply to your feedback',
      body: `The UMSQuest team replied to “${quote(feedback.title)}”: ${quote(text)}`,
      translations: {
        ms: { title: 'Balasan kepada maklum balas anda', body: `Pasukan UMSQuest telah membalas “${quote(feedback.title)}”: ${quote(text)}` },
      },
      actionTarget: 'feedback_detail',
      actionId: feedback.id,
      isRead: false,
      createdAt: serverTimestamp(),
    });
  }
  await batch.commit();
}

/** Private note, only visible in the admin portal. */
export async function saveFeedbackNote(id, note, adminId) {
  await setDoc(doc(db, 'feedbackNotes', id), { note, updatedAt: serverTimestamp(), updatedBy: adminId ?? null });
}

export async function deleteFeedback(id) {
  const batch = writeBatch(db);
  batch.delete(doc(db, 'feedback', id));
  batch.delete(doc(db, 'feedbackNotes', id));
  await batch.commit();
}
