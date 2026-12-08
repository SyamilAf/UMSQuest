import { useEffect, useMemo, useState } from 'react';
import { BmMissingChip, PREVIEW_MS_NOTE, PreviewLang } from '../components/LangBits';
import { BM_FILTERS, bmMissing, localize } from '../data/translations';
import { Link, useLocation, useNavigate, useParams, useSearchParams } from 'react-router-dom';
import NotificationDetailDrawer from '../components/NotificationDetailDrawer';
import { NotifIcon, NotifPhaseChip, PhonePreview, audienceSize, notifDateText as dateText, notifDateTime as dateTime, whenLine } from '../components/NotificationBits';
import {
  AUDIENCES,
  NOTIF_CATEGORIES,
  SYSTEM_TYPES,
  actionOf,
  audienceOf,
  imageSrc,
  notifCategoryOf,
  phaseOf,
  systemTypeOf,
  useAnnouncementImage,
  useAnnouncementsLive,
  useMinuteTick,
  useReadCounts,
  useRecentSystemNotifications,
  useSystemCounts,
} from '../data/notificationsData';
import { usePlayerNames } from '../data/usePlayerNames';
import { useNotificationTargets } from '../data/useNotificationTargets';
import { toDate, useUsers } from '../data/usersData';

const fmt = (n) => (n ?? 0).toLocaleString('en-MY');

function timeAgo(d) {
  if (!d) return '';
  const s = Math.floor((Date.now() - d.getTime()) / 1000);
  if (s < 60) return 'just now';
  if (s < 3600) return `${Math.floor(s / 60)} min ago`;
  if (s < 86400) return `${Math.floor(s / 3600)} h ago`;
  if (s < 7 * 86400) return `${Math.floor(s / 86400)} d ago`;
  return dateText(d);
}

const TABS = [
  { key: 'overview', label: 'Overview', icon: '🧭' },
  { key: 'manage', label: 'Manage', icon: '🗂️' },
  { key: 'preview', label: 'Preview', icon: '📱' },
];
const FILTERS = [
  { value: 'all', label: 'All' },
  { value: 'live', label: 'Published' },
  { value: 'draft', label: 'Draft' },
  { value: 'scheduled', label: 'Scheduled' },
  { value: 'inactive', label: 'Inactive' },
];

