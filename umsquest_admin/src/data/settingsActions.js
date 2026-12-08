import { deleteField, doc, serverTimestamp, setDoc } from 'firebase/firestore';
import { EmailAuthProvider, reauthenticateWithCredential, sendPasswordResetEmail, updatePassword } from 'firebase/auth';
import { auth, db } from '../firebase';

const by = (admin) => ({ updatedAt: serverTimestamp(), updatedBy: admin?.uid ?? null, updatedByEmail: admin?.email ?? null });

export async function saveGeneralSettings(fields, admin) {
  await setDoc(
    doc(db, 'appConfig', 'general'),
    {
      appName: fields.appName.trim(),
      tagline: fields.tagline.trim(),
      organization: fields.organization.trim(),
      supportEmail: fields.supportEmail.trim(),
      defaultLanguage: fields.defaultLanguage,
      timeZone: fields.timeZone,
      ...by(admin),
    },
    { merge: true },
  );
}

/**
 * Malay keys inside translations.ms for a merge write: empty text removes
 * its key, and all empty removes translations.ms. Other keys stay as they are.
 */
function msMerge(fields) {
  const entries = Object.entries(fields).map(([k, v]) => [k, typeof v === 'string' ? v.trim() : v]);
  if (entries.every(([, v]) => !v)) return { translations: { ms: deleteField() } };
  return { translations: { ms: Object.fromEntries(entries.map(([k, v]) => [k, v || deleteField()])) } };
}

/**
 * Writes the maintenance document the mobile app listens to.
 * `on` true + no startAt = players are locked out immediately.
 * maintenanceMessage keeps its old name so older app versions still show it.
 * titleMs / messageMs: the Bahasa Melayu (empty = the app shows the English).
 */
export async function saveMaintenance({ on, title, message, titleMs = '', messageMs = '', startAt, endAt, expectedAt, wasOn }, admin) {
  const data = {
    maintenanceMode: on,
    maintenanceTitle: title.trim(),
    maintenanceMessage: message.trim(),
    ...msMerge({ maintenanceTitle: titleMs, maintenanceMessage: messageMs }),
    maintenanceStartAt: startAt ?? null,
    maintenanceEndAt: endAt ?? null,
    maintenanceExpectedAt: endAt ? null : expectedAt ?? null,
    ...by(admin),
  };
  if (on && !wasOn) data.activatedAt = serverTimestamp();
  if (!on && wasOn) data.deactivatedAt = serverTimestamp();
  await setDoc(doc(db, 'appConfig', 'status'), data, { merge: true });
}

export async function turnOffMaintenance(admin) {
  await setDoc(doc(db, 'appConfig', 'status'), { maintenanceMode: false, deactivatedAt: serverTimestamp(), ...by(admin) }, { merge: true });
}

/**
 * Saves the Terms or the Privacy Policy. en / ms: the new text in that
 * language, or undefined to leave it as it is. Each language has its own
 * "last updated" date, set only when that language's text changes:
 *   English: termsOfService + termsUpdatedAt (the fields the app reads today)
 *   Malay:   translations.ms.termsOfService + translations.ms.termsUpdatedAt
 * (privacyPolicy / privacyUpdatedAt the same way). Removing the Malay text
 * removes its date too; the other document's Malay is never touched.
 */
export async function saveLegalDoc(kind, { en, ms }, admin) {
  const field = kind === 'terms' ? 'termsOfService' : 'privacyPolicy';
  const dateField = `${kind}UpdatedAt`;
  const data = { ...by(admin) };
  if (typeof en === 'string') {
    data[field] = en.trim();
    data[dateField] = serverTimestamp();
  }
  if (typeof ms === 'string') {
    const t = ms.trim();
    data.translations = { ms: { [field]: t || deleteField(), [dateField]: t ? serverTimestamp() : deleteField() } };
  }
  await setDoc(doc(db, 'appConfig', 'legal'), data, { merge: true });
}

/** Firebase needs a recent sign-in before a password change, so confirm the current one first. */
export async function changeAdminPassword(currentPassword, newPassword) {
  const user = auth.currentUser;
  if (!user?.email) throw Object.assign(new Error('Not signed in'), { code: 'auth/no-current-user' });
  await reauthenticateWithCredential(user, EmailAuthProvider.credential(user.email, currentPassword));
  await updatePassword(user, newPassword);
}

export async function sendAdminResetEmail() {
  const email = auth.currentUser?.email;
  if (!email) throw Object.assign(new Error('Not signed in'), { code: 'auth/no-current-user' });
  await sendPasswordResetEmail(auth, email);
  return email;
}

export function passwordErrorText(err) {
  switch (err?.code) {
    case 'auth/wrong-password':
    case 'auth/invalid-credential':
    case 'auth/invalid-login-credentials':
      return 'Your current password is incorrect.';
    case 'auth/too-many-requests':
      return 'Too many attempts. Wait a few minutes, then try again.';
    case 'auth/weak-password':
      return 'Firebase rejected this password as too weak. Choose a longer one.';
    case 'auth/network-request-failed':
      return 'No connection. Check your internet and try again.';
    case 'auth/requires-recent-login':
      return 'For your security, sign out and sign in again, then retry.';
    default:
      return 'Could not change the password. Try again.';
  }
}
