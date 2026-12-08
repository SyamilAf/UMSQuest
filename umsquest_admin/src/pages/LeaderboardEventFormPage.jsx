import { useEffect, useMemo, useState } from 'react';
import { Link, useNavigate, useParams, useSearchParams } from 'react-router-dom';
import { Timestamp } from 'firebase/firestore';
import { useAuth } from '../auth/AuthContext';
import { BadgeArt } from '../components/BadgeBits';
import { EventIcon, PhaseChip, QuestMultiPicker } from '../components/LeaderboardBits';
import { RewardThumb } from '../components/RewardBits';
import { saveEvent } from '../data/leaderboardEventActions';
import { BmRef, LangSwitch } from '../components/LangBits';
import { cleanMs, text } from '../data/translations';
import {
  DURATIONS,
  ELIGIBILITY,
  EVENT_ICONS,
  EVENT_TYPES,
  PRIZE_TOP,
  SCORING,
  eligibilityOf,
  lengthText,
  mondayOf,
  monthRange,
  parseDateInput,
  parseDateTimeInput,
  phaseOf,
  rangeText,
  scoringOf,
  toDateInput,
  toDateTimeInput,
  toMonthInput,
  useEventsLive,
  weekRange,
} from '../data/leaderboardEvents';
import { useBadgesLive } from '../data/badgesData';
import { useQuestsLive } from '../data/questsData';
import { rewardTypeOf, useRewardsLive } from '../data/rewardsData';

const NAME_MAX = 60;
const DESCRIPTION_MAX = 200;
const DAY = 24 * 60 * 60 * 1000;

function nextMonday(now = new Date()) {
  const m = mondayOf(now);
  return new Date(m.getFullYear(), m.getMonth(), m.getDate() + 7);
}
function nextMonth(now = new Date()) {
  return new Date(now.getFullYear(), now.getMonth() + 1, 1);
}
function tomorrow(now = new Date()) {
  return new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1);
}

function defaultDates(now = new Date()) {
  const t = tomorrow(now);
  return {
    weekStart: toDateInput(nextMonday(now)),
    month: toMonthInput(nextMonth(now)),
    customStart: toDateTimeInput(t),
    customEnd: toDateTimeInput(new Date(t.getTime() + 7 * DAY)),
  };
}

const EMPTY = {
  name: '',
  description: '',
  icon: '🏆',
  type: 'seasonal',
  eligibility: 'all',
  scoring: 'points',
  questIds: [],
  duration: 'monthly',
  autoRepeat: false,
  prizeEnabled: false,
  prizeTopN: 3,
  prizeKind: 'badge',
  prizeBadgeId: '',
  prizeRewardId: '',
  ms: { name: '', description: '' }, // Bahasa Melayu
};

/** The event's start and end from the form. */
function rangeFrom(v) {
  if (v.duration === 'weekly') {
    const s = parseDateInput(v.weekStart);
    return s ? weekRange(s) : [null, null];
  }
  if (v.duration === 'monthly') return monthRange(v.month);
  return [parseDateTimeInput(v.customStart), parseDateTimeInput(v.customEnd)];
}

function valuesFrom(e, { copy = false } = {}) {
  const dates = defaultDates();
  const v = {
    name: e.name,
    description: e.description,
    // "Run again" keeps the Malay too.
    ms: { name: text(e.ms?.name), description: text(e.ms?.description) },
    icon: e.icon,
    type: e.type,
    eligibility: e.eligibility,
    scoring: e.scoring,
    questIds: e.questIds,
    duration: e.duration,
    autoRepeat: e.autoRepeat,
    prizeEnabled: e.prizeEnabled,
    prizeTopN: e.prizeTopN,
    prizeKind: e.prizeKind,
    prizeBadgeId: e.prizeBadgeId ?? '',
    prizeRewardId: e.prizeRewardId ?? '',
    ...dates,
  };
  if (copy) {
    // "Run again": same setup, the next dates.
    if (e.duration === 'custom' && e.startAt && e.endAt) {
      const start = tomorrow();
      v.customStart = toDateTimeInput(start);
      v.customEnd = toDateTimeInput(new Date(start.getTime() + (e.endAt - e.startAt)));
    }
    return v;
  }
  if (e.duration === 'weekly') v.weekStart = toDateInput(e.startAt);
  else if (e.duration === 'monthly') v.month = toMonthInput(e.startAt);
  else {
    v.customStart = toDateTimeInput(e.startAt);
    v.customEnd = toDateTimeInput(e.endAt);
  }
  return v;
}