// ---------------- Overview ----------------
function Overview({ announcements, now, users, onOpen }) {
  const system = useSystemCounts();
  const recent = useRecentSystemNotifications(10);
  const nameOf = usePlayerNames(recent.docs.map((d) => d.userId).filter(Boolean));
  const withPhase = announcements.map((n) => ({ ...n, phase: phaseOf(n, now) }));
  const live = withPhase.filter((n) => n.phase === 'live').sort((a, b) => Number(b.pinned) - Number(a.pinned));
  const scheduled = withPhase.filter((n) => n.phase === 'scheduled').sort((a, b) => a.publishAt - b.publishAt);
  const reads = useReadCounts(live.slice(0, 8).map((n) => n.id));
  const maxSystem = Math.max(1, ...SYSTEM_TYPES.map((t) => system.counts[t.key] ?? 0));

  return (
    <div className="dash-columns">
      <div className="side-stack">
        <section className="panel">
          <div className="panel-head">
            <h3>Live in the app now</h3>
            <span className="pill">{fmt(live.length)}</span>
          </div>
          {live.length === 0 ? (
            <p className="empty">No announcements are showing right now.</p>
          ) : (
            <ul className="nt-list compact">
              {live.slice(0, 8).map((n) => {
                const size = audienceSize(n.audience, users);
                const read = reads[n.id];
                return (
                  <li key={n.id}>
                    <button type="button" className="nt-row" onClick={() => onOpen(n.id)}>
                      <NotifIcon category={n.category} size={40} src={imageSrc(n.imageThumb)} />
                      <span className="nt-row-body">
                        <strong>
                          {n.pinned && <span title="Pinned">📌 </span>}
                          {n.title}
                        </strong>
                        <span>
                          {notifCategoryOf(n.category).label} · {audienceOf(n.audience).short}
                        </span>
                        <span className="nt-reach">
                          <i style={{ width: `${size && read != null ? Math.min(100, (read / size) * 100) : 0}%` }} />
                        </span>
                        <small>
                          {read == null ? 'Counting readers…' : `Opened by ${fmt(read)} of ${fmt(size)} players`}
                          {size && read != null ? ` (${Math.round(Math.min(100, (read / size) * 100))}%)` : ''}
                        </small>
                      </span>
                    </button>
                  </li>
                );
              })}
            </ul>
          )}
        </section>

        <section className="panel">
          <div className="panel-head">
            <h3>Coming up</h3>
            <span className="pill">{fmt(scheduled.length)}</span>
          </div>
          {scheduled.length === 0 ? (
            <p className="empty">Nothing scheduled. Choose “Schedule” when creating a notification to send it later.</p>
          ) : (
            <ul className="nt-list compact">
              {scheduled.slice(0, 6).map((n) => (
                <li key={n.id}>
                  <button type="button" className="nt-row" onClick={() => onOpen(n.id)}>
                    <NotifIcon category={n.category} size={40} src={imageSrc(n.imageThumb)} />
                    <span className="nt-row-body">
                      <strong>{n.title}</strong>
                      <span>
                        {notifCategoryOf(n.category).label} · {audienceOf(n.audience).short}
                      </span>
                    </span>
                    <span className="nt-when">{dateTime(n.publishAt)}</span>
                  </button>
                </li>
              ))}
            </ul>
          )}
        </section>
      </div>

      <div className="side-stack">
        <section className="panel">
          <div className="panel-head">
            <h3>Sent automatically</h3>
            <span className="pill">{system.total == null ? '—' : fmt(system.total)}</span>
          </div>
          <p className="tile-note nt-note">The app sends these to one player at a time when something happens to them. They can’t be edited here.</p>
          <ul className="nt-sys-bars">
            {SYSTEM_TYPES.map((t) => {
              const count = system.counts[t.key] ?? 0;
              return (
                <li key={t.key}>
                  <span className="nt-sys-label">
                    {t.icon} {t.label}
                  </span>
                  <strong>{system.loading ? '—' : fmt(count)}</strong>
                  <span className="ins-track">
                    <i style={{ width: `${(count / maxSystem) * 100}%`, background: t.color }} />
                  </span>
                </li>
              );
            })}
          </ul>
        </section>

        <section className="panel">
          <div className="panel-head">
            <h3>Latest automatic notifications</h3>
          </div>
          {recent.loading ? (
            <p className="empty">Loading…</p>
          ) : recent.docs.length === 0 ? (
            <p className="empty">None sent yet.</p>
          ) : (
            <ul className="activity-list">
              {recent.docs.map((d) => {
                const t = systemTypeOf(d.category);
                return (
                  <li key={d.id}>
                    <span className="activity-icon" style={{ background: `color-mix(in srgb, ${t.color} 14%, #fff)` }}>
                      {t.icon}
                    </span>
                    <span className="activity-text">
                      <strong>{nameOf(d.userId)}</strong> · {d.title || t.label}
                      <small className="nt-sys-body">{d.body}</small>
                    </span>
                    <time>{timeAgo(toDate(d.createdAt))}</time>
                  </li>
                );
              })}
            </ul>
          )}
        </section>
      </div>
    </div>
  );
}

