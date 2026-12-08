import { useEffect, useRef, useState } from 'react';
import { useLocation, useNavigate, useParams, useSearchParams } from 'react-router-dom';
import { useAuth } from '../auth/AuthContext';
import { NotifPhaseChip, PhonePreview, audienceSize } from '../components/NotificationBits';
import { BmRef, LangSwitch, PREVIEW_MS_NOTE, PreviewLang } from '../components/LangBits';
import { cleanMs, text } from '../data/translations';
import { saveAnnouncement } from '../data/notificationActions';
import {
  ACTIONS,
  AUDIENCES,
  NOTIF_CATEGORIES,
  actionOf,
  imageSrc,
  phaseOf,
  useAnnouncementImage,
  useAnnouncementsLive,
} from '../data/notificationsData';
import { toDateTimeInput, parseDateTimeInput } from '../data/leaderboardEvents';
import { useNotificationTargets } from '../data/useNotificationTargets';
import { useUsers } from '../data/usersData';
import { compressCoverImage } from '../utils/image';
import { maintenancePhase, useAppStatus, useGeneralSettings } from '../data/settingsData';
import { shortDateTime } from '../components/SettingsBits';

const TITLE_MAX = 60;
const BODY_MAX = 500;
const HOUR = 60 * 60 * 1000;

const EMPTY = {
  title: '',
  body: '',
  category: 'announcement',
  audience: 'all',
  actionTarget: '',
  actionId: '',
  actionLabel: '',
  pinned: false,
  mode: 'now',
  publishAt: '',
  hasEnd: false,
  expireAt: '',
  // Bahasa Melayu (optional; empty = the app shows the English)
  ms: { title: '', body: '', actionLabel: '' },
};