function validate(v, { publishing, locks, now, start, end }) {
  const e = {};
  if (!v.name.trim()) e.name = 'Give the leaderboard a name.';
  else if (v.name.trim().length > NAME_MAX) e.name = `Keep it under ${NAME_MAX} characters.`;
  if (v.description.trim().length > DESCRIPTION_MAX) e.description = `Keep it under ${DESCRIPTION_MAX} characters.`;
  if (!locks.setup && v.scoring === 'challenges' && v.questIds.length === 0) e.questIds = 'Choose at least one challenge.';

  if (!start || !end) e.dates = 'Choose the dates.';
  else if (end <= start) e.dates = 'The end must be after the start.';
  else if (end - start < 60 * 60 * 1000) e.dates = 'Make it at least 1 hour long.';
  else if (end - start > 366 * DAY) e.dates = 'Make it at most a year long.';
  else if ((publishing || locks.started) && !locks.ended && end.getTime() <= now) e.dates = 'The end has already passed.';

  if (v.prizeEnabled && !locks.ended) {
    if (v.prizeKind === 'badge' && !v.prizeBadgeId) e.prize = 'Choose the badge to give.';
    if (v.prizeKind === 'reward' && !v.prizeRewardId) e.prize = 'Choose the reward to give.';
  }
  return e;
}

function OptionList({ options, value, onChange, disabled, name }) {
  return (
    <div className="lb-options" role="radiogroup">
      {options.map((o) => (
        <label key={o.key} className={`lb-option ${value === o.key ? 'on' : ''} ${disabled ? 'disabled' : ''}`}>
          <input type="radio" name={name} checked={value === o.key} disabled={disabled} onChange={() => onChange(o.key)} />
          <span>
            <strong>{o.label}</strong>
            {o.blurb && <small>{o.blurb}</small>}
          </span>
        </label>
      ))}
    </div>
  );
}

