import { useState } from 'react';
import { PHASES, actionOf, audienceOf, notifCategoryOf } from '../data/notificationsData';

export function NotifPhaseChip({ phase }) {
  const p = PHASES[phase] ?? PHASES.draft;
  return <span className={`chip ${p.chip}`}>{p.label}</span>;
}

export function NotifIcon({ category, size = 44, src }) {
  const c = notifCategoryOf(category);
  return (
    <span className="nt-icon" style={{ '--cat': c.color, width: size, height: size, fontSize: Math.round(size * 0.48) }} aria-hidden>
      {src ? <img src={src} alt="" /> : c.icon}
    </span>
  );
}

const shortDate = (d) => (d ? d.toLocaleDateString('en-MY', { day: 'numeric', month: 'short', year: 'numeric' }) : '');

/**
 * How an announcement looks in the app: its card in the notification inbox,
 * and opened (banner, full message and action button).
 * n: announcement or form values in the same shape; bannerSrc: data: URL.
 */
export function PhonePreview({ n, bannerSrc, targetName }) {
  const [view, setView] = useState('inbox');
  const c = notifCategoryOf(n.category);
  const action = actionOf(n.actionTarget);
  const button = n.actionLabel?.trim() || action.button;
  const title = n.title?.trim() || 'Notification title';
  const body = n.body?.trim() || 'Your message appears here.';
  const when = n.publishAt && n.publishAt > new Date() ? shortDate(n.publishAt) : 'Just now';

  return (
    <div className="nt-preview">
      <div className="segmented" role="tablist" aria-label="Preview">
        <button type="button" className={view === 'inbox' ? 'on' : ''} onClick={() => setView('inbox')}>
          In the inbox
        </button>
        <button type="button" className={view === 'open' ? 'on' : ''} onClick={() => setView('open')}>
          When tapped
        </button>
      </div>

      <div className="phone nt-phone">
        <div className="phone-notch" />
        <div className="nt-app">
          <div className="nt-app-head">
            <span className="nt-back">←</span>
            <strong>Notifications</strong>
            <small>Mark all read</small>
          </div>
          <div className="nt-app-list">
            {n.pinned && <span className="nt-pin-label">📌 Pinned</span>}
            <div className={`nt-card unread ${view === 'open' ? 'dim' : ''}`}>
              {bannerSrc && <img className="nt-card-banner" src={bannerSrc} alt="" />}
              <div className="nt-card-row">
                <span className="nt-card-icon" style={{ '--cat': c.color }}>
                  {c.icon}
                </span>
                <span className="nt-card-body">
                  <span className="nt-card-title">
                    <strong>{title}</strong>
                    <i />
                  </span>
                  <span className="nt-card-text">{body}</span>
                  <span className="nt-card-meta">
                    {when}
                    {n.actionTarget && <em style={{ color: c.color }}> · Tap to view →</em>}
                  </span>
                </span>
              </div>
            </div>
            <div className="nt-card ghost" aria-hidden>
              <span className="nt-ghost-icon" />
              <span className="nt-ghost-lines">
                <i />
                <i />
              </span>
            </div>
            <div className="nt-card ghost" aria-hidden>
              <span className="nt-ghost-icon" />
              <span className="nt-ghost-lines">
                <i />
                <i />
              </span>
            </div>
          </div>

          {view === 'open' && (
            <div className="nt-sheet-layer">
              <div className="nt-sheet">
                <span className="nt-grip" />
                {bannerSrc && <img className="nt-sheet-banner" src={bannerSrc} alt="" />}
                <span className="nt-sheet-cat" style={{ '--cat': c.color }}>
                  {c.icon} {c.label}
                </span>
                <strong className="nt-sheet-title">{title}</strong>
                <span className="nt-sheet-date">{when}</span>
                <p className="nt-sheet-body">{body}</p>
                {n.actionTarget ? (
                  <span className="nt-sheet-btn">
                    {button}
                    {targetName ? <small>{targetName}</small> : null}
                  </span>
                ) : (
                  <span className="nt-sheet-btn ghost">Close</span>
                )}
              </div>
            </div>
          )}
        </div>
      </div>
      <p className="nt-preview-note">
        Shown to {audienceOf(n.audience).short.toLowerCase()}
        {n.actionTarget ? ` · tapping opens ${action.label.toLowerCase()}${targetName ? `: ${targetName}` : ''}` : ' · information only'}
      </p>
    </div>
  );
}

export const notifDateText = (d) => (d ? d.toLocaleDateString('en-MY', { day: 'numeric', month: 'short', year: 'numeric' }) : '—');
export const notifDateTime = (d) =>
  d ? d.toLocaleString('en-MY', { day: 'numeric', month: 'short', year: 'numeric', hour: 'numeric', minute: '2-digit' }) : '—';
const dateText = notifDateText;
const dateTime = notifDateTime;

/** Players an announcement is for. */
export function audienceSize(audience, users) {
  if (audience === 'student') return users.filter((u) => u.userType === 'student' && u.accountStatus === 'active').length;
  if (audience === 'external') return users.filter((u) => u.userType !== 'student' && u.accountStatus === 'active').length;
  return users.filter((u) => u.accountStatus === 'active').length;
}

export function whenLine(n, phase) {
  if (phase === 'scheduled') return `Goes out ${dateTime(n.publishAt)}`;
  if (phase === 'draft') return n.publishAt ? `Planned for ${dateTime(n.publishAt)}` : 'Not sent yet';
  if (phase === 'expired') return `Ended ${dateText(n.expireAt)}`;
  if (phase === 'inactive') return `Turned off · was sent ${dateText(n.publishAt)}`;
  return `Sent ${dateText(n.publishAt)}${n.expireAt ? ` · until ${dateText(n.expireAt)}` : ''}`;
}

