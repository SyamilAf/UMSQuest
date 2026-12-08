import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import ConfirmDialog from './ConfirmDialog';
import { BmRef, LangSwitch, PREVIEW_MS_NOTE, PreviewLang } from './LangBits';
import { MaintenancePhone, SettingsIcon, shortDateTime } from './SettingsBits';
import { useAuth } from '../auth/AuthContext';
import { saveMaintenance, turnOffMaintenance } from '../data/settingsActions';
import { DEFAULT_MAINTENANCE, DEFAULT_MAINTENANCE_MS, browserTimeZone, maintenancePhase, sameClock, useAppStatus, useGeneralSettings } from '../data/settingsData';
import { useMinuteTick } from '../data/notificationsData';
import { parseDateTimeInput, toDateTimeInput } from '../data/leaderboardEvents';

const TITLE_MAX = 60;
const MESSAGE_MAX = 400;
const HOUR = 60 * 60 * 1000;

const nextHour = (from = Date.now()) => {
  const d = new Date(from + HOUR);
  d.setMinutes(0, 0, 0);
  return d;
};

function fromStatus(s, phase) {
  return {
    title: s.title,
    message: s.message,
    titleMs: s.titleMs,
    messageMs: s.messageMs,
    startMode: phase === 'scheduled' ? 'at' : 'now',
    startAt: phase === 'scheduled' ? toDateTimeInput(s.startAt) : '',
    endMode: s.on && phase !== 'ended' && s.endAt ? 'at' : 'manual',
    endAt: s.on && phase !== 'ended' && s.endAt ? toDateTimeInput(s.endAt) : '',
    showExpected: !!s.expectedAt && phase !== 'off' && phase !== 'ended',
    expectedAt: phase !== 'off' && phase !== 'ended' ? toDateTimeInput(s.expectedAt) : '',
  };
}

function validate(v, { phase }) {
  const e = {};
  const now = Date.now() - 60 * 1000;
  if (!v.title.trim()) e.title = 'Give the screen a title.';
  else if (v.title.trim().length > TITLE_MAX) e.title = `Keep it under ${TITLE_MAX} characters.`;
  if (!v.message.trim()) e.message = 'Tell players what’s happening.';
  else if (v.message.trim().length > MESSAGE_MAX) e.message = `Keep it under ${MESSAGE_MAX} characters.`;
  // Bahasa Melayu is optional, with the same limits
  if (v.titleMs.trim().length > TITLE_MAX) e.titleMs = `Keep it under ${TITLE_MAX} characters.`;
  if (v.messageMs.trim().length > MESSAGE_MAX) e.messageMs = `Keep it under ${MESSAGE_MAX} characters.`;
  const start = phase !== 'active' && v.startMode === 'at' ? parseDateTimeInput(v.startAt) : null;
  if (phase !== 'active' && v.startMode === 'at') {
    if (!start) e.startAt = 'Choose when maintenance starts.';
    else if (start.getTime() < now) e.startAt = 'This time has already passed.';
  }
  const from = start ?? new Date();
  if (v.endMode === 'at') {
    const end = parseDateTimeInput(v.endAt);
    if (!end) e.endAt = 'Choose when the app opens again.';
    else if (end <= from) e.endAt = 'The end must be after the start.';
  } else if (v.showExpected) {
    const exp = parseDateTimeInput(v.expectedAt);
    if (!exp) e.expectedAt = 'Choose the expected return time.';
    else if (exp <= from) e.expectedAt = 'This must be after the start.';
  }
  return e;
}