export default function LeaderboardEventFormPage() {
  const { eventId } = useParams();
  const [params] = useSearchParams();
  const fromId = params.get('from');
  const isNew = !eventId;
  const navigate = useNavigate();
  const { user: admin } = useAuth();
  const { events, loading } = useEventsLive();
  const { quests } = useQuestsLive();
  const { badges } = useBadgesLive();
  const { rewards } = useRewardsLive();

  const existing = isNew ? null : events.find((e) => e.id === eventId);
  const source = isNew && fromId ? events.find((e) => e.id === fromId) : null;

  const [values, setValues] = useState(() => ({ ...EMPTY, ...defaultDates() }));
  const [ready, setReady] = useState(isNew && !fromId);
  const [errors, setErrors] = useState({});
  const [saving, setSaving] = useState('');
  const [saveError, setSaveError] = useState('');
  const [lang, setLang] = useState('en');
  const bm = lang === 'ms';

  useEffect(() => {
    if (ready || loading) return;
    if (existing) setValues(valuesFrom(existing));
    else if (source) setValues(valuesFrom(source, { copy: true }));
    setReady(true);
  }, [ready, loading, existing, source]);

  const now = Date.now();
  const phase = existing ? phaseOf(existing, now) : 'draft';
  const locks = {
    started: ['live', 'ended', 'finished'].includes(phase),
    ended: ['ended', 'finished'].includes(phase),
    // Who can join and how scores work can't change once players are competing.
    setup: ['live', 'ended', 'finished'].includes(phase),
  };
  const [start, end] = rangeFrom(values);

  const set = (key) => (value) => {
    setValues((v) => ({ ...v, [key]: value }));
    setErrors((e) => ({ ...e, [key]: undefined, ...(key.startsWith('prize') ? { prize: undefined } : {}) }));
  };
  const setMs = (key) => (value) => setValues((v) => ({ ...v, ms: { ...v.ms, [key]: value } }));
  const bmToDo = ['name', 'description'].filter((f) => text(values[f]) && !text(values.ms[f])).length;
  const setDate = (key) => (value) => {
    setValues((v) => ({ ...v, [key]: value }));
    setErrors((e) => ({ ...e, dates: undefined }));
  };

  const prizeBadges = useMemo(
    () =>
      badges
        .filter((b) => b.status !== 'draft' || b.id === values.prizeBadgeId)
        .sort((a, b) => Number(b.criteriaType === 'eventPrize') - Number(a.criteriaType === 'eventPrize') || a.name.localeCompare(b.name)),
    [badges, values.prizeBadgeId],
  );
  const prizeRewards = useMemo(
    () => rewards.filter((r) => r.status !== 'draft' || r.id === values.prizeRewardId),
    [rewards, values.prizeRewardId],
  );
  const chosenBadge = badges.find((b) => b.id === values.prizeBadgeId) ?? null;
  const chosenReward = rewards.find((r) => r.id === values.prizeRewardId) ?? null;

  const prizeWarning = (() => {
    if (!values.prizeEnabled) return null;
    const item = values.prizeKind === 'badge' ? chosenBadge : chosenReward;
    if (!item) return null;
    if (item.isStudentOnly && values.eligibility !== 'student') return 'This prize is for students only, but external users can win this leaderboard.';
    if (values.prizeKind === 'badge' && item.criteriaType !== 'eventPrize')
      return 'Players can also earn this badge by meeting its requirement. Badges set to “Leaderboard prize” are only given by leaderboards.';
    if (item.status === 'inactive') return 'This prize is inactive. Winners still receive it.';
    return null;
  })();

  if (!isNew && !existing) {
    return (
      <div className="form-page">
        <Link to="/leaderboard?board=events" className="back-link">
          ← Seasonal leaderboards
        </Link>
        <section className="panel">
          <p className="empty">{loading ? 'Loading…' : 'This leaderboard could not be found.'}</p>
        </section>
      </div>
    );
  }

  const handleCancel = () => navigate(existing ? `/leaderboard/events/${existing.id}` : '/leaderboard?board=events');

  async function handleSave(mode) {
    const publishing = mode === 'published';
    const errs = validate(values, { publishing, locks, now: Date.now(), start, end });
    setErrors(errs);
    if (Object.values(errs).some(Boolean)) {
      setLang('en'); // the errors are on the English fields
      setSaveError('Check the highlighted fields.');
      return;
    }
    setSaveError('');
    setSaving(mode);

    const v = values;
    const repeatable = v.type === 'seasonal' && v.duration !== 'custom';
    const basics = { name: v.name.trim(), description: v.description.trim(), icon: v.icon };
    const prize = {
      prizeEnabled: v.prizeEnabled,
      prizeTopN: Number(v.prizeTopN),
      prizeKind: v.prizeKind,
      prizeBadgeId: v.prizeEnabled && v.prizeKind === 'badge' ? v.prizeBadgeId : null,
      prizeRewardId: v.prizeEnabled && v.prizeKind === 'reward' ? v.prizeRewardId : null,
    };
    let fields;
    if (locks.ended) {
      fields = basics;
    } else if (locks.started) {
      fields = {
        ...basics,
        ...prize,
        autoRepeat: repeatable && v.autoRepeat,
        ...(v.duration === 'custom' ? { endAt: Timestamp.fromDate(end) } : {}),
      };
    } else {
      fields = {
        ...basics,
        ...prize,
        type: v.type,
        eligibility: v.eligibility,
        scoring: v.scoring,
        questIds: v.scoring === 'challenges' ? v.questIds : [],
        duration: v.duration,
        startAt: Timestamp.fromDate(start),
        endAt: Timestamp.fromDate(end),
        autoRepeat: repeatable && v.autoRepeat,
      };
    }

    try {
      const status = mode === 'save' ? undefined : mode;
      const id = await saveEvent({ id: existing?.id, fields, ms: cleanMs(values.ms), status, adminId: admin?.uid });
      navigate(`/leaderboard/events/${id}`, {
        state: { toast: publishing ? 'Published. Players can see it in the app.' : mode === 'draft' ? 'Saved as a draft' : 'Changes saved' },
      });
    } catch (err) {
      console.warn('[save event]', err);
      setSaveError(
        err.code === 'permission-denied' ? 'Not allowed. Publish the latest Firestore rules first.' : 'Could not save. Try again.',
      );
      setSaving('');
    }
  }

  const scoring = scoringOf(values.scoring);
  const repeatable = values.type === 'seasonal' && values.duration !== 'custom';
  const startsInPast = !locks.started && start && start.getTime() < now;
  const summary = [
    start && end && `Runs ${rangeText(start, end)} (${lengthText(start, end)}).`,
    `${eligibilityOf(values.eligibility).label === 'All Users' ? 'All users' : eligibilityOf(values.eligibility).short} can take part.`,
    values.scoring === 'points'
      ? 'Ranked by points earned from quests completed during the event.'
      : values.scoring === 'quests'
        ? 'Ranked by the number of quests completed during the event (repeats count).'
        : `Ranked by points from ${values.questIds.length || 'the'} selected ${values.questIds.length === 1 ? 'challenge' : 'challenges'} only.`,
    'Everyone starts at zero. Permanent points and the General and Student leaderboards are not affected.',
    'Ties go to whoever reached the score first.',
    values.prizeEnabled &&
      (values.prizeKind === 'badge' ? chosenBadge : chosenReward) &&
      `${values.prizeTopN === 1 ? 'The winner gets' : `The top ${values.prizeTopN} get`} “${
        (values.prizeKind === 'badge' ? chosenBadge : chosenReward).name
      }” when it ends.`,
    repeatable && values.autoRepeat && `A new ${values.duration === 'weekly' ? 'week' : 'month'}'s season starts automatically when this one ends.`,
  ].filter(Boolean);

  const status = existing?.status ?? 'draft';
  const showDraftPublish = isNew || status === 'draft';

  return (
    <div className="form-page">
      <div className="form-page-head">
        <button type="button" className="back-link" onClick={handleCancel}>
          ← {existing ? existing.name : 'Seasonal leaderboards'}
        </button>
        <div className="form-page-title">
          <h2>{isNew ? 'Create Leaderboard' : `Edit ${existing.name}`}</h2>
          {existing && <PhaseChip phase={phase} />}
        </div>
        <LangSwitch lang={lang} onChange={setLang} missing={bmToDo} />
      </div>

      {locks.started && (
        <div className="history-note">
          <strong>{locks.ended ? 'This leaderboard has ended.' : 'This leaderboard is live.'}</strong>
          <span>
            {locks.ended
              ? 'Only its name, description and icon can change, so its results stay as players saw them.'
              : 'Who can join, the scoring and the start date are locked so it stays fair. You can still change the name, the prize and the end date (custom dates only).'}
          </span>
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
              <h3 className="form-card-title">Basics</h3>
              {bm ? (
                <>
                  <label className="form-field">
                    <span>Leaderboard Name</span>
                    <BmRef text={values.name} />
                    <input value={values.ms.name} maxLength={NAME_MAX} placeholder="cth. Peneroka EcoCampus" onChange={(e) => setMs('name')(e.target.value)} />
                  </label>
                  <label className="form-field">
                    <span>Description</span>
                    <BmRef text={values.description} empty="No description in English" />
                    <textarea
                      rows={3}
                      maxLength={DESCRIPTION_MAX}
                      value={values.ms.description}
                      placeholder="Tentang apa, dipaparkan kepada pemain dalam aplikasi"
                      onChange={(e) => setMs('description')(e.target.value)}
                    />
                    <small className="form-hint inline">
                      {values.ms.description.trim().length}/{DESCRIPTION_MAX}
                    </small>
                  </label>
                </>
              ) : (
                <>
              <label className="form-field">
                <span>
                  Leaderboard Name <em>*</em>
                </span>
                <input value={values.name} maxLength={NAME_MAX + 10} placeholder="e.g. EcoCampus Explorer" onChange={(e) => set('name')(e.target.value)} />
                {errors.name && <small className="field-error">{errors.name}</small>}
              </label>
              <label className="form-field">
                <span>Description</span>
                <textarea
                  rows={3}
                  value={values.description}
                  placeholder="What it's about, shown to players in the app"
                  onChange={(e) => set('description')(e.target.value)}
                />
                {errors.description ? (
                  <small className="field-error">{errors.description}</small>
                ) : (
                  <small className="form-hint inline">
                    {values.description.trim().length}/{DESCRIPTION_MAX}
                  </small>
                )}
              </label>
                </>
              )}
              <div className="form-field">
                <span>Icon</span>
                <div className="lb-icon-picker">
                  {EVENT_ICONS.map((icon) => (
                    <button
                      key={icon}
                      type="button"
                      className={values.icon === icon ? 'on' : ''}
                      onClick={() => set('icon')(icon)}
                      aria-label={`Icon ${icon}`}
                    >
                      {icon}
                    </button>
                  ))}
                </div>
              </div>
            </section>

            <section className="panel form-card">
              <h3 className="form-card-title">Competition</h3>
              <div className="form-field">
                <span>Leaderboard Type</span>
                <OptionList name="type" options={EVENT_TYPES} value={values.type} onChange={set('type')} disabled={locks.setup} />
              </div>
              <div className="form-field">
                <span>Eligible Users</span>
                <OptionList name="eligibility" options={ELIGIBILITY} value={values.eligibility} onChange={set('eligibility')} disabled={locks.setup} />
              </div>
              <div className="form-field">
                <span>Scoring Method</span>
                <OptionList name="scoring" options={SCORING} value={values.scoring} onChange={set('scoring')} disabled={locks.setup} />
              </div>
              {values.scoring === 'challenges' && (
                <div className="form-field">
                  <span>
                    Challenges that count <em>*</em>
                    <small className="form-card-count">{values.questIds.length} selected</small>
                  </span>
                  <QuestMultiPicker quests={quests} value={values.questIds} onChange={set('questIds')} disabled={locks.setup} />
                  {errors.questIds && <small className="field-error">{errors.questIds}</small>}
                </div>
              )}
            </section>
          </div>

          <div className="form-side">
            <section className="panel form-card">
              <h3 className="form-card-title">Duration</h3>
              <div className="form-field">
                <span>Duration Preset</span>
                <OptionList
                  name="duration"
                  options={DURATIONS}
                  value={values.duration}
                  onChange={(d) => {
                    set('duration')(d);
                    setErrors((e) => ({ ...e, dates: undefined }));
                  }}
                  disabled={locks.setup}
                />
              </div>
              {values.duration === 'weekly' && (
                <label className="form-field">
                  <span>Week starting</span>
                  <input
                    type="date"
                    value={values.weekStart}
                    disabled={locks.setup}
                    onChange={(e) => {
                      const d = parseDateInput(e.target.value);
                      setDate('weekStart')(d ? toDateInput(mondayOf(d)) : e.target.value);
                    }}
                  />
                  <small className="form-hint inline">Weeks run Monday to Sunday.</small>
                </label>
              )}
              {values.duration === 'monthly' && (
                <label className="form-field">
                  <span>Month</span>
                  <input type="month" value={values.month} disabled={locks.setup} onChange={(e) => setDate('month')(e.target.value)} />
                </label>
              )}
              {values.duration === 'custom' && (
                <div className="form-row">
                  <label className="form-field">
                    <span>Starts</span>
                    <input
                      type="datetime-local"
                      value={values.customStart}
                      disabled={locks.setup}
                      onChange={(e) => setDate('customStart')(e.target.value)}
                    />
                  </label>
                  <label className="form-field">
                    <span>Ends</span>
                    <input
                      type="datetime-local"
                      value={values.customEnd}
                      disabled={locks.ended}
                      onChange={(e) => setDate('customEnd')(e.target.value)}
                    />
                  </label>
                </div>
              )}
              {errors.dates ? (
                <small className="field-error">{errors.dates}</small>
              ) : (
                start &&
                end &&
                end > start && (
                  <p className="requirement-preview">
                    <span>Runs</span>
                    <strong>
                      {rangeText(start, end)} · {lengthText(start, end)}
                    </strong>
                  </p>
                )
              )}
              {startsInPast && (
                <small className="field-warn">This starts in the past, so quests completed since then count straight away.</small>
              )}
              {repeatable && (
                <label className="toggle-field">
                  <input type="checkbox" checked={values.autoRepeat} disabled={locks.ended} onChange={(e) => set('autoRepeat')(e.target.checked)} />
                  <span>
                    <strong>Repeat every {values.duration === 'weekly' ? 'week' : 'month'}</strong>
                    <small>When it ends, the next season starts automatically with the same setup.</small>
                  </span>
                </label>
              )}
            </section>

            <section className="panel form-card">
              <h3 className="form-card-title">Prize</h3>
              <label className="toggle-field">
                <input type="checkbox" checked={values.prizeEnabled} disabled={locks.ended} onChange={(e) => set('prizeEnabled')(e.target.checked)} />
                <span>
                  <strong>Display a special reward or badge for top-ranked participants</strong>
                  <small>Given automatically when the leaderboard ends, for free.</small>
                </span>
              </label>
              {values.prizeEnabled && (
                <>
                  <div className="lb-prize-row">
                    <div className="form-field">
                      <span>Who wins</span>
                      <div className="segmented full">
                        {PRIZE_TOP.map((n) => (
                          <button
                            key={n}
                            type="button"
                            className={values.prizeTopN === n ? 'on' : ''}
                            disabled={locks.ended}
                            onClick={() => set('prizeTopN')(n)}
                          >
                            {n === 1 ? 'Winner' : `Top ${n}`}
                          </button>
                        ))}
                      </div>
                    </div>
                    <div className="form-field">
                      <span>Prize</span>
                      <div className="segmented full">
                        <button type="button" className={values.prizeKind === 'badge' ? 'on' : ''} disabled={locks.ended} onClick={() => set('prizeKind')('badge')}>
                          🏅 Badge
                        </button>
                        <button type="button" className={values.prizeKind === 'reward' ? 'on' : ''} disabled={locks.ended} onClick={() => set('prizeKind')('reward')}>
                          🎁 Reward
                        </button>
                      </div>
                    </div>
                  </div>
                  {values.prizeKind === 'badge' ? (
                    <label className="form-field">
                      <span>Badge</span>
                      <select className="select full" value={values.prizeBadgeId} disabled={locks.ended} onChange={(e) => set('prizeBadgeId')(e.target.value)}>
                        <option value="">Choose a badge…</option>
                        {prizeBadges.map((b) => (
                          <option key={b.id} value={b.id}>
                            {b.name}
                            {b.criteriaType === 'eventPrize' ? ' · Leaderboard prize' : ''}
                            {b.status === 'inactive' ? ' (inactive)' : ''}
                          </option>
                        ))}
                      </select>
                      {prizeBadges.length === 0 && (
                        <small className="form-hint inline">
                          No badges yet. <Link to="/badges/new">Create one</Link> with the requirement “Leaderboard prize”.
                        </small>
                      )}
                    </label>
                  ) : (
                    <label className="form-field">
                      <span>Reward</span>
                      <select className="select full" value={values.prizeRewardId} disabled={locks.ended} onChange={(e) => set('prizeRewardId')(e.target.value)}>
                        <option value="">Choose a reward…</option>
                        {prizeRewards.map((r) => (
                          <option key={r.id} value={r.id}>
                            {r.name} · {rewardTypeOf(r.rewardType).label}
                            {r.status === 'inactive' ? ' (inactive)' : ''}
                          </option>
                        ))}
                      </select>
                    </label>
                  )}
                  {(values.prizeKind === 'badge' ? chosenBadge : chosenReward) && (
                    <div className="lb-prize-preview">
                      {values.prizeKind === 'badge' ? <BadgeArt badge={chosenBadge} size={52} /> : <RewardThumb reward={chosenReward} size={52} />}
                      <span>
                        <strong>{(values.prizeKind === 'badge' ? chosenBadge : chosenReward).name}</strong>
                        <small>
                          {values.prizeTopN === 1 ? 'Given to the winner' : `Given to the top ${values.prizeTopN}`}
                          {values.prizeKind === 'reward' && ' without spending points'}
                        </small>
                      </span>
                    </div>
                  )}
                  {errors.prize && <small className="field-error">{errors.prize}</small>}
                  {prizeWarning && <small className="field-warn">{prizeWarning}</small>}
                </>
              )}
            </section>

            <section className="panel form-card lb-summary">
              <div className="lb-summary-head">
                <EventIcon icon={values.icon} size={48} />
                <span>
                  <strong>{values.name.trim() || 'Untitled leaderboard'}</strong>
                  <small>
                    {scoring.icon} {scoring.short}
                  </small>
                </span>
              </div>
              <ul>
                {summary.map((line) => (
                  <li key={line}>{line}</li>
                ))}
              </ul>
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
        {showDraftPublish ? (
          <>
            <button type="button" className="btn btn-ghost" onClick={() => handleSave('draft')} disabled={!!saving || !ready}>
              {saving === 'draft' ? 'Saving…' : 'Save as draft'}
            </button>
            <button type="button" className="btn btn-primary" onClick={() => handleSave('published')} disabled={!!saving || !ready}>
              {saving === 'published' ? 'Publishing…' : 'Publish'}
            </button>
          </>
        ) : (
          <button type="button" className="btn btn-primary" onClick={() => handleSave('save')} disabled={!!saving || !ready}>
            {saving ? 'Saving…' : 'Save changes'}
          </button>
        )}
      </div>
    </div>
  );
}
