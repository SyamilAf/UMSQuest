import { useEffect, useMemo, useState } from 'react';
import { useNavigate, useParams, useSearchParams } from 'react-router-dom';
import LeaderboardEventsPanel from '../components/LeaderboardEventsPanel';
import LeaderboardPlayerDrawer from '../components/LeaderboardPlayerDrawer';
import { Pager, RankRow } from '../components/LeaderboardBits';
import { BOARDS, PERIODS, boardStats, useLeaderboards } from '../data/leaderboardData';
import { csvDateTime, downloadCsv, fileDate, toCsv } from '../utils/csv';

const fmt = (n) => (n ?? 0).toLocaleString('en-MY');
const DAY = 24 * 60 * 60 * 1000;

const SORTS = [
  { value: 'rank', label: 'Highest points' },
  { value: 'low', label: 'Lowest points' },
  { value: 'quests', label: 'Most quests' },
  { value: 'level', label: 'Highest level' },
  { value: 'recent', label: 'Recently active' },
  { value: 'name', label: 'Name A–Z' },
];
const RANK_RANGES = [
  { value: 0, label: 'All' },
  { value: 10, label: 'Top 10' },
  { value: 50, label: 'Top 50' },
  { value: 100, label: 'Top 100' },
];
const TYPES = [
  { value: 'all', label: 'All' },
  { value: 'student', label: 'Students' },
  { value: 'external', label: 'External' },
];
const ACTIVITY = [
  { value: 'all', label: 'Any activity' },
  { value: '7', label: 'Active in the last 7 days' },
  { value: '30', label: 'Active in the last 30 days' },
  { value: 'idle', label: 'Not active for 30+ days' },
];

function activeAgo(d) {
  if (!d) return null;
  const days = Math.floor((Date.now() - d.getTime()) / DAY);
  if (days <= 0) return 'active today';
  if (days === 1) return 'active yesterday';
  if (days < 14) return `active ${days} days ago`;
  if (days < 60) return `active ${Math.floor(days / 7)} weeks ago`;
  return `active ${d.toLocaleDateString('en-MY', { day: 'numeric', month: 'short', year: 'numeric' })}`;
}

const timeOnly = (d) => d?.toLocaleTimeString('en-MY', { hour: '2-digit', minute: '2-digit' }) ?? '';

/** Everything except the rank range and the sort order. */
function applyFilters(list, f, board) {
  const term = f.search.trim().toLowerCase();
  const min = f.minPts === '' ? null : Number(f.minPts);
  const max = f.maxPts === '' ? null : Number(f.maxPts);
  const now = Date.now();
  return list.filter((p) => {
    if (board === 'general' && f.type !== 'all' && p.userType !== f.type) return false;
    if (board === 'student' && f.faculty !== 'all' && (p.faculty ?? '') !== f.faculty) return false;
    if (min != null && p.score < min) return false;
    if (max != null && p.score > max) return false;
    if (f.activity !== 'all') {
      const age = p.updatedAt ? now - p.updatedAt.getTime() : Infinity;
      if (f.activity === 'idle' ? age < 30 * DAY : age > Number(f.activity) * DAY) return false;
    }
    if (!term) return true;
    return (
      p.name.toLowerCase().includes(term) ||
      (p.email ?? '').toLowerCase().includes(term) ||
      (p.studentId ?? '').toLowerCase().includes(term)
    );
  });
}

function sortRows(list, sort) {
  if (sort === 'rank') return list; // already in rank order
  const rows = [...list];
  const by = {
    low: (a, b) => a.score - b.score || a.name.localeCompare(b.name),
    quests: (a, b) => (b.quests ?? -1) - (a.quests ?? -1) || a.rank - b.rank,
    level: (a, b) => b.level - a.level || a.rank - b.rank,
    recent: (a, b) => (b.updatedAt?.getTime() ?? 0) - (a.updatedAt?.getTime() ?? 0),
    name: (a, b) => a.name.localeCompare(b.name),
  }[sort];
  return rows.sort(by);
}

const TABS = [
  { key: 'general', label: 'General', icon: '🌏' },
  { key: 'student', label: 'Student', icon: '🎓' },
  { key: 'events', label: 'Seasonal', icon: '🗓️' },
];

const EMPTY_FILTERS = {
  search: '',
  type: 'all',
  faculty: 'all',
  activity: 'all',
  minPts: '',
  maxPts: '',
};

