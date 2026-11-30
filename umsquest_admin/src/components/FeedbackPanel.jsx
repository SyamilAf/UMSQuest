import { useEffect, useMemo, useState } from 'react';
import { useNavigate, useParams, useSearchParams } from 'react-router-dom';
import FeedbackDetailDrawer from './FeedbackDetailDrawer';
import { FeedbackStatusChip, Stars, timeAgo } from './FeedbackBits';
import { Pager } from './LeaderboardBits';
import { TypeChip } from './UserChips';
import { FEEDBACK_STATUSES, FEEDBACK_TYPES, averageRating, feedbackTypeOf, useFeedbackLive } from '../data/feedbackData';
import { useUsers } from '../data/usersData';
import { csvDateTime, downloadCsv, fileDate, toCsv } from '../utils/csv';

const fmt = (n) => (n ?? 0).toLocaleString('en-MY');
const DAY = 24 * 60 * 60 * 1000;

const RATINGS = [
  { value: 'all', label: 'Any rating' },
  { value: '5', label: '★★★★★ 5' },
  { value: '4', label: '★★★★ 4' },
  { value: '3', label: '★★★ 3' },
  { value: '2', label: '★★ 2' },
  { value: '1', label: '★ 1' },
  { value: 'low', label: 'Low (1–2 stars)' },
  { value: 'none', label: 'No rating' },
];
const DATES = [
  { value: 'all', label: 'Any time' },
  { value: 'today', label: 'Today' },
  { value: '7', label: 'Last 7 days' },
  { value: '30', label: 'Last 30 days' },
  { value: 'custom', label: 'Custom range' },
];
const SORTS = [
  { value: 'new', label: 'Newest first' },
  { value: 'old', label: 'Oldest first' },
  { value: 'low', label: 'Lowest rating' },
  { value: 'high', label: 'Highest rating' },
];

const EMPTY = { search: '', type: 'all', status: 'all', rating: 'all', date: 'all', from: '', to: '' };

function inDate(f, filters) {
  if (filters.date === 'all') return true;
  const t = f.createdAt?.getTime();
  if (t == null) return false;
  const now = new Date();
  if (filters.date === 'today') return t >= new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
  if (filters.date === '7' || filters.date === '30') return Date.now() - t <= Number(filters.date) * DAY;
  const from = filters.from ? new Date(`${filters.from}T00:00`).getTime() : -Infinity;
  const to = filters.to ? new Date(`${filters.to}T00:00`).getTime() + DAY : Infinity;
  return t >= from && t < to;
}