const msTexts = (title = '', body = '') => ({ title: title.slice(0, TITLE_MAX), body, actionLabel: '' });
const whenMs = (d, timeZone) => {
  try {
    return d.toLocaleString('ms-MY', { weekday: 'short', day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit', timeZone });
  } catch {
    return d.toLocaleString('ms-MY');
  }
};

const firstSentence = (text) => {
  const t = (text ?? '').trim();
  const m = /^(.{20,160}?[.!?])(\s|$)/.exec(t);
  return (m ? m[1] : t.slice(0, 160)).trim();
};
const nextHour = () => {
  const d = new Date(Date.now() + HOUR);
  d.setMinutes(0, 0, 0);
  return d;
};

function validate(v, { publishing, scheduling, existingPhase }) {
  const e = {};
  if (!v.title.trim()) e.title = 'Give it a short title.';
  else if (v.title.trim().length > TITLE_MAX) e.title = `Keep it under ${TITLE_MAX} characters.`;
  if (!v.body.trim()) e.body = 'Write the message players will read.';
  else if (v.body.trim().length > BODY_MAX) e.body = `Keep it under ${BODY_MAX} characters.`;
  const action = actionOf(v.actionTarget);
  if (action.item && !v.actionId) e.action = `Choose the ${action.item === 'event' ? 'leaderboard' : action.item} it opens.`;
  if (v.actionLabel.trim().length > 24) e.action = 'Keep the button text under 24 characters.';
  if (v.ms.title.trim().length > TITLE_MAX) e.titleMs = `Keep it under ${TITLE_MAX} characters.`;
  if (v.ms.body.trim().length > BODY_MAX) e.bodyMs = `Keep it under ${BODY_MAX} characters.`;
  if (v.actionTarget && v.ms.actionLabel.trim().length > 24) e.actionMs = 'Keep the button text under 24 characters.';
  const start = v.mode === 'schedule' ? parseDateTimeInput(v.publishAt) : null;
  if (v.mode === 'schedule') {
    if (!start) e.publishAt = 'Choose when it goes out.';
    else if (scheduling && start.getTime() < Date.now() - 60 * 1000 && existingPhase !== 'live') e.publishAt = 'This time has already passed.';
  }
  if (v.hasEnd) {
    const end = parseDateTimeInput(v.expireAt);
    if (!end) e.expireAt = 'Choose when it stops showing.';
    else if (end <= (start ?? new Date())) e.expireAt = 'The end must be after it starts.';
    else if (publishing && end.getTime() <= Date.now()) e.expireAt = 'The end has already passed.';
  }
  return e;
}

export default function NotificationFormPage() {
  const { notifId } = useParams();
  const isNew = !notifId;
  const [params] = useSearchParams();
  const navigate = useNavigate();
  const routerLocation = useLocation();
  const { user: admin } = useAuth();
  const { announcements, loading } = useAnnouncementsLive();
  const targets = useNotificationTargets();
  const { users } = useUsers();
  const existing = isNew ? null : announcements.find((n) => n.id === notifId);
  const existingBanner = useAnnouncementImage(existing?.id, existing?.hasImage);
  const { status: appStatus, loading: statusLoading } = useAppStatus();
  const { general } = useGeneralSettings();

  const [values, setValues] = useState(EMPTY);
  const [ready, setReady] = useState(false);
  const [image, setImage] = useState(undefined); // undefined = unchanged, null = removed, {full, thumb}
  const [imageBusy, setImageBusy] = useState(false);
  const [imageError, setImageError] = useState('');
  const [errors, setErrors] = useState({});
  const [saving, setSaving] = useState('');
  const [saveError, setSaveError] = useState('');
  const [lang, setLang] = useState('en');
  const [previewLang, setPreviewLang] = useState('en');
  const bm = lang === 'ms';
  const fileRef = useRef(null);

  // Prefill: editing, or "Announce" from a quest, location, reward, leaderboard
  // or a scheduled maintenance (Settings).
  const from = ['quest', 'location', 'reward', 'event', 'maintenance'].find((k) => params.get(k));
  const listsReady = targets.quests.length + targets.locations.length + targets.rewards.length + targets.events.length > 0;
  useEffect(() => {
    if (ready) return;
    if (!isNew) {
      if (loading) return;
      if (existing) {
        setValues({
          title: existing.title,
          body: existing.body,
          category: existing.category,
          audience: existing.audience,
          actionTarget: existing.actionTarget ?? '',
          actionId: existing.actionId ?? '',
          actionLabel: existing.actionLabel ?? '',
          pinned: existing.pinned,
          mode: existing.status === 'published' || !existing.publishAt ? 'now' : 'schedule',
          publishAt: toDateTimeInput(existing.publishAt),
          hasEnd: !!existing.expireAt,
          expireAt: toDateTimeInput(existing.expireAt),
          ms: { title: text(existing.ms.title), body: text(existing.ms.body), actionLabel: text(existing.ms.actionLabel) },
        });
        if (phaseOf(existing) === 'scheduled') setValues((v) => ({ ...v, mode: 'schedule' }));
      }
      setReady(true);
      return;
    }
    if (from === 'maintenance') {
      if (statusLoading) return;
      if (maintenancePhase(appStatus) === 'scheduled') {
        const when = (d) => shortDateTime(d, general.timeZone);
        const { endAt, expectedAt } = appStatus;
        setValues({
          ...EMPTY,
          category: 'system_update',
          title: 'Scheduled maintenance',
          body:
            `${general.appName} will be unavailable from ${when(appStatus.startAt)}${endAt ? ` until ${when(endAt)}` : ''} while we carry out maintenance.` +
            (!endAt && expectedAt ? ` We expect to be back by ${when(expectedAt)}.` : ''),
          ms: msTexts(
            'Penyelenggaraan berjadual',
            `${general.appName} tidak dapat digunakan ${endAt ? `dari ${whenMs(appStatus.startAt, general.timeZone)} hingga ${whenMs(endAt, general.timeZone)}` : `mulai ${whenMs(appStatus.startAt, general.timeZone)}`} kerana kerja penyelenggaraan.` +
              (!endAt && expectedAt ? ` Kami jangka akan kembali menjelang ${whenMs(expectedAt, general.timeZone)}.` : ''),
          ),
          pinned: true,
          // Players can't open the app once it starts, so stop showing it then.
          hasEnd: true,
          expireAt: toDateTimeInput(appStatus.startAt),
        });
      }
      setReady(true);
      return;
    }
    if (from && !listsReady) return;
    if (from) {
      const id = params.get(from);
      const q = targets.quests.find((x) => x.id === id);
      const l = targets.locations.find((x) => x.id === id);
      const r = targets.rewards.find((x) => x.id === id);
      const ev = targets.events.find((x) => x.id === id);
      // The Malay is filled in too when the item has a Malay name.
      const nm = (x) => text(x?.ms?.name);
      const preset = {
        quest: q && {
          category: 'quest_available',
          actionTarget: 'quest_detail',
          title: `New quest: ${q.name}`.slice(0, TITLE_MAX),
          body: firstSentence(q.description) || `${q.name} is now open. Complete it to earn ${q.points} points!`,
          audience: q.isStudentOnly ? 'student' : 'all',
          ms: nm(q)
            ? msTexts(`Misi baharu: ${nm(q)}`, firstSentence(q.ms.description) || `${nm(q)} kini dibuka. Selesaikannya untuk mendapat ${q.points} mata!`)
            : EMPTY.ms,
        },
        location: l && {
          category: 'location_added',
          actionTarget: 'location_detail',
          title: `New place to explore: ${l.name}`.slice(0, TITLE_MAX),
          body: firstSentence(l.description) || `${l.name} has been added to the campus map.`,
          ms: nm(l) ? msTexts(`Tempat baharu untuk diterokai: ${nm(l)}`, firstSentence(l.ms.description) || `${nm(l)} telah ditambah ke peta kampus.`) : EMPTY.ms,
        },
        reward: r && {
          category: 'reward_available',
          actionTarget: 'reward_detail',
          title: `New reward: ${r.name}`.slice(0, TITLE_MAX),
          body: firstSentence(r.description) || `Claim ${r.name} for ${r.pointsCost} points.`,
          audience: r.isStudentOnly ? 'student' : 'all',
          ms: nm(r) ? msTexts(`Ganjaran baharu: ${nm(r)}`, firstSentence(r.ms.description) || `Tebus ${nm(r)} dengan ${r.pointsCost} mata.`) : EMPTY.ms,
        },
        event: ev && {
          category: 'special_event',
          actionTarget: 'leaderboard_event',
          title: `${ev.name} is on!`.slice(0, TITLE_MAX),
          body: ev.description || 'A new seasonal leaderboard has started. Everyone starts from zero, so jump in!',
          audience: ev.eligibility === 'all' ? 'all' : ev.eligibility,
          hasEnd: !!ev.endAt,
          expireAt: toDateTimeInput(ev.endAt),
          ms: nm(ev)
            ? msTexts(
                `${nm(ev)} sudah bermula!`,
                text(ev.ms.description) || 'Carta kedudukan bermusim baharu telah bermula. Semua orang bermula dari kosong, jadi sertailah sekarang!',
              )
            : EMPTY.ms,
        },
      }[from];
      if (preset) setValues({ ...EMPTY, ...preset, actionId: id });
    }
    setReady(true);
  }, [ready, isNew, loading, existing, from, listsReady, params, targets, statusLoading, appStatus, general]);

  const set = (key) => (value) => {
    setValues((v) => ({ ...v, [key]: value }));
    setErrors((e) => ({ ...e, [key]: undefined, ...(key.startsWith('action') ? { action: undefined } : {}) }));
  };
  const setMs = (key) => (value) => {
    setValues((v) => ({ ...v, ms: { ...v.ms, [key]: value } }));
    setErrors((e) => ({ ...e, [key === 'actionLabel' ? 'actionMs' : `${key}Ms`]: undefined }));
  };

  async function pickImage(file) {
    if (!file) return;
    setImageBusy(true);
    setImageError('');
    try {
      const { full, thumb } = await compressCoverImage(file);
      setImage({ full, thumb });
    } catch (err) {
      setImageError(err.message || 'This image could not be used.');
    } finally {
      setImageBusy(false);
      if (fileRef.current) fileRef.current.value = '';
    }
  }

  if (!isNew && !existing && !loading) {
    return (
      <div className="form-page">
        <button type="button" className="back-link" onClick={() => navigate('/notifications?tab=manage')}>
          ← Notifications
        </button>
        <section className="panel">
          <p className="empty">This notification could not be found.</p>
        </section>
      </div>
    );
  }

  const phase = existing ? phaseOf(existing) : 'draft';
  const isDraft = isNew || existing?.status === 'draft';
  const action = actionOf(values.actionTarget);
  const itemList = action.item ? targets.lists[action.item] : [];
  const bannerSrc = image === null ? null : image ? imageSrc(image.full) : existingBanner ?? imageSrc(existing?.imageThumb);
  const reach = audienceSize(values.audience, users);
  const startDate = values.mode === 'schedule' ? parseDateTimeInput(values.publishAt) : null;
  const previewMs = previewLang === 'ms';
  const previewN = {
    ...values,
    publishAt: startDate,
    ...(previewMs
      ? {
          title: text(values.ms.title) || values.title,
          body: text(values.ms.body) || values.body,
          actionLabel: text(values.ms.actionLabel) || values.actionLabel,
        }
      : {}),
  };
  const bmToDo = ['title', 'body'].filter((f) => text(values[f]) && !text(values.ms[f])).length;

  const handleCancel = () => navigate(existing ? `/notifications/${existing.id}` : '/notifications?tab=manage');

  async function handleSave(kind) {
    // kind: 'draft' | 'publish' | 'save'
    const publishing = kind === 'publish';
    const errs = validate(values, { publishing, scheduling: values.mode === 'schedule' && (publishing || kind === 'save'), existingPhase: phase });
    if (imageError) errs.image = imageError;
    setErrors(errs);
    if (Object.values(errs).some(Boolean)) {
      // Show the language with the problem (English first)
      if (errs.title || errs.body) setLang('en');
      else if (errs.titleMs || errs.bodyMs || errs.actionMs) setLang('ms');
      setSaveError('Check the highlighted fields.');
      return;
    }
    setSaveError('');
    setSaving(kind);

    const scheduled = values.mode === 'schedule' ? parseDateTimeInput(values.publishAt) : null;
    let publishAt = scheduled;
    if (!scheduled && (publishing || (kind === 'save' && existing?.status !== 'draft'))) {
      // Publish now, or keep a live one's original send time.
      publishAt = kind === 'save' && existing?.publishAt && existing.publishAt <= new Date() ? existing.publishAt : new Date();
    }

    try {
      const id = await saveAnnouncement({
        id: existing?.id,
        fields: {
          title: values.title.trim(),
          body: values.body.trim(),
          category: values.category,
          audience: values.audience,
          actionTarget: values.actionTarget,
          actionId: action.item ? values.actionId : null,
          actionLabel: values.actionTarget ? values.actionLabel.trim() : '',
          pinned: values.pinned,
          publishAt,
          expireAt: values.hasEnd ? parseDateTimeInput(values.expireAt) : null,
        },
        ms: cleanMs({ title: values.ms.title, body: values.ms.body, actionLabel: values.actionTarget ? values.ms.actionLabel : '' }),
        status: kind === 'draft' ? 'draft' : kind === 'publish' ? 'published' : undefined,
        image,
        adminId: admin?.uid,
      });
      const toast =
        kind === 'draft'
          ? 'Saved as a draft'
          : kind === 'publish'
            ? scheduled
              ? 'Scheduled. It goes out automatically.'
              : 'Published. Players can see it now.'
            : 'Changes saved';
      navigate(`/notifications/${id}`, { state: { toast } });
    } catch (err) {
      console.warn('[save notification]', err);
      setSaveError(err.code === 'permission-denied' ? 'Not allowed. Publish the latest Firestore rules first.' : 'Could not save. Try again.');
      setSaving('');
    }
  }

  return (
    <div className="form-page">
      <div className="form-page-head">
        <button type="button" className="back-link" onClick={handleCancel}>
          ← Notifications
        </button>
        <div className="form-page-title">
          <h2>{isNew ? 'Create Notification' : `Edit ${existing?.title ?? ''}`}</h2>
          {existing && <NotifPhaseChip phase={phase} />}
        </div>
        <LangSwitch lang={lang} onChange={setLang} missing={bmToDo} />
      </div>

      {routerLocation.search && from && ready && (
        <div className="history-note">
          <strong>Filled in for you</strong>
          <span>Check the wording, then publish to let players know.</span>
        </div>
      )}

      {!ready ? (
        <section className="panel">
          <p className="empty">Loading…</p>
        </section>
      ) : (
        <div className="form-grid">
          <div className="form-side">
            <section className="panel form-card">
              <h3 className="form-card-title">Content</h3>
              {bm ? (
                <>
                  <label className="form-field">
                    <span>Notification Title</span>
                    <BmRef text={values.title} />
                    <input value={values.ms.title} maxLength={TITLE_MAX + 10} placeholder="cth. Selamat datang ke UMSQuest" onChange={(e) => setMs('title')(e.target.value)} />
                    {errors.titleMs ? (
                      <small className="field-error">{errors.titleMs}</small>
                    ) : (
                      <small className="form-hint inline">
                        {values.ms.title.trim().length}/{TITLE_MAX}
                      </small>
                    )}
                  </label>
                  <label className="form-field">
                    <span>Message</span>
                    <BmRef text={values.body} />
                    <textarea rows={5} value={values.ms.body} placeholder="Perkara yang perlu pemain tahu" onChange={(e) => setMs('body')(e.target.value)} />
                    {errors.bodyMs ? (
                      <small className="field-error">{errors.bodyMs}</small>
                    ) : (
                      <small className="form-hint inline">
                        {values.ms.body.trim().length}/{BODY_MAX}
                      </small>
                    )}
                  </label>
                </>
              ) : (
                <>
                  <label className="form-field">
                    <span>
                      Notification Title <em>*</em>
                    </span>
                    <input value={values.title} maxLength={TITLE_MAX + 10} placeholder="e.g. Welcome to UMSQuest" onChange={(e) => set('title')(e.target.value)} />
                    {errors.title ? (
                      <small className="field-error">{errors.title}</small>
                    ) : (
                      <small className="form-hint inline">
                        {values.title.trim().length}/{TITLE_MAX}
                      </small>
                    )}
                  </label>
                  <label className="form-field">
                    <span>
                      Message <em>*</em>
                    </span>
                    <textarea rows={5} value={values.body} placeholder="What players should know" onChange={(e) => set('body')(e.target.value)} />
                    {errors.body ? (
                      <small className="field-error">{errors.body}</small>
                    ) : (
                      <small className="form-hint inline">
                        {values.body.trim().length}/{BODY_MAX} · The inbox shows the first two lines; the rest when tapped.
                      </small>
                    )}
                  </label>
                </>
              )}
              <div className="form-field">
                <span>Category</span>
                <div className="criteria-tiles">
                  {NOTIF_CATEGORIES.map((c) => (
                    <button
                      key={c.key}
                      type="button"
                      className={`criteria-tile ${values.category === c.key ? 'on' : ''}`}
                      aria-pressed={values.category === c.key}
                      onClick={() => set('category')(c.key)}
                    >
                      <span aria-hidden>{c.icon}</span>
                      {c.label}
                    </button>
                  ))}
                </div>
              </div>
            </section>

            <section className="panel form-card">
              <h3 className="form-card-title">
                Image or banner <span className="form-card-count">Optional</span>
              </h3>
              {bannerSrc ? (
                <div className="nt-banner-edit">
                  <img src={bannerSrc} alt="" />
                  <div>
                    <button type="button" className="btn btn-ghost" onClick={() => fileRef.current?.click()} disabled={imageBusy}>
                      Replace
                    </button>
                    <button type="button" className="btn btn-ghost-danger" onClick={() => setImage(null)}>
                      Remove
                    </button>
                  </div>
                </div>
              ) : (
                <button type="button" className="nt-upload" onClick={() => fileRef.current?.click()} disabled={imageBusy}>
                  <span aria-hidden>🖼️</span>
                  <strong>{imageBusy ? 'Preparing image…' : 'Add a banner image'}</strong>
                  <small>Wide images work best (about 2:1). JPG, PNG or WebP.</small>
                </button>
              )}
              <input ref={fileRef} type="file" accept="image/*" hidden onChange={(e) => pickImage(e.target.files?.[0])} />
              {imageError && <small className="field-error">{imageError}</small>}
            </section>

            <section className="panel form-card">
              <h3 className="form-card-title">
                Action <span className="form-card-count">Optional</span>
              </h3>
              <label className="form-field">
                <span>When tapped, open</span>
                <select
                  className="select full"
                  value={values.actionTarget}
                  onChange={(e) => {
                    set('actionTarget')(e.target.value);
                    setValues((v) => ({ ...v, actionId: '' }));
                  }}
                >
                  {ACTIONS.map((a) => (
                    <option key={a.key} value={a.key}>
                      {a.label}
                    </option>
                  ))}
                </select>
              </label>
              {action.item && (
                <label className="form-field">
                  <span>{action.label.replace(/^A /, '').replace(/^a /, '').replace(/^\w/, (c) => c.toUpperCase())}</span>
                  <select className="select full" value={values.actionId} onChange={(e) => set('actionId')(e.target.value)}>
                    <option value="">Choose…</option>
                    {itemList.map((x) => (
                      <option key={x.id} value={x.id}>
                        {x.name}
                        {x.note ? ` (${x.note})` : ''}
                      </option>
                    ))}
                  </select>
                  {itemList.find((x) => x.id === values.actionId)?.note && (
                    <small className="field-warn">Players can’t open it until it’s published.</small>
                  )}
                </label>
              )}
              {values.actionTarget &&
                (bm ? (
                  <label className="form-field">
                    <span>Button text</span>
                    <BmRef text={values.actionLabel} empty={`Empty: the app’s own button label (“${action.button}” in English)`} />
                    <input value={values.ms.actionLabel} placeholder="cth. Lihat sekarang" maxLength={30} onChange={(e) => setMs('actionLabel')(e.target.value)} />
                    <small className="form-hint inline">Leave empty to use the English text, or the app’s own label when that’s empty too.</small>
                  </label>
                ) : (
                  <label className="form-field">
                    <span>Button text</span>
                    <input value={values.actionLabel} placeholder={action.button} maxLength={30} onChange={(e) => set('actionLabel')(e.target.value)} />
                    <small className="form-hint inline">Leave empty to use “{action.button}”.</small>
                  </label>
                ))}
              {errors.action && <small className="field-error">{errors.action}</small>}
              {bm && errors.actionMs && <small className="field-error">{errors.actionMs}</small>}
            </section>
          </div>

          <div className="form-side">
            <section className="panel form-card">
              <h3 className="form-card-title">Audience</h3>
              <div className="segmented full">
                {AUDIENCES.map((a) => (
                  <button key={a.key} type="button" className={values.audience === a.key ? 'on' : ''} onClick={() => set('audience')(a.key)}>
                    {a.label}
                  </button>
                ))}
              </div>
              <small className="form-hint inline">Reaches {reach.toLocaleString('en-MY')} active {reach === 1 ? 'player' : 'players'} right now.</small>
            </section>

            <section className="panel form-card">
              <h3 className="form-card-title">Publishing</h3>
              <div className="lb-options" role="radiogroup">
                <label className={`lb-option ${values.mode === 'now' ? 'on' : ''}`}>
                  <input type="radio" name="mode" checked={values.mode === 'now'} onChange={() => set('mode')('now')} />
                  <span>
                    <strong>{existing && phase === 'live' ? 'Keep it published' : 'Publish now'}</strong>
                    <small>Appears in the inbox straight away</small>
                  </span>
                </label>
                <label className={`lb-option ${values.mode === 'schedule' ? 'on' : ''}`}>
                  <input
                    type="radio"
                    name="mode"
                    checked={values.mode === 'schedule'}
                    onChange={() => {
                      set('mode')('schedule');
                      if (!values.publishAt) setValues((v) => ({ ...v, mode: 'schedule', publishAt: toDateTimeInput(nextHour()) }));
                    }}
                  />
                  <span>
                    <strong>Schedule</strong>
                    <small>Goes out automatically at a set time</small>
                  </span>
                </label>
              </div>
              {values.mode === 'schedule' && (
                <label className="form-field">
                  <span>Start date</span>
                  <input type="datetime-local" value={values.publishAt} onChange={(e) => set('publishAt')(e.target.value)} />
                  {errors.publishAt && <small className="field-error">{errors.publishAt}</small>}
                </label>
              )}
              <label className="toggle-field">
                <input type="checkbox" checked={values.hasEnd} onChange={(e) => set('hasEnd')(e.target.checked)} />
                <span>
                  <strong>End date</strong>
                  <small>Hide it from the inbox after a date, e.g. when an event is over</small>
                </span>
              </label>
              {values.hasEnd && (
                <label className="form-field">
                  <span>Stop showing on</span>
                  <input type="datetime-local" value={values.expireAt} onChange={(e) => set('expireAt')(e.target.value)} />
                  {errors.expireAt && <small className="field-error">{errors.expireAt}</small>}
                </label>
              )}
              <label className="toggle-field">
                <input type="checkbox" checked={values.pinned} onChange={(e) => set('pinned')(e.target.checked)} />
                <span>
                  <strong>Pin to the top</strong>
                  <small>Stays above newer notifications while it’s showing</small>
                </span>
              </label>
            </section>

            <section className="panel form-card nt-live-preview">
              <h3 className="form-card-title">Preview</h3>
              <PreviewLang lang={previewLang} onChange={setPreviewLang} light />
              <PhonePreview n={previewN} bannerSrc={bannerSrc} targetName={action.item ? targets.nameOf(action.item, values.actionId, previewLang) : null} />
              {previewMs && <p className="form-hint nt-preview-ms">{PREVIEW_MS_NOTE}</p>}
            </section>
          </div>
        </div>
      )}

      <div className="form-footer">
        {saveError && <span className="form-footer-error">{saveError}</span>}
        <button type="button" className="btn btn-ghost" onClick={handleCancel} disabled={!!saving}>
          Cancel
        </button>
        <span className="form-footer-spacer" />
        {isDraft ? (
          <>
            <button type="button" className="btn btn-ghost" onClick={() => handleSave('draft')} disabled={!!saving || imageBusy || !ready}>
              {saving === 'draft' ? 'Saving…' : 'Save Draft'}
            </button>
            <button type="button" className="btn btn-primary" onClick={() => handleSave('publish')} disabled={!!saving || imageBusy || !ready}>
              {saving === 'publish' ? 'Saving…' : values.mode === 'schedule' ? 'Schedule' : 'Publish Now'}
            </button>
          </>
        ) : (
          <button type="button" className="btn btn-primary" onClick={() => handleSave('save')} disabled={!!saving || imageBusy || !ready}>
            {saving ? 'Saving…' : 'Save changes'}
          </button>
        )}
      </div>
    </div>
  );
}