export default function SettingsMaintenance({ onToast }) {
  const { user: admin } = useAuth();
  const { status, loading } = useAppStatus();
  const { general } = useGeneralSettings();
  const now = useMinuteTick();
  const phase = maintenancePhase(status, new Date(now));
  const tz = general.timeZone;
  const fmt = (d) => shortDateTime(d, tz);

  const [values, setValues] = useState(null);
  const [touched, setTouched] = useState(false);
  const [errors, setErrors] = useState({});
  const [busy, setBusy] = useState('');
  const [confirm, setConfirm] = useState(null);
  const [saveError, setSaveError] = useState('');
  const [lang, setLang] = useState('en');
  const [previewLang, setPreviewLang] = useState('en');

  const statusKey = JSON.stringify(fromStatus(status, phase));
  useEffect(() => {
    if (!loading && !touched) setValues(JSON.parse(statusKey));
  }, [loading, statusKey, touched]);

  if (!values) {
    return (
      <section className="panel">
        <p className="empty">Loading…</p>
      </section>
    );
  }

  const set = (key, value) => {
    setValues((v) => ({ ...v, [key]: value }));
    setTouched(true);
    setErrors((x) => ({ ...x, [key]: undefined }));
    setSaveError('');
  };
  const dirty = touched && JSON.stringify(values) !== statusKey;
  const isOn = phase === 'active' || phase === 'scheduled';

  const startDate = phase === 'active' ? null : values.startMode === 'at' ? parseDateTimeInput(values.startAt) : null;
  const endDate = values.endMode === 'at' ? parseDateTimeInput(values.endAt) : null;
  const expectedDate = values.endMode === 'manual' && values.showExpected ? parseDateTimeInput(values.expectedAt) : null;
  const backBy = endDate ?? expectedDate;

  function check() {
    const errs = validate(values, { phase });
    setErrors(errs);
    if (Object.keys(errs).length) {
      // Show the tab with the problem (English first)
      if (errs.title || errs.message) setLang('en');
      else if (errs.titleMs || errs.messageMs) setLang('ms');
      setSaveError('Check the highlighted fields.');
      return false;
    }
    return true;
  }

  async function write(on) {
    await saveMaintenance(
      {
        on,
        wasOn: isOn,
        title: values.title,
        message: values.message,
        titleMs: values.titleMs,
        messageMs: values.messageMs,
        // While active, keep the original start time.
        startAt: phase === 'active' ? status.startAt : startDate,
        endAt: endDate,
        expectedAt: expectedDate,
      },
      admin,
    );
    setTouched(false);
  }

  async function run(kind, fn, toast) {
    setBusy(kind);
    setSaveError('');
    try {
      await fn();
      onToast(toast);
    } catch (err) {
      console.warn('[maintenance]', err);
      setSaveError(err.code === 'permission-denied' ? 'Not allowed. Publish the latest Firestore rules first.' : 'Could not save. Try again.');
    } finally {
      setBusy('');
    }
  }

  const scheduling = values.startMode === 'at';
  const since = status.startAt ?? status.activatedAt;
  const browserTz = browserTimeZone();
  const clockDiffers = browserTz && !sameClock(browserTz, tz, new Date(now));

  let stateLabel;
  let stateNote;
  if (phase === 'active') {
    stateLabel = 'Active';
    stateNote = `Players are locked out of the app${since ? ` since ${fmt(since)}` : ''}.${status.endAt ? ` It opens again at ${fmt(status.endAt)}.` : ''}`;
  } else if (phase === 'scheduled') {
    stateLabel = 'Scheduled';
    stateNote = `Players are locked out from ${fmt(status.startAt)}${status.endAt ? ` until ${fmt(status.endAt)}` : ''}.`;
  } else {
    stateLabel = 'Disabled';
    stateNote =
      phase === 'ended'
        ? `The last maintenance ended by itself at ${fmt(status.endAt)}.`
        : status.deactivatedAt
          ? `Players can use the app. Last turned off ${fmt(status.deactivatedAt)}.`
          : 'Players can use the app normally.';
  }

  return (
    <>
      <section className={`panel st-mode st-mode-${phase === 'ended' ? 'off' : phase}`}>
        <div className="st-mode-head">
          <span className="st-mode-icon">
            <SettingsIcon name="maintenance" size={22} />
          </span>
          <div>
            <h3>Maintenance Mode</h3>
            <p>Temporarily restrict user access to the app.</p>
          </div>
        </div>
        <div className="st-mode-state">
          <div>
            <strong>
              <span className="st-state-dot" />
              {stateLabel}
            </strong>
            <small>{stateNote}</small>
            {isOn && status.updatedByEmail && <small>Last changed by {status.updatedByEmail}</small>}
          </div>
          <div className="st-mode-buttons">
            {phase === 'scheduled' && (
              <Link to="/notifications/new?maintenance=1" className="btn btn-ghost">
                📢 Tell players
              </Link>
            )}
            {isOn ? (
              <button type="button" className="btn btn-danger-outline" disabled={!!busy} onClick={() => setConfirm('off')}>
                {phase === 'scheduled' ? 'Cancel schedule' : busy === 'off' ? 'Turning off…' : 'Turn Off'}
              </button>
            ) : (
              <button type="button" className="btn btn-primary" disabled={!!busy || loading} onClick={() => check() && setConfirm('on')}>
                {scheduling ? 'Schedule' : 'Turn On'}
              </button>
            )}
          </div>
        </div>
      </section>

      <div className="st-maint-grid">
        <div className="st-maint-form">
          <section className="panel form-card">
            <h3 className="form-card-title">What players see</h3>
            <LangSwitch
              lang={lang}
              onChange={setLang}
              missing={[['title', 'titleMs'], ['message', 'messageMs']].filter(([a, b]) => values[a].trim() && !values[b].trim()).length}
              hint={{ en: 'The Malay version is on the Bahasa Melayu tab.', ms: 'Optional. Anything left empty shows in English in the app.' }}
            />
            {lang === 'ms' ? (
              <>
                <label className="form-field">
                  <span>Maintenance title</span>
                  <BmRef text={values.title} />
                  <input value={values.titleMs} maxLength={TITLE_MAX + 10} placeholder={DEFAULT_MAINTENANCE_MS.title} onChange={(e) => set('titleMs', e.target.value)} />
                  {errors.titleMs && <small className="field-error">{errors.titleMs}</small>}
                </label>
                <label className="form-field">
                  <span>Message shown to users</span>
                  <BmRef text={values.message} />
                  <textarea rows={4} value={values.messageMs} placeholder={DEFAULT_MAINTENANCE_MS.message} onChange={(e) => set('messageMs', e.target.value)} />
                  {errors.messageMs ? (
                    <small className="field-error">{errors.messageMs}</small>
                  ) : (
                    <small className="form-hint inline">
                      {values.messageMs.trim().length}/{MESSAGE_MAX}
                    </small>
                  )}
                </label>
              </>
            ) : (
              <>
                <label className="form-field">
                  <span>
                    Maintenance title <em>*</em>
                  </span>
                  <input value={values.title} maxLength={TITLE_MAX + 10} placeholder={DEFAULT_MAINTENANCE.title} onChange={(e) => set('title', e.target.value)} />
                  {errors.title && <small className="field-error">{errors.title}</small>}
                </label>
                <label className="form-field">
                  <span>
                    Message shown to users <em>*</em>
                  </span>
                  <textarea rows={4} value={values.message} onChange={(e) => set('message', e.target.value)} />
                  {errors.message ? (
                    <small className="field-error">{errors.message}</small>
                  ) : (
                    <small className="form-hint inline">
                      {values.message.trim().length}/{MESSAGE_MAX}
                    </small>
                  )}
                </label>
              </>
            )}
          </section>

          <section className="panel form-card">
            <h3 className="form-card-title">
              Timing <span className="form-card-count">Optional</span>
            </h3>
            {phase === 'active' ? (
              <div className="st-timing-row">
                <span>Started</span>
                <strong>{since ? fmt(since) : 'Now'}</strong>
              </div>
            ) : (
              <div className="form-field">
                <span>Start</span>
                <div className="segmented full">
                  <button type="button" className={values.startMode === 'now' ? 'on' : ''} onClick={() => set('startMode', 'now')}>
                    When I turn it on
                  </button>
                  <button
                    type="button"
                    className={values.startMode === 'at' ? 'on' : ''}
                    onClick={() => {
                      set('startMode', 'at');
                      if (!values.startAt) setValues((v) => ({ ...v, startMode: 'at', startAt: toDateTimeInput(nextHour()) }));
                    }}
                  >
                    At a set time
                  </button>
                </div>
                {values.startMode === 'at' && (
                  <input type="datetime-local" value={values.startAt} onChange={(e) => set('startAt', e.target.value)} />
                )}
                {errors.startAt && <small className="field-error">{errors.startAt}</small>}
              </div>
            )}

            <div className="form-field">
              <span>End</span>
              <div className="segmented full">
                <button type="button" className={values.endMode === 'manual' ? 'on' : ''} onClick={() => set('endMode', 'manual')}>
                  When I turn it off
                </button>
                <button
                  type="button"
                  className={values.endMode === 'at' ? 'on' : ''}
                  onClick={() => {
                    set('endMode', 'at');
                    if (!values.endAt) {
                      const base = (startDate ?? new Date()).getTime();
                      setValues((v) => ({ ...v, endMode: 'at', endAt: toDateTimeInput(nextHour(base + HOUR)) }));
                    }
                  }}
                >
                  At a set time
                </button>
              </div>
              {values.endMode === 'at' ? (
                <>
                  <input type="datetime-local" value={values.endAt} onChange={(e) => set('endAt', e.target.value)} />
                  {errors.endAt ? (
                    <small className="field-error">{errors.endAt}</small>
                  ) : (
                    <small className="form-hint inline">The app opens again by itself at this time.</small>
                  )}
                </>
              ) : null}
            </div>

            {values.endMode === 'manual' && (
              <>
                <label className="toggle-field">
                  <input type="checkbox" checked={values.showExpected} onChange={(e) => set('showExpected', e.target.checked)} />
                  <span>
                    <strong>Expected return</strong>
                    <small>Show players when you expect the app back. It stays locked until you turn it off.</small>
                  </span>
                </label>
                {values.showExpected && (
                  <label className="form-field">
                    <span>Expected back by</span>
                    <input type="datetime-local" value={values.expectedAt} onChange={(e) => set('expectedAt', e.target.value)} />
                    {errors.expectedAt && <small className="field-error">{errors.expectedAt}</small>}
                  </label>
                )}
              </>
            )}
            {clockDiffers && <small className="field-warn">Times follow this computer’s clock ({browserTz}).</small>}
          </section>

          <div className="st-actions">
            {saveError && <span className="form-footer-error">{saveError}</span>}
            <span className="st-saved-by" />
            <button
              type="button"
              className="btn btn-ghost"
              disabled={!dirty || !!busy}
              onClick={() => {
                setTouched(false);
                setErrors({});
                setSaveError('');
              }}
            >
              Discard
            </button>
            <button
              type="button"
              className={isOn ? 'btn btn-primary' : 'btn btn-ghost'}
              disabled={!dirty || !!busy}
              onClick={() => check() && run('save', () => write(isOn), isOn ? 'Changes saved. Players see them straight away.' : 'Saved for next time')}
            >
              {busy === 'save' ? 'Saving…' : isOn ? 'Save changes' : 'Save without turning on'}
            </button>
          </div>
        </div>

        <aside className="panel st-maint-preview">
          <h3 className="form-card-title">Preview</h3>
          <PreviewLang lang={previewLang} onChange={setPreviewLang} light />
          <MaintenancePhone
            title={(previewLang === 'ms' && values.titleMs.trim()) || values.title.trim()}
            message={(previewLang === 'ms' && values.messageMs.trim()) || values.message.trim()}
            backBy={backBy}
            appName={general.appName}
            supportEmail={general.supportEmail}
            timeZone={tz}
            fmt={shortDateTime}
          />
          {previewLang === 'ms' && <p className="form-hint st-preview-ms">{PREVIEW_MS_NOTE}</p>}
          <ul className="st-facts">
            <li>Replaces every screen in the app, including sign-in.</li>
            <li>Opens again by itself when you turn it off{endDate ? ' or the end time passes' : ''}.</li>
            <li>Quest progress, reward claims and feedback can’t be saved meanwhile, even from older app versions.</li>
          </ul>
        </aside>
      </div>

      {confirm === 'on' && (
        <ConfirmDialog
          title={scheduling ? 'Schedule maintenance?' : 'Turn on maintenance mode?'}
          message={
            scheduling
              ? `From ${fmt(startDate)}, players see “${values.title.trim()}” instead of the app${endDate ? ` until ${fmt(endDate)}` : ' until you turn it off'}.`
              : `Players are locked out of the app straight away and see “${values.title.trim()}”${endDate ? ` until ${fmt(endDate)}` : ' until you turn it off'}.`
          }
          confirmLabel={scheduling ? 'Schedule' : 'Turn On'}
          onCancel={() => setConfirm(null)}
          onConfirm={async () => {
            await write(true);
            setConfirm(null);
            onToast(scheduling ? 'Maintenance scheduled' : 'Maintenance is on. Players are locked out.');
          }}
        />
      )}
      {confirm === 'off' && (
        <ConfirmDialog
          title={phase === 'scheduled' ? 'Cancel the scheduled maintenance?' : 'Turn off maintenance mode?'}
          message={phase === 'scheduled' ? 'The app stays open and nothing changes for players.' : 'Players can use the app again straight away.'}
          confirmLabel={phase === 'scheduled' ? 'Cancel schedule' : 'Turn Off'}
          tone="primary"
          onCancel={() => setConfirm(null)}
          onConfirm={async () => {
            await turnOffMaintenance(admin);
            setTouched(false);
            setConfirm(null);
            onToast(phase === 'scheduled' ? 'Schedule cancelled' : 'Maintenance is off. The app is open again.');
          }}
        />
      )}
    </>
  );
}