export default function FeedbackPanel() {
  const { feedbackId } = useParams();
  const navigate = useNavigate();
  const [params] = useSearchParams();
  const { feedback, loading, error } = useFeedbackLive();
  const { users } = useUsers();

  const [filters, setFilters] = useState(() => ({
    ...EMPTY,
    status: params.get('status') ?? 'all',
    type: params.get('type') ?? 'all',
  }));
  const [sort, setSort] = useState('new');
  const [page, setPage] = useState(1);
  const [pageSize, setPageSize] = useState(25);
  const [toast, setToast] = useState('');

  useEffect(() => {
    if (!toast) return undefined;
    const t = setTimeout(() => setToast(''), 2600);
    return () => clearTimeout(t);
  }, [toast]);

  // The bell and dashboard link here with ?status=New; the Overview with ?type=bug.
  const linkedStatus = params.get('status');
  const linkedType = params.get('type');
  useEffect(() => {
    if (linkedStatus || linkedType) {
      setFilters((f) => ({ ...f, ...(linkedStatus ? { status: linkedStatus } : {}), ...(linkedType ? { type: linkedType } : {}) }));
      setPage(1);
    }
  }, [linkedStatus, linkedType]);

  const usersById = useMemo(() => new Map(users.map((u) => [u.id, u])), [users]);

  const statusCounts = useMemo(() => {
    const c = { all: feedback.length };
    FEEDBACK_STATUSES.forEach((s) => (c[s.key] = 0));
    feedback.forEach((f) => (c[f.status] += 1));
    return c;
  }, [feedback]);

  // Everything except the status filter, so the status counts follow the other filters.
  const base = useMemo(() => {
    const term = filters.search.trim().toLowerCase();
    return feedback.filter((f) => {
      if (filters.type !== 'all' && f.type !== filters.type) return false;
      if (filters.rating === 'none' && f.rating != null) return false;
      if (filters.rating === 'low' && !(f.rating != null && f.rating <= 2)) return false;
      if (/^[1-5]$/.test(filters.rating) && f.rating !== Number(filters.rating)) return false;
      if (!inDate(f, filters)) return false;
      if (!term) return true;
      const u = usersById.get(f.userId);
      return (
        f.title.toLowerCase().includes(term) ||
        f.message.toLowerCase().includes(term) ||
        f.userName.toLowerCase().includes(term) ||
        (u?.displayName ?? '').toLowerCase().includes(term) ||
        (u?.email ?? '').toLowerCase().includes(term) ||
        (f.relatedQuestName ?? '').toLowerCase().includes(term) ||
        (f.relatedLocationName ?? '').toLowerCase().includes(term)
      );
    });
  }, [feedback, filters, usersById]);

  const rows = useMemo(() => {
    const list = filters.status === 'all' ? [...base] : base.filter((f) => f.status === filters.status);
    const t = (f) => f.createdAt?.getTime() ?? 0;
    if (sort === 'old') list.sort((a, b) => t(a) - t(b));
    else if (sort === 'low') list.sort((a, b) => (a.rating ?? 6) - (b.rating ?? 6) || t(b) - t(a));
    else if (sort === 'high') list.sort((a, b) => (b.rating ?? 0) - (a.rating ?? 0) || t(b) - t(a));
    return list;
  }, [base, filters.status, sort]);

  const filteredCounts = useMemo(() => {
    const c = { all: base.length };
    FEEDBACK_STATUSES.forEach((s) => (c[s.key] = 0));
    base.forEach((f) => (c[f.status] += 1));
    return c;
  }, [base]);

  const pages = Math.max(1, Math.ceil(rows.length / pageSize));
  const current = Math.min(page, pages);
  const start = (current - 1) * pageSize;
  const shown = rows.slice(start, start + pageSize);
  const avg = averageRating(rows);
  const filtersActive = Object.keys(EMPTY).some((k) => k !== 'status' && filters[k] !== EMPTY[k]);

  const set = (key) => (value) => {
    setFilters((f) => ({ ...f, [key]: value }));
    setPage(1);
  };

  function handleExport() {
    const csv = toCsv(rows, [
      { label: 'Submitted', value: (f) => csvDateTime(f.createdAt) },
      { label: 'Status', value: (f) => f.status },
      { label: 'Category', value: (f) => feedbackTypeOf(f.type).label },
      { label: 'Title', value: (f) => f.title },
      { label: 'Message', value: (f) => f.message },
      { label: 'Rating', value: (f) => f.rating ?? '' },
      { label: 'Player', value: (f) => usersById.get(f.userId)?.displayName ?? f.userName },
      { label: 'Email', value: (f) => usersById.get(f.userId)?.email ?? '' },
      { label: 'Account type', value: (f) => (f.userType === 'student' ? 'Student' : 'External') },
      { label: 'Related quest', value: (f) => f.relatedQuestName ?? '' },
      { label: 'Related location', value: (f) => f.relatedLocationName ?? '' },
      { label: 'Replies', value: (f) => f.replies.length },
    ]);
    downloadCsv(`umsquest-feedback-${fileDate()}.csv`, csv);
    setToast(`Exported ${fmt(rows.length)} feedback ${rows.length === 1 ? 'item' : 'items'}`);
  }

  const qs = params.toString() ? `?${params}` : '';
  const open = (id) => navigate({ pathname: `/insights/feedback/${id}`, search: qs });
  const close = () => navigate({ pathname: '/insights', search: qs });
  const selected = feedbackId ? feedback.find((f) => f.id === feedbackId) : null;

  return (
    <>
      <section className="panel">
        <div className="panel-head lb-panel-head">
          <div className="panel-head-title">
            <h3>Feedback</h3>
            {!loading && (
              <span className="pill">{rows.length !== feedback.length ? `${fmt(rows.length)} of ${fmt(feedback.length)}` : fmt(feedback.length)}</span>
            )}
          </div>
          <div className="lb-head-actions">
            {avg != null && (
              <span className="lb-updated">
                Avg. rating <strong className="fb-avg">★ {avg.toFixed(1)}</strong>
              </span>
            )}
            <button type="button" className="btn btn-primary" onClick={handleExport} disabled={loading || rows.length === 0}>
              <span aria-hidden>⤓</span> Export CSV
            </button>
          </div>
        </div>

        <div className="fb-status-tabs" role="tablist">
          {[{ key: 'all', label: 'All' }, ...FEEDBACK_STATUSES].map((s) => (
            <button
              key={s.key}
              type="button"
              role="tab"
              aria-selected={filters.status === s.key}
              className={`${filters.status === s.key ? 'on' : ''} ${s.key === 'New' && statusCounts.New > 0 ? 'alert' : ''}`}
              onClick={() => set('status')(s.key)}
            >
              {s.label}
              <span>{fmt(filtersActive ? filteredCounts[s.key] : statusCounts[s.key])}</span>
            </button>
          ))}
        </div>

        <div className="toolbar">
          <label className="search-box">
            <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" aria-hidden>
              <circle cx="11" cy="11" r="7" />
              <path d="m20 20-3.5-3.5" />
            </svg>
            <input
              type="search"
              placeholder="Search messages, players, quests or locations"
              value={filters.search}
              onChange={(e) => set('search')(e.target.value)}
            />
          </label>
          <div className="toolbar-filters">
            <select className="select" value={filters.type} onChange={(e) => set('type')(e.target.value)} aria-label="Type">
              <option value="all">All types</option>
              {FEEDBACK_TYPES.map((t) => (
                <option key={t.key} value={t.key}>
                  {t.icon} {t.label}
                </option>
              ))}
            </select>
            <select className="select" value={filters.rating} onChange={(e) => set('rating')(e.target.value)} aria-label="Rating">
              {RATINGS.map((o) => (
                <option key={o.value} value={o.value}>
                  {o.label}
                </option>
              ))}
            </select>
            <select className="select" value={filters.date} onChange={(e) => set('date')(e.target.value)} aria-label="Date">
              {DATES.map((o) => (
                <option key={o.value} value={o.value}>
                  {o.label}
                </option>
              ))}
            </select>
            <select className="select" value={sort} onChange={(e) => setSort(e.target.value)} aria-label="Sort">
              {SORTS.map((o) => (
                <option key={o.value} value={o.value}>
                  {o.label}
                </option>
              ))}
            </select>
          </div>
        </div>
        {(filters.date === 'custom' || filtersActive) && (
          <div className="lb-range">
            {filters.date === 'custom' && (
              <div className="lb-points-range fb-dates">
                <span>From</span>
                <input type="date" value={filters.from} onChange={(e) => set('from')(e.target.value)} aria-label="From date" />
                <i>–</i>
                <input type="date" value={filters.to} onChange={(e) => set('to')(e.target.value)} aria-label="To date" />
              </div>
            )}
            {filtersActive && (
              <button
                type="button"
                className="link-btn lb-clear"
                onClick={() => {
                  setFilters((f) => ({ ...EMPTY, status: f.status }));
                  setPage(1);
                }}
              >
                Clear filters
              </button>
            )}
          </div>
        )}

        {error ? (
          <p className="empty">Could not load feedback ({error.code}). Check that the Firestore rules are published.</p>
        ) : loading ? (
          <p className="empty">Loading feedback…</p>
        ) : rows.length === 0 ? (
          <p className="empty">
            {feedback.length === 0
              ? 'No feedback yet. Players send it from Settings → Feedback in the app.'
              : filters.status === 'New' && !filtersActive
                ? 'Nothing new. All caught up!'
                : 'No feedback matches these filters.'}
          </p>
        ) : (
          <>
            <div className="fb-table" role="table" aria-label="Feedback">
              <div className="fb-head" role="row">
                <span role="columnheader">Feedback</span>
                <span role="columnheader">Category</span>
                <span role="columnheader">Player</span>
                <span role="columnheader">Rating</span>
                <span role="columnheader">Date</span>
                <span role="columnheader">Status</span>
              </div>
              {shown.map((f) => {
                const t = feedbackTypeOf(f.type);
                const u = usersById.get(f.userId);
                return (
                  <button
                    key={f.id}
                    type="button"
                    role="row"
                    className={`fb-row ${f.id === feedbackId ? 'selected' : ''} ${f.status === 'New' ? 'unread' : ''}`}
                    onClick={() => open(f.id)}
                  >
                    <span className="fb-cell-main" role="cell">
                      <strong>{f.title}</strong>
                      <small>
                        {f.hasTitle ? f.message.replace(/\s+/g, ' ') : f.relatedQuestName || f.relatedLocationName || ' '}
                      </small>
                    </span>
                    <span className="fb-cell-cat" role="cell">
                      <span className="fb-cat" style={{ '--cat': t.color }}>
                        {t.icon} {t.short}
                      </span>
                    </span>
                    <span className="fb-cell-user" role="cell">
                      <span>{u?.displayName ?? f.userName}</span>
                      <TypeChip type={f.userType} />
                    </span>
                    <span className="fb-cell-rating" role="cell">
                      <Stars value={f.rating} />
                    </span>
                    <span className="fb-cell-date" role="cell" title={f.createdAt?.toLocaleString('en-MY')}>
                      {timeAgo(f.createdAt)}
                    </span>
                    <span className="fb-cell-status" role="cell">
                      <FeedbackStatusChip status={f.status} />
                      {f.replies.length > 0 && <i title="Replied">↩</i>}
                    </span>
                  </button>
                );
              })}
            </div>
            <Pager
              start={start}
              shown={shown.length}
              total={rows.length}
              page={current}
              pages={pages}
              onPage={setPage}
              pageSize={pageSize}
              onPageSize={(n) => {
                setPageSize(n);
                setPage(1);
              }}
              unit="items"
            />
          </>
        )}
      </section>

      {feedbackId && (
        <FeedbackDetailDrawer
          feedback={selected}
          loading={loading}
          user={selected ? usersById.get(selected.userId) : null}
          otherCount={selected ? feedback.filter((f) => f.userId === selected.userId && f.id !== selected.id).length : 0}
          onSearchUser={(name) => {
            setFilters({ ...EMPTY, search: name });
            setPage(1);
            close();
          }}
          onClose={close}
          onToast={setToast}
        />
      )}

      {toast && (
        <div className="toast page-toast" role="status">
          {toast}
        </div>
      )}
    </>
  );
}