// ---------------- Manage ----------------
function Manage({ announcements, now, loading, error, onOpen, selectedId, nameOf }) {
  const [filter, setFilter] = useState('all');
  const [category, setCategory] = useState('all');
  const [audience, setAudience] = useState('all');
  const [search, setSearch] = useState('');
  const [bmFilter, setBmFilter] = useState('all');

  const withPhase = useMemo(() => announcements.map((n) => ({ ...n, phase: phaseOf(n, now) })), [announcements, now]);
  const isMissing = (n) => bmMissing(n, ['title', 'body']);
  const missingCount = announcements.filter(isMissing).length;
  const rows = withPhase.filter((n) => {
    if (filter === 'inactive' && !(n.phase === 'inactive' || n.phase === 'expired')) return false;
    if (['live', 'draft', 'scheduled'].includes(filter) && n.phase !== filter) return false;
    if (category !== 'all' && n.category !== category) return false;
    if (audience !== 'all' && n.audience !== audience) return false;
    if (bmFilter === 'missing' && !isMissing(n)) return false;
    const term = search.trim().toLowerCase();
    return !term || n.title.toLowerCase().includes(term) || n.body.toLowerCase().includes(term);
  });
  const filtersActive = filter !== 'all' || category !== 'all' || audience !== 'all' || bmFilter !== 'all' || search;

  return (
    <section className="panel">
      <div className="panel-head lb-panel-head">
        <div className="panel-head-title">
          <h3>Announcements</h3>
          {!loading && <span className="pill">{filtersActive ? `${fmt(rows.length)} of ${fmt(announcements.length)}` : fmt(announcements.length)}</span>}
        </div>
        <Link to="/notifications/new" className="btn btn-primary">
          <span aria-hidden>＋</span> Create Notification
        </Link>
      </div>
      <div className="toolbar">
        <label className="search-box">
          <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" aria-hidden>
            <circle cx="11" cy="11" r="7" />
            <path d="m20 20-3.5-3.5" />
          </svg>
          <input type="search" placeholder="Search notifications" value={search} onChange={(e) => setSearch(e.target.value)} />
        </label>
        <div className="toolbar-filters">
          <div className="segmented nt-filters" role="tablist">
            {FILTERS.map((o) => (
              <button
                key={o.value}
                type="button"
                role="tab"
                aria-selected={filter === o.value}
                className={filter === o.value ? 'on' : ''}
                onClick={() => setFilter(o.value)}
              >
                {o.label}
              </button>
            ))}
          </div>
          <select className="select" value={category} onChange={(e) => setCategory(e.target.value)} aria-label="Category">
            <option value="all">All categories</option>
            {NOTIF_CATEGORIES.map((c) => (
              <option key={c.key} value={c.key}>
                {c.icon} {c.label}
              </option>
            ))}
          </select>
          <select className="select" value={audience} onChange={(e) => setAudience(e.target.value)} aria-label="Audience">
            <option value="all">Any audience</option>
            {AUDIENCES.map((a) => (
              <option key={a.key} value={a.key}>
                {a.label}
              </option>
            ))}
          </select>
          <select className="select" value={bmFilter} onChange={(e) => setBmFilter(e.target.value)} aria-label="Bahasa Melayu">
            {BM_FILTERS.map((o) => (
              <option key={o.value} value={o.value}>
                {o.value === 'missing' ? `${o.label} (${fmt(missingCount)})` : o.label}
              </option>
            ))}
          </select>
        </div>
      </div>

      {error ? (
        <p className="empty">Could not load notifications ({error.code}). Check that the latest Firestore rules are published.</p>
      ) : loading ? (
        <p className="empty">Loading…</p>
      ) : rows.length === 0 ? (
        <p className="empty">{announcements.length === 0 ? 'No announcements yet. Create the first one.' : 'No notifications match these filters.'}</p>
      ) : (
        <ul className="nt-list">
          {rows.map((n) => {
            const action = actionOf(n.actionTarget);
            const target = action.item ? nameOf(action.item, n.actionId) : null;
            return (
              <li key={n.id}>
                <button type="button" className={`nt-row ${n.id === selectedId ? 'selected' : ''}`} onClick={() => onOpen(n.id)}>
                  <NotifIcon category={n.category} size={56} src={imageSrc(n.imageThumb)} />
                  <span className="nt-row-body">
                    <strong>
                      {n.pinned && <span title="Pinned">📌 </span>}
                      {n.title}
                    </strong>
                    <span>
                      {notifCategoryOf(n.category).label} · {audienceOf(n.audience).label}
                      {n.actionTarget && ` · Opens ${target ?? action.label.toLowerCase()}`}
                    </span>
                    <small>{whenLine(n, n.phase)}</small>
                  </span>
                  {isMissing(n) && <BmMissingChip title="The title or message has no Bahasa Melayu yet" />}
                  <NotifPhaseChip phase={n.phase} />
                  <span className="module-arrow">›</span>
                </button>
              </li>
            );
          })}
        </ul>
      )}
    </section>
  );
}

