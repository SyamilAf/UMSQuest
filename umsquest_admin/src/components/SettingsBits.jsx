// Small shared pieces for the Settings page.

const PATHS = {
  general: (
    <>
      <path d="M4 6h10M18 6h2M4 12h4M12 12h8M4 18h12M20 18h0" />
      <circle cx="16" cy="6" r="2" />
      <circle cx="10" cy="12" r="2" />
      <circle cx="18" cy="18" r="2" />
    </>
  ),
  maintenance: <path d="M14.7 6.3a4 4 0 0 0-5.4 5.2L3.5 17.3a1.8 1.8 0 0 0 2.6 2.6l5.8-5.8a4 4 0 0 0 5.2-5.4l-2.6 2.6-2.4-.6-.6-2.4z" />,
  security: (
    <>
      <path d="M12 3 5 6v5c0 4.5 3 8.3 7 10 4-1.7 7-5.5 7-10V6z" />
      <path d="m9 12 2 2 4-4" />
    </>
  ),
  about: (
    <>
      <circle cx="12" cy="12" r="9" />
      <path d="M12 11v5M12 8h.01" />
    </>
  ),
  gear: (
    <>
      <circle cx="12" cy="12" r="3" />
      <path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z" />
    </>
  ),
  lock: (
    <>
      <rect x="4" y="11" width="16" height="10" rx="2" />
      <path d="M8 11V7a4 4 0 0 1 8 0v4" />
    </>
  ),
  check: <path d="m5 12 4 4 10-10" />,
};

export function SettingsIcon({ name, size = 20 }) {
  return (
    <svg viewBox="0 0 24 24" width={size} height={size} fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden>
      {PATHS[name]}
    </svg>
  );
}

export function SectionHead({ section }) {
  return (
    <header className="st-section-head">
      <h2>{section.title}</h2>
      <p>{section.desc}</p>
    </header>
  );
}

/** What players see in the app while maintenance is on. */
export function MaintenancePhone({ title, message, backBy, appName, supportEmail, timeZone, fmt }) {
  return (
    <div className="phone st-phone" aria-label="Maintenance screen preview">
      <span className="phone-notch" />
      <div className="st-mt-screen">
        <span className="st-mt-spacer" />
        <span className="st-mt-app">{appName}</span>
        <span className="st-mt-icon">
          <SettingsIcon name="maintenance" size={34} />
        </span>
        <h4>{title || 'Title'}</h4>
        <p>{message || 'Message shown to players'}</p>
        {backBy && (
          <span className="st-mt-back">
            Expected back <strong>{fmt(backBy, timeZone)}</strong>
          </span>
        )}
        <span className="st-mt-check">Check again</span>
        <small className="st-mt-foot">
          This screen closes by itself when the app is back.
          {supportEmail && (
            <>
              <br />
              Questions? {supportEmail}
            </>
          )}
        </small>
      </div>
    </div>
  );
}

export const shortDateTime = (d, timeZone) =>
  d
    ? (() => {
        try {
          return d.toLocaleString('en-MY', { weekday: 'short', day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit', timeZone });
        } catch {
          return d.toLocaleString('en-MY');
        }
      })()
    : '';