export default function LeaderboardPage() {
  const { userId } = useParams();
  const navigate = useNavigate();
  const [params, setParams] = useSearchParams();
  const tab = ['student', 'events'].includes(params.get('board')) ? params.get('board') : 'general';
  const board = tab === 'student' ? 'student' : 'general';
  const boardInfo = BOARDS.find((b) => b.key === board);
  const [period, setPeriod] = useState('all');
  const lb = useLeaderboards(period);
  const ranked = lb[board];

  const [filters, setFilters] = useState(EMPTY_FILTERS);
  const [sort, setSort] = useState('rank');
  const [rankRange, setRankRange] = useState(0);
  const [pageSize, setPageSize] = useState(25);
  const [page, setPage] = useState(1);
  const [jump, setJump] = useState('');
  const [highlight, setHighlight] = useState(null);
  const [toast, setToast] = useState('');

  useEffect(() => {
    if (!toast) return undefined;
    const t = setTimeout(() => setToast(''), 2600);
    return () => clearTimeout(t);
  }, [toast]);

  const stats = useMemo(() => boardStats(ranked), [ranked]);
  // Weekly and monthly use fixed periods (Monday to Sunday, calendar month).
  const periodLabel = board === 'general' && period !== 'all' ? PERIODS.find((p) => p.key === period).label : null;

  const faculties = useMemo(
    () => [...new Set(lb.student.map((p) => p.faculty).filter(Boolean))].sort((a, b) => a.localeCompare(b)),
    [lb.student],
  );

  const base = useMemo(() => applyFilters(ranked, filters, board), [ranked, filters, board]);
  const rows = useMemo(
    () => sortRows(rankRange ? base.filter((p) => p.rank <= rankRange) : base, sort),
    [base, rankRange, sort],
  );

  const pages = Math.max(1, Math.ceil(rows.length / pageSize));
  const current = Math.min(page, pages);
  const start = (current - 1) * pageSize;
  const shown = rows.slice(start, start + pageSize);

  const filtersActive =
    rankRange !== 0 || Object.keys(EMPTY_FILTERS).some((k) => filters[k] !== EMPTY_FILTERS[k]);

  useEffect(() => {
    if (!highlight) return undefined;
    document.getElementById(`lb-row-${highlight}`)?.scrollIntoView({ block: 'center', behavior: 'smooth' });
    const t = setTimeout(() => setHighlight(null), 2400);
    return () => clearTimeout(t);
  }, [highlight, current]);

  const setFilter = (key) => (value) => {
    setFilters((f) => ({ ...f, [key]: value }));
    setPage(1);
  };

  function switchBoard(key) {
    const next = new URLSearchParams(params);
    if (key === 'general') next.delete('board');
    else next.set('board', key);
    setParams(next, { replace: true });
    setPage(1);
    setHighlight(null);
  }

  function clearFilters() {
    setFilters(EMPTY_FILTERS);
    setRankRange(0);
    setPage(1);
  }

  function handleJump(e) {
    e.preventDefault();
    const n = parseInt(jump, 10);
    if (!n || n < 1) return;
    // Rank order, keeping the search and filters but not the rank range.
    const index = base.findIndex((p) => p.rank >= n);
    if (index === -1) {
      setToast(
        filtersActive ? `No player at rank #${fmt(n)} or below with these filters` : `There are only ${fmt(ranked.length)} ranked players`,
      );
      return;
    }
    setSort('rank');
    setRankRange(0);
    setPage(Math.floor(index / pageSize) + 1);
    setHighlight(base[index].id);
    setJump('');
  }

  function handleExport() {
    const isStudentBoard = board === 'student';
    const csv = toCsv(rows, [
      { label: 'Rank', value: (p) => p.rank },
      { label: 'Name', value: (p) => p.name },
      { label: 'Email', value: (p) => p.email },
      { label: 'Account type', value: (p) => (p.userType === 'student' ? 'Student' : 'External') },
      { label: 'Student ID', value: (p) => p.studentId ?? '' },
      { label: 'Faculty', value: (p) => p.faculty ?? '' },
      { label: isStudentBoard ? 'Student points' : periodLabel ? `Points (${periodLabel.toLowerCase()})` : 'Total points', value: (p) => p.score },
      ...(isStudentBoard || periodLabel ? [{ label: 'Total points', value: (p) => p.totalPoints }] : []),
      ...(!isStudentBoard ? [{ label: 'Student points', value: (p) => (p.userType === 'student' ? p.studentPoints : '') }] : []),
      { label: 'Level', value: (p) => p.level },
      { label: 'Quests completed', value: (p) => p.quests ?? '' },
      { label: 'Last active', value: (p) => csvDateTime(p.updatedAt) },
    ]);
    downloadCsv(`umsquest-${board}-leaderboard${periodLabel ? `-${period === 'week' ? 'this-week' : 'this-month'}` : ''}-${fileDate()}.csv`, csv);
    setToast(`Exported ${fmt(rows.length)} ${rows.length === 1 ? 'player' : 'players'}`);
  }

  async function handleRefresh() {
    await lb.refresh();
    setToast('Rankings refreshed');
  }

  const openPlayer = (id) => navigate({ pathname: `/leaderboard/player/${id}`, search: params.toString() ? `?${params}` : '' });
  const closePlayer = () => navigate({ pathname: '/leaderboard', search: params.toString() ? `?${params}` : '' });

  const loading = lb.loading;
  const generalEntry = userId ? lb.generalAllTime.find((p) => p.id === userId) : null;
  const studentEntry = userId ? lb.student.find((p) => p.id === userId) : null;

  return (
    <div className="page-stack">
      <div className="segmented full lb-board-tabs" role="tablist">
        {TABS.map((b) => (
          <button
            key={b.key}
            type="button"
            role="tab"
            aria-selected={tab === b.key}
            className={tab === b.key ? 'on' : ''}
            onClick={() => switchBoard(b.key)}
          >
            {b.icon} {b.label}
          </button>
        ))}
      </div>

      {tab === 'events' ? (
        <LeaderboardEventsPanel />
      ) : (
        <>

      <section className="stat-grid">
        <div className="stat-card static">
          <span className="stat-icon">👥</span>
          <span className="stat-label">Ranked Users</span>
          <strong className="stat-value">{loading ? '—' : fmt(stats.ranked)}</strong>
          <span className="stat-sub">{board === 'student' ? 'Student accounts' : 'Students and external users'}</span>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">🏆</span>
          <span className="stat-label">Top Score</span>
          <strong className="stat-value">{loading ? '—' : fmt(stats.top?.score ?? 0)}</strong>
          <span className="stat-sub">{stats.top ? stats.top.name : 'Points'}</span>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">⭐</span>
          <span className="stat-label">Overall Score</span>
          <strong className="stat-value">{loading ? '—' : fmt(stats.overall)}</strong>
          <span className="stat-sub">
            {board === 'student' ? 'Student points, all students' : `Points from all users${periodLabel ? `, ${periodLabel.toLowerCase()}` : ''}`}
          </span>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">📊</span>
          <span className="stat-label">Average Score</span>
          <strong className="stat-value">{loading ? '—' : fmt(stats.average)}</strong>
          <span className="stat-sub">Points per user</span>
        </div>
      </section>

      <section className="panel">
        <div className="panel-head lb-panel-head">
          <div className="panel-head-title">
            <h3>
              {boardInfo.title}
              {periodLabel && <small className="lb-season"> · {periodLabel}</small>}
            </h3>
            {!loading && (
              <span className="pill">{filtersActive ? `${fmt(rows.length)} of ${fmt(ranked.length)}` : fmt(ranked.length)}</span>
            )}
          </div>
          <div className="lb-head-actions">
            {lb.refreshedAt && <span className="lb-updated">Updated {timeOnly(lb.refreshedAt)}</span>}
            <button type="button" className="btn btn-ghost" onClick={handleRefresh} disabled={lb.refreshing}>
              <span aria-hidden className={lb.refreshing ? 'lb-spin' : ''}>
                ↻
              </span>
              {lb.refreshing ? 'Refreshing…' : 'Refresh'}
            </button>
            <button type="button" className="btn btn-primary" onClick={handleExport} disabled={loading || rows.length === 0}>
              <span aria-hidden>⤓</span> Export CSV
            </button>
          </div>
        </div>

        <div className="toolbar">
          <label className="search-box">
            <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" aria-hidden>
              <circle cx="11" cy="11" r="7" />
              <path d="m20 20-3.5-3.5" />
            </svg>
            <input
              type="search"
              placeholder="Search name, email or student ID"
              value={filters.search}
              onChange={(e) => setFilter('search')(e.target.value)}
            />
          </label>
          <div className="toolbar-filters">
            {board === 'general' && (
              <select
                className="select"
                value={period}
                onChange={(e) => {
                  setPeriod(e.target.value);
                  setPage(1);
                }}
                aria-label="Period"
              >
                {PERIODS.map((o) => (
                  <option key={o.key} value={o.key}>
                    {o.label}
                  </option>
                ))}
              </select>
            )}
            {board === 'general' ? (
              <div className="segmented" role="tablist">
                {TYPES.map((o) => (
                  <button
                    key={o.value}
                    type="button"
                    role="tab"
                    aria-selected={filters.type === o.value}
                    className={filters.type === o.value ? 'on' : ''}
                    onClick={() => setFilter('type')(o.value)}
                  >
                    {o.label}
                  </button>
                ))}
              </div>
            ) : (
              faculties.length > 0 && (
                <select className="select" value={filters.faculty} onChange={(e) => setFilter('faculty')(e.target.value)}>
                  <option value="all">All faculties</option>
                  {faculties.map((f) => (
                    <option key={f} value={f}>
                      {f}
                    </option>
                  ))}
                </select>
              )
            )}
            <select className="select" value={filters.activity} onChange={(e) => setFilter('activity')(e.target.value)}>
              {ACTIVITY.map((o) => (
                <option key={o.value} value={o.value}>
                  {o.label}
                </option>
              ))}
            </select>
            <select
              className="select"
              value={sort}
              onChange={(e) => {
                setSort(e.target.value);
                setPage(1);
              }}
            >
              {SORTS.map((o) => (
                <option key={o.value} value={o.value}>
                  {o.label}
                </option>
              ))}
            </select>
          </div>
        </div>

        <div className="lb-range">
          <div className="segmented" role="tablist" aria-label="Rank range">
            {RANK_RANGES.map((o) => (
              <button
                key={o.value}
                type="button"
                role="tab"
                aria-selected={rankRange === o.value}
                className={rankRange === o.value ? 'on' : ''}
                onClick={() => {
                  setRankRange(o.value);
                  setPage(1);
                }}
              >
                {o.label}
              </button>
            ))}
          </div>
          <div className="lb-points-range">
            <span>Points</span>
            <input
              type="number"
              min="0"
              inputMode="numeric"
              placeholder="Min"
              value={filters.minPts}
              onChange={(e) => setFilter('minPts')(e.target.value)}
              aria-label="Minimum points"
            />
            <i>–</i>
            <input
              type="number"
              min="0"
              inputMode="numeric"
              placeholder="Max"
              value={filters.maxPts}
              onChange={(e) => setFilter('maxPts')(e.target.value)}
              aria-label="Maximum points"
            />
          </div>
          <form className="lb-jump" onSubmit={handleJump}>
            <span>Jump to rank</span>
            <input
              type="number"
              min="1"
              inputMode="numeric"
              placeholder="#"
              value={jump}
              onChange={(e) => setJump(e.target.value)}
              aria-label="Rank number"
            />
            <button type="submit" className="btn btn-ghost" disabled={!jump}>
              Go
            </button>
          </form>
          {filtersActive && (
            <button type="button" className="link-btn lb-clear" onClick={clearFilters}>
              Clear filters
            </button>
          )}
        </div>

        {lb.error ? (
          <p className="empty">Could not load the leaderboard ({lb.error.code}). Check that the Firestore rules are published.</p>
        ) : loading ? (
          <p className="empty">Loading rankings…</p>
        ) : rows.length === 0 ? (
          <p className="empty">
            {ranked.length === 0
              ? board === 'student'
                ? 'No students on the leaderboard yet.'
                : periodLabel
                  ? `No points earned ${periodLabel.toLowerCase()} yet.`
                  : 'No players on the leaderboard yet.'
              : 'No players match these filters.'}
          </p>
        ) : (
          <>
            <ol className="lb-list">
              {shown.map((p) => (
                <RankRow
                  key={p.id}
                  id={p.id}
                  rank={p.rank}
                  name={p.name}
                  photoBase64={p.photoBase64}
                  score={p.score}
                  selected={p.id === userId}
                  flash={p.id === highlight}
                  onClick={() => openPlayer(p.id)}
                  meta={[
                    board === 'student' ? p.faculty || 'Student' : p.userType === 'student' ? 'Student' : 'External',
                    p.quests != null && `${fmt(p.quests)} ${p.quests === 1 ? 'quest' : 'quests'}`,
                    `Lv ${p.level}`,
                    (board === 'student' || periodLabel) && `${fmt(p.totalPoints)} total points`,
                    activeAgo(p.updatedAt),
                  ]}
                />
              ))}
            </ol>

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
            />
          </>
        )}
      </section>
        </>
      )}

      {userId && (
        <LeaderboardPlayerDrawer
          userId={userId}
          player={generalEntry}
          ranks={[
            generalEntry && { key: 'general', label: 'General', icon: '🌏', rank: generalEntry.rank },
            studentEntry && { key: 'student', label: 'Student', icon: '🎓', rank: studentEntry.rank },
          ].filter(Boolean)}
          loading={loading}
          onClose={closePlayer}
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