// ---------------- Preview ----------------
function PreviewTab({ announcements, nameOf, initialId }) {
  const [id, setId] = useState(initialId ?? announcements[0]?.id ?? '');
  const [lang, setLang] = useState('en');
  useEffect(() => {
    if (!id && announcements[0]) setId(announcements[0].id);
  }, [announcements, id]);
  const found = announcements.find((a) => a.id === id) ?? null;
  const n = found && lang === 'ms' ? localize(found, ['title', 'body', 'actionLabel']) : found;
  const banner = useAnnouncementImage(n?.id, n?.hasImage);
  const action = n ? actionOf(n.actionTarget) : null;

  return (
    <section className="panel">
      <div className="panel-head lb-panel-head">
        <h3>How it looks in the app</h3>
        {n && (
          <Link to={`/notifications/${n.id}/edit`} className="btn btn-ghost">
            Edit this notification
          </Link>
        )}
      </div>
      {announcements.length === 0 ? (
        <p className="empty">
          Nothing to preview yet. <Link to="/notifications/new">Create a notification</Link>; its form has a live preview too.
        </p>
      ) : (
        <div className="nt-preview-tab">
          <div className="nt-preview-pick">
            <label className="form-field">
              <span>Notification</span>
              <select className="select full" value={id} onChange={(e) => setId(e.target.value)}>
                {announcements.map((a) => (
                  <option key={a.id} value={a.id}>
                    {a.title} ({PHASE_WORD[phaseOf(a)]})
                  </option>
                ))}
              </select>
            </label>
            <div className="form-field">
              <span>Language</span>
              <PreviewLang lang={lang} onChange={setLang} light />
              {lang === 'ms' && <small className="form-hint inline">{PREVIEW_MS_NOTE}</small>}
            </div>
            {n && (
              <dl className="info-grid">
                <dt>Status</dt>
                <dd>
                  <NotifPhaseChip phase={phaseOf(n)} />
                </dd>
                <dt>Category</dt>
                <dd>{notifCategoryOf(n.category).label}</dd>
                <dt>Audience</dt>
                <dd>{audienceOf(n.audience).label}</dd>
                <dt>Visible</dt>
                <dd>
                  {n.publishAt ? dateTime(n.publishAt) : 'When published'} → {n.expireAt ? dateTime(n.expireAt) : 'no end date'}
                </dd>
                <dt>Tap opens</dt>
                <dd>{n.actionTarget ? `${action.label}${action.item ? `: ${nameOf(action.item, n.actionId) ?? 'not found'}` : ''}` : 'Nothing (information only)'}</dd>
              </dl>
            )}
          </div>
          {n && <PhonePreview n={n} bannerSrc={banner ?? imageSrc(n.imageThumb)} targetName={action.item ? nameOf(action.item, n.actionId, lang) : null} />}
        </div>
      )}
    </section>
  );
}
const PHASE_WORD = { live: 'published', scheduled: 'scheduled', draft: 'draft', expired: 'ended', inactive: 'inactive' };

