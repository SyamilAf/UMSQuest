import { useEffect, useMemo, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { EventIcon, PhaseChip } from './LeaderboardBits';
import { BmMissingChip } from './LangBits';
import { BM_FILTERS, bmMissing } from '../data/translations';
import { ELIGIBILITY, eligibilityOf, phaseOf, rangeText, scoringOf, useEventsLive, whenText } from '../data/leaderboardEvents';

const fmt = (n) => (n ?? 0).toLocaleString('en-MY');

const FILTERS = [
  { value: 'all', label: 'All' },
  { value: 'live', label: 'Live' },
  { value: 'upcoming', label: 'Upcoming' },
  { value: 'ended', label: 'Ended' },
  { value: 'draft', label: 'Draft' },
];
const PHASE_ORDER = { live: 0, ended: 1, upcoming: 2, draft: 3, finished: 4 };

/** Re-renders every minute so Live / Upcoming / Ended stay correct. */
export function useNow(ms = 60_000) {
  const [now, setNow] = useState(() => Date.now());
  useEffect(() => {
    const t = setInterval(() => setNow(Date.now()), ms);
    return () => clearInterval(t);
  }, [ms]);
  return now;
}

export default function LeaderboardEventsPanel() {
  const navigate = useNavigate();
  const { events, loading, error } = useEventsLive();
  const now = useNow();
  const [search, setSearch] = useState('');
  const [filter, setFilter] = useState('all');
  const [who, setWho] = useState('all');
  const [bmFilter, setBmFilter] = useState('all');

  const withPhase = useMemo(() => events.map((e) => ({ ...e, phase: phaseOf(e, now) })), [events, now]);

  const counts = useMemo(() => {
    const live = withPhase.filter((e) => e.phase === 'live');
    return {
      live: live.length,
      upcoming: withPhase.filter((e) => e.phase === 'upcoming').length,
      ended: withPhase.filter((e) => e.phase === 'ended' || e.phase === 'finished').length,
      players: live.reduce((s, e) => s + (e.participants ?? 0), 0),
    };
  }, [withPhase]);

  const rows = useMemo(() => {
    const term = search.trim().toLowerCase();
    return withPhase
      .filter((e) => {
        if (filter === 'ended' && !(e.phase === 'ended' || e.phase === 'finished')) return false;
        if (['live', 'upcoming', 'draft'].includes(filter) && e.phase !== filter) return false;
        if (who !== 'all' && e.eligibility !== who) return false;
        if (bmFilter === 'missing' && !bmMissing(e)) return false;
        return !term || e.name.toLowerCase().includes(term) || e.description.toLowerCase().includes(term);
      })
      .sort((a, b) => {
        const p = PHASE_ORDER[a.phase] - PHASE_ORDER[b.phase];
        if (p) return p;
        // Upcoming: soonest first. Everything else: most recent first.
        if (a.phase === 'upcoming') return (a.startAt?.getTime() ?? 0) - (b.startAt?.getTime() ?? 0);
        return (b.endAt?.getTime() ?? 0) - (a.endAt?.getTime() ?? 0);
      });
  }, [withPhase, search, filter, who, bmFilter]);

  const filtersActive = search || filter !== 'all' || who !== 'all' || bmFilter !== 'all';
  const bmMissingCount = useMemo(() => events.filter((e) => bmMissing(e)).length, [events]);

  return (
    <>
      <section className="stat-grid">
        <div className="stat-card static">
          <span className="stat-icon">🟢</span>
          <span className="stat-label">Live Now</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.live)}</strong>
          <span className="stat-sub">Seasonal leaderboards running</span>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">👥</span>
          <span className="stat-label">Players Competing</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.players)}</strong>
          <span className="stat-sub">Across live leaderboards</span>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">⏳</span>
          <span className="stat-label">Upcoming</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.upcoming)}</strong>
          <span className="stat-sub">Published, not started yet</span>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">🏁</span>
          <span className="stat-label">Ended</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.ended)}</strong>
          <span className="stat-sub">Results kept for history</span>
        </div>
      </section>

      <section className="panel">
        <div className="panel-head lb-panel-head">
          <div className="panel-head-title">
            <h3>Seasonal Leaderboards</h3>
            {!loading && <span className="pill">{filtersActive ? `${fmt(rows.length)} of ${fmt(events.length)}` : fmt(events.length)}</span>}
          </div>
          <Link to="/leaderboard/events/new" className="btn btn-primary">
            <span aria-hidden>＋</span> Create Leaderboard
          </Link>
        </div>

        <div className="toolbar">
          <label className="search-box">
            <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" aria-hidden>
              <circle cx="11" cy="11" r="7" />
              <path d="m20 20-3.5-3.5" />
            </svg>
            <input type="search" placeholder="Search leaderboards" value={search} onChange={(e) => setSearch(e.target.value)} />
          </label>
          <div className="toolbar-filters">
            <div className="segmented" role="tablist">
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
            <select className="select" value={who} onChange={(e) => setWho(e.target.value)}>
              <option value="all">Any eligibility</option>
              {ELIGIBILITY.map((o) => (
                <option key={o.key} value={o.key}>
                  {o.label}
                </option>
              ))}
            </select>
            <select className="select" value={bmFilter} onChange={(e) => setBmFilter(e.target.value)} aria-label="Bahasa Melayu">
              {BM_FILTERS.map((o) => (
                <option key={o.value} value={o.value}>
                  {o.value === 'missing' ? `${o.label} (${fmt(bmMissingCount)})` : o.label}
                </option>
              ))}
            </select>
          </div>
        </div>

        {error ? (
          <p className="empty">Could not load seasonal leaderboards ({error.code}). Check that the latest Firestore rules are published.</p>
        ) : loading ? (
          <p className="empty">Loading…</p>
        ) : rows.length === 0 ? (
          <p className="empty">
            {events.length === 0 ? 'No seasonal leaderboards yet. Create the first one.' : 'No leaderboards match these filters.'}
          </p>
        ) : (
          <ul className="loc-list">
            {rows.map((e) => {
              const scoring = scoringOf(e.scoring);
              const started = e.phase !== 'draft' && e.phase !== 'upcoming';
              return (
                <li key={e.id}>
                  <button type="button" className="loc-row" onClick={() => navigate(`/leaderboard/events/${e.id}`)}>
                    <EventIcon icon={e.icon} size={60} />
                    <span className="loc-row-body">
                      <strong>
                        {e.name}
                        {e.season > 1 && <small className="lb-season"> · Season {e.season}</small>}
                      </strong>
                      <span className="loc-row-cat">
                        {scoring.icon} {scoring.short} · {eligibilityOf(e.eligibility).short}
                      </span>
                      <span className="loc-row-tags">
                        <PhaseChip phase={e.phase} />
                        {e.prizeEnabled && <span className="chip chip-tag">🎁 Top {e.prizeTopN} prize</span>}
                        {e.autoRepeat && <span className="chip chip-tag">↻ Repeats {e.duration === 'weekly' ? 'weekly' : 'monthly'}</span>}
                        {bmMissing(e) && <BmMissingChip />}
                      </span>
                      <span className="quest-row-meta">
                        {rangeText(e.startAt, e.endAt)}
                        {whenText(e, now) && ` · ${whenText(e, now)}`}
                        {started && e.participants != null && ` · ${fmt(e.participants)} ${e.participants === 1 ? 'player' : 'players'}`}
                        {started && e.leaderName && e.topScore > 0 && ` · ${e.phase === 'finished' ? 'Winner' : 'Leading'}: ${e.leaderName}`}
                      </span>
                    </span>
                    <span className="module-arrow">›</span>
                  </button>
                </li>
              );
            })}
          </ul>
        )}
      </section>
    </>
  );
}