export default function NotificationsPage() {
  const { notifId } = useParams();
  const navigate = useNavigate();
  const routerLocation = useLocation();
  const [params, setParams] = useSearchParams();
  const now = useMinuteTick();
  const { announcements, loading, error } = useAnnouncementsLive();
  const { users } = useUsers();
  const targets = useNotificationTargets();
  const [toast, setToast] = useState(routerLocation.state?.toast ?? '');

  useEffect(() => {
    if (!toast) return undefined;
    const t = setTimeout(() => setToast(''), 2600);
    return () => clearTimeout(t);
  }, [toast]);
  useEffect(() => {
    if (routerLocation.state?.toast) navigate(routerLocation.pathname + routerLocation.search, { replace: true, state: null });
  }, []); // eslint-disable-line react-hooks/exhaustive-deps

  const requested = params.get('tab');
  const tab = notifId ? 'manage' : TABS.some((t) => t.key === requested) ? requested : 'overview';

  const counts = useMemo(() => {
    const phases = announcements.map((n) => phaseOf(n, now));
    return {
      total: announcements.length,
      live: phases.filter((p) => p === 'live').length,
      draft: phases.filter((p) => p === 'draft').length,
      scheduled: phases.filter((p) => p === 'scheduled').length,
      pinned: announcements.filter((n, i) => n.pinned && phases.at(i) === 'live').length,
      next: announcements
        .filter((n, i) => phases.at(i) === 'scheduled')
        .sort((a, b) => a.publishAt - b.publishAt)
        .at(0),
    };
  }, [announcements, now]);

  function switchTab(key) {
    setParams(key === 'overview' ? {} : { tab: key }, { replace: true });
  }
  const open = (id) => navigate(`/notifications/${id}`);
  const selected = notifId ? announcements.find((n) => n.id === notifId) : null;

  return (
    <div className="page-stack">
      <div className="segmented full lb-board-tabs" role="tablist">
        {TABS.map((t) => (
          <button
            key={t.key}
            type="button"
            role="tab"
            aria-selected={tab === t.key}
            className={tab === t.key ? 'on' : ''}
            onClick={() => (notifId ? navigate(`/notifications${t.key === 'overview' ? '' : `?tab=${t.key}`}`) : switchTab(t.key))}
          >
            {t.icon} {t.label}
          </button>
        ))}
      </div>

      <section className="stat-grid">
        <div className="stat-card static">
          <span className="stat-icon">🔔</span>
          <span className="stat-label">Total Notifications</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.total)}</strong>
          <span className="stat-sub">Announcements created by admins</span>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">✅</span>
          <span className="stat-label">Published</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.live)}</strong>
          <span className="stat-sub">{counts.pinned ? `${fmt(counts.pinned)} pinned to the top` : 'Showing in the app now'}</span>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">📝</span>
          <span className="stat-label">Drafts</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.draft)}</strong>
          <span className="stat-sub">Not sent yet</span>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">⏰</span>
          <span className="stat-label">Scheduled</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.scheduled)}</strong>
          <span className="stat-sub">{counts.next ? `Next: ${dateTime(counts.next.publishAt)}` : 'Sent later automatically'}</span>
        </div>
      </section>

      {tab === 'overview' && <Overview announcements={announcements} now={now} users={users} onOpen={open} />}
      {tab === 'manage' && (
        <Manage announcements={announcements} now={now} loading={loading} error={error} onOpen={open} selectedId={notifId} nameOf={targets.nameOf} />
      )}
      {tab === 'preview' && <PreviewTab announcements={announcements} nameOf={targets.nameOf} initialId={params.get('id')} />}

      {notifId && (
        <NotificationDetailDrawer
          n={selected}
          loading={loading}
          now={now}
          users={users}
          nameOf={targets.nameOf}
          onClose={() => navigate('/notifications?tab=manage')}
          onToast={setToast}
        />
      )}

      {toast && (
        <div className="toast page-toast" role="status">
          {toast}
        </div>
      )}
    </div>
  );
}

