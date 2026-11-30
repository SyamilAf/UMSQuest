import { useEffect, useMemo, useState } from 'react';
import { Link, useLocation, useNavigate, useParams } from 'react-router-dom';
import { useAuth } from '../auth/AuthContext';
import ConfirmDialog from '../components/ConfirmDialog';
import LeaderboardPlayerDrawer from '../components/LeaderboardPlayerDrawer';
import { EventIcon, Pager, PhaseChip, RankRow } from '../components/LeaderboardBits';
import { useNow } from '../components/LeaderboardEventsPanel';
import { boardStats } from '../data/leaderboardData';
import { deleteEvent, setEventStatus } from '../data/leaderboardEventActions';
import { endEventNow, finalizeEvent, refreshEvent } from '../data/leaderboardEventEngine';
import {
  eligibilityOf,
  eventIssue,
  eventTypeOf,
  lengthText,
  phaseOf,
  prizeText,
  rangeText,
  scoringOf,
  useEventResults,
  useEventsLive,
  whenText,
} from '../data/leaderboardEvents';
import { useCatalog, useUsers } from '../data/usersData';
import { csvDateTime, downloadCsv, fileDate, toCsv } from '../utils/csv';

const fmt = (n) => (n ?? 0).toLocaleString('en-MY');
const timeOnly = (d) => d?.toLocaleTimeString('en-MY', { hour: '2-digit', minute: '2-digit' }) ?? '';
const dateTime = (d) =>
  d ? d.toLocaleString('en-MY', { day: 'numeric', month: 'short', year: 'numeric', hour: 'numeric', minute: '2-digit' }) : '—';
const reached = (d) =>
  d ? `reached ${d.toLocaleString('en-MY', { day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit' })}` : null;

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

export default function LeaderboardEventPage() {
  const { eventId, userId } = useParams();
  const navigate = useNavigate();
  const { user: admin } = useAuth();
  const { events, loading } = useEventsLive();
  const { results, loading: resultsLoading } = useEventResults(eventId);
  const { users } = useUsers();
  const catalog = useCatalog();
  const now = useNow();

  const [search, setSearch] = useState('');
  const [type, setType] = useState('all');
  const [rankRange, setRankRange] = useState(0);
  const [page, setPage] = useState(1);
  const [pageSize, setPageSize] = useState(25);
  const [jump, setJump] = useState('');
  const [highlight, setHighlight] = useState(null);
  const [busy, setBusy] = useState('');
  const [confirm, setConfirm] = useState(null);
  const routerLocation = useLocation();
  const [toast, setToast] = useState(routerLocation.state?.toast ?? '');

  useEffect(() => {
    if (routerLocation.state?.toast) navigate(routerLocation.pathname, { replace: true, state: null });
  }, []); // eslint-disable-line react-hooks/exhaustive-deps

  useEffect(() => {
    if (!toast) return undefined;
    const t = setTimeout(() => setToast(''), 2800);
    return () => clearTimeout(t);
  }, [toast]);

  useEffect(() => {
    if (!highlight) return undefined;
    document.getElementById(`lb-row-${highlight}`)?.scrollIntoView({ block: 'center', behavior: 'smooth' });
    const t = setTimeout(() => setHighlight(null), 2400);
    return () => clearTimeout(t);
  }, [highlight, page]);

  const event = events.find((e) => e.id === eventId) ?? null;
  const phase = event ? phaseOf(event, now) : null;
  const scoring = event ? scoringOf(event.scoring) : null;
  const usersById = useMemo(() => new Map(users.map((u) => [u.id, u])), [users]);

  const ranked = useMemo(
    () =>
      (results?.rows ?? []).map((r) => {
        const u = usersById.get(r.userId);
        return { ...r, id: r.userId, name: u?.displayName ?? r.name, photoBase64: u?.photoBase64 ?? null };
      }),
    [results, usersById],
  );
  const stats = useMemo(() => boardStats(ranked), [ranked]);

  const base = useMemo(() => {
    const term = search.trim().toLowerCase();
    return ranked.filter((p) => {
      if (type !== 'all' && p.userType !== type) return false;
      if (!term) return true;
      const u = usersById.get(p.id);
      return (
        p.name.toLowerCase().includes(term) ||
        (u?.email ?? '').toLowerCase().includes(term) ||
        (u?.studentId ?? '').toLowerCase().includes(term)
      );
    });
  }, [ranked, search, type, usersById]);
  const rows = rankRange ? base.filter((p) => p.rank <= rankRange) : base;
  const pages = Math.max(1, Math.ceil(rows.length / pageSize));
  const current = Math.min(page, pages);
  const start = (current - 1) * pageSize;
  const shown = rows.slice(start, start + pageSize);

  if (!event) {
    return (
      <div className="page-stack">
        <Link to="/leaderboard?board=events" className="back-link">
          ← Seasonal leaderboards
        </Link>
        <section className="panel">
          <p className="empty">{loading ? 'Loading…' : 'This leaderboard could not be found. It may have been deleted.'}</p>
        </section>
      </div>
    );
  }

  const questsById = catalog.quests;
  const challengeNames = event.questIds.map((id) => questsById[id]?.name ?? 'Removed quest');
  const prize = prizeText(event, catalog);
  const started = phase === 'live' || phase === 'ended' || phase === 'finished';
  const canRefresh = phase === 'live' || phase === 'ended';
  const adminId = admin?.uid ?? null;
  const backTo = '/leaderboard?board=events';

  async function run(kind, fn, done) {
    setBusy(kind);
    try {
      const out = await fn();
      if (done) setToast(typeof done === 'function' ? done(out) : done);
    } catch (err) {
      console.warn(`[event ${kind}]`, err);
      setToast(err.code === 'permission-denied' ? 'Not allowed. Check that the latest Firestore rules are published.' : 'Something went wrong. Try again.');
    } finally {
      setBusy('');
    }
  }

  function handlePublish() {
    const issue = eventIssue(event, { now });
    if (issue) {
      setToast(`${issue} Opening the editor…`);
      setTimeout(() => navigate(`/leaderboard/events/${event.id}/edit`), 900);
      return;
    }
    run('publish', () => setEventStatus(event.id, 'published', adminId), 'Published. Players can see it in the app.');
  }

  function handleJump(e) {
    e.preventDefault();
    const n = parseInt(jump, 10);
    if (!n || n < 1) return;
    const index = base.findIndex((p) => p.rank >= n);
    if (index === -1) {
      setToast(`There are only ${fmt(ranked.length)} players on this leaderboard`);
      return;
    }
    setRankRange(0);
    setPage(Math.floor(index / pageSize) + 1);
    setHighlight(base[index].id);
    setJump('');
  }

  function handleExport() {
    const csv = toCsv(rows, [
      { label: 'Rank', value: (p) => p.rank },
      { label: 'Name', value: (p) => p.name },
      { label: 'Email', value: (p) => usersById.get(p.id)?.email ?? '' },
      { label: 'Account type', value: (p) => (p.userType === 'student' ? 'Student' : 'External') },
      { label: 'Student ID', value: (p) => usersById.get(p.id)?.studentId ?? '' },
      { label: `Score (${scoring.unit})`, value: (p) => p.score },
      { label: 'Quests completed', value: (p) => p.quests },
      { label: 'Points earned', value: (p) => p.points },
      { label: 'Reached score at', value: (p) => csvDateTime(p.reachedAt) },
    ]);
    const slug = event.name.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
    downloadCsv(`umsquest-${slug || 'event'}${event.season > 1 ? `-season-${event.season}` : ''}-${fileDate()}.csv`, csv);
    setToast(`Exported ${fmt(rows.length)} ${rows.length === 1 ? 'player' : 'players'}`);
  }

  const openPlayer = (id) => navigate(`/leaderboard/events/${event.id}/player/${id}`);
  const closePlayer = () => navigate(`/leaderboard/events/${event.id}`);
  const selectedRow = userId ? ranked.find((p) => p.id === userId) : null;
  const selectedUser = userId ? usersById.get(userId) : null;

  return (
    <div className="page-stack">
      <Link to={backTo} className="back-link">
        ← Seasonal leaderboards
      </Link>

      <section className="panel lb-event-head">
        <EventIcon icon={event.icon} size={76} />
        <div className="lb-event-title">
          <h2>
            {event.name}
            {event.season > 1 && <small> · Season {event.season}</small>}
          </h2>
          <div className="drawer-chips">
            <PhaseChip phase={phase} />
            <span className="chip chip-tag">{eventTypeOf(event.type).label}</span>
            {whenText(event, now) && <span className="lb-when">{whenText(event, now)}</span>}
          </div>
          {event.description && <p className="lb-event-desc">{event.description}</p>}
        </div>
        <div className="drawer-actions lb-event-actions">
          {phase !== 'finished' && (
            <Link to={`/leaderboard/events/${event.id}/edit`} className="btn btn-ghost">
              Edit
            </Link>
          )}
          {phase === 'finished' && (
            <Link to={`/leaderboard/events/${event.id}/edit`} className="btn btn-ghost">
              Edit details
            </Link>
          )}
          {phase === 'draft' && (
            <button type="button" className="btn btn-primary" onClick={handlePublish} disabled={!!busy}>
              {busy === 'publish' ? 'Publishing…' : 'Publish'}
            </button>
          )}
          {phase === 'upcoming' && (
            <button
              type="button"
              className="btn btn-ghost"
              disabled={!!busy}
              onClick={() => run('draft', () => setEventStatus(event.id, 'draft', adminId), 'Moved back to drafts')}
            >
              Move to drafts
            </button>
          )}
          {phase === 'live' && (
            <button type="button" className="btn btn-danger-outline" onClick={() => setConfirm('end')} disabled={!!busy}>
              End now
            </button>
          )}
          {phase === 'ended' && (
            <button
              type="button"
              className="btn btn-primary"
              disabled={!!busy}
              onClick={() =>
                run('final', () => finalizeEvent(event.id, adminId), (out) => (out ? 'Final results saved' : 'Already being saved by another admin'))
              }
            >
              {busy === 'final' ? 'Saving…' : 'Save final results'}
            </button>
          )}
          {(phase === 'ended' || phase === 'finished') && (
            <Link to={`/leaderboard/events/new?from=${event.id}`} className="btn btn-ghost">
              Run again
            </Link>
          )}
          {(phase === 'live' || phase === 'upcoming') && (
            <Link to={`/notifications/new?event=${event.id}`} className="btn btn-ghost">
              📢 Announce
            </Link>
          )}
          <button type="button" className="btn btn-ghost-danger" onClick={() => setConfirm('delete')} disabled={!!busy}>
            Delete
          </button>
        </div>
      </section>

      <div className="lb-event-grid">
        <section className="panel">
          <div className="panel-head">
            <h3>Details</h3>
          </div>
          <dl className="info-grid">
            <dt>Dates</dt>
            <dd>
              {rangeText(event.startAt, event.endAt)}
              <small className="lb-dd-sub"> · {lengthText(event.startAt, event.endAt)}</small>
            </dd>
            <dt>Duration</dt>
            <dd>
              {event.duration === 'weekly' ? 'Weekly' : event.duration === 'monthly' ? 'Monthly' : 'Custom dates'}
              {event.autoRepeat ? ' · repeats automatically' : ''}
            </dd>
            <dt>Eligible users</dt>
            <dd>{eligibilityOf(event.eligibility).label}</dd>
            <dt>Scoring</dt>
            <dd>{scoring.label}</dd>
            {event.scoring === 'challenges' && (
              <>
                <dt>Challenges</dt>
                <dd>{challengeNames.length ? challengeNames.join(', ') : '—'}</dd>
              </>
            )}
            <dt>Prize</dt>
            <dd>{prize ?? 'None'}</dd>
            {started && (
              <>
                <dt>Rankings</dt>
                <dd>
                  {results?.final
                    ? `Final · saved ${dateTime(event.finalizedAt ?? results.calculatedAt)}`
                    : results
                      ? `Calculated ${dateTime(results.calculatedAt)}`
                      : 'Not calculated yet'}
                </dd>
              </>
            )}
          </dl>
          {event.nextEventId && (
            <p className="tile-note lb-next">
              Next season: <Link to={`/leaderboard/events/${event.nextEventId}`}>Season {event.season + 1}</Link>
            </p>
          )}
        </section>

        <section className="lb-event-stats">
          <div className="stat-card static">
            <span className="stat-icon">👥</span>
            <span className="stat-label">Participants</span>
            <strong className="stat-value">{started && results ? fmt(results.participants) : '—'}</strong>
            <span className="stat-sub">{eligibilityOf(event.eligibility).short}</span>
          </div>
          <div className="stat-card static">
            <span className="stat-icon">🏆</span>
            <span className="stat-label">Top Score</span>
            <strong className="stat-value">{started && results ? fmt(stats.top?.score ?? 0) : '—'}</strong>
            <span className="stat-sub">{stats.top ? stats.top.name : scoring.unit}</span>
          </div>
          <div className="stat-card static">
            <span className="stat-icon">⭐</span>
            <span className="stat-label">Overall Score</span>
            <strong className="stat-value">{started && results ? fmt(results.totalScore) : '—'}</strong>
            <span className="stat-sub">{scoring.unit === 'quests' ? 'Quests by all players' : 'Points by all players'}</span>
          </div>
          <div className="stat-card static">
            <span className="stat-icon">📊</span>
            <span className="stat-label">Average Score</span>
            <strong className="stat-value">{started && results ? fmt(stats.average) : '—'}</strong>
            <span className="stat-sub">Per player</span>
          </div>
        </section>
      </div>

      {results?.prizes?.length > 0 && (
        <section className="panel">
          <div className="panel-head">
            <h3>Prize winners</h3>
            <span className="pill">{results.prizes.length}</span>
          </div>
          <ul className="record-list">
            {results.prizes.map((w) => (
              <li key={w.userId}>
                <span className={`lb-rank ${w.rank <= 3 ? `top top-${w.rank}` : ''}`}>#{w.rank}</span>
                <span className="record-name">{usersById.get(w.userId)?.displayName ?? w.name}</span>
                {w.status === 'awarded' ? (
                  <span className="chip chip-ok">Prize given</span>
                ) : (
                  <span className="chip chip-muted">Already had it</span>
                )}
              </li>
            ))}
          </ul>
        </section>
      )}

      <section className="panel">
        <div className="panel-head lb-panel-head">
          <div className="panel-head-title">
            <h3>{results?.final ? 'Final standings' : 'Standings'}</h3>
            {started && results && <span className="pill">{fmt(ranked.length)}</span>}
          </div>
          {started && (
            <div className="lb-head-actions">
              {results?.calculatedAt && (
                <span className="lb-updated">{results.final ? 'Final results' : `Calculated ${timeOnly(results.calculatedAt)}`}</span>
              )}
              {canRefresh && (
                <button
                  type="button"
                  className="btn btn-ghost"
                  disabled={!!busy}
                  onClick={() =>
                    run('refresh', () => refreshEvent(event, adminId), (s) => `Rankings recalculated · ${fmt(s.participants)} players`)
                  }
                >
                  <span aria-hidden className={busy === 'refresh' ? 'lb-spin' : ''}>
                    ↻
                  </span>
                  {busy === 'refresh' ? 'Calculating…' : 'Refresh'}
                </button>
              )}
              <button type="button" className="btn btn-primary" onClick={handleExport} disabled={rows.length === 0}>
                <span aria-hidden>⤓</span> Export CSV
              </button>
            </div>
          )}
        </div>

        {!started ? (
          <p className="empty">
            {phase === 'draft'
              ? 'Standings appear here once the leaderboard is published and has started.'
              : `Standings appear here once it starts on ${rangeText(event.startAt, event.endAt).split(' – ')[0]}.`}
          </p>
        ) : resultsLoading ? (
          <p className="empty">Loading standings…</p>
        ) : !results ? (
          <p className="empty">Not calculated yet. Press Refresh to calculate the standings now.</p>
        ) : (
          <>
            <div className="toolbar">
              <label className="search-box">
                <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" aria-hidden>
                  <circle cx="11" cy="11" r="7" />
                  <path d="m20 20-3.5-3.5" />
                </svg>
                <input
                  type="search"
                  placeholder="Search name, email or student ID"
                  value={search}
                  onChange={(e) => {
                    setSearch(e.target.value);
                    setPage(1);
                  }}
                />
              </label>
              {event.eligibility === 'all' && (
                <div className="toolbar-filters">
                  <div className="segmented" role="tablist">
                    {TYPES.map((o) => (
                      <button
                        key={o.value}
                        type="button"
                        role="tab"
                        aria-selected={type === o.value}
                        className={type === o.value ? 'on' : ''}
                        onClick={() => {
                          setType(o.value);
                          setPage(1);
                        }}
                      >
                        {o.label}
                      </button>
                    ))}
                  </div>
                </div>
              )}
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
            </div>

            {results.truncated && (
              <p className="tile-note">Showing the top {fmt(results.rows.length)} of {fmt(results.participants)} players.</p>
            )}

            {rows.length === 0 ? (
              <p className="empty">{ranked.length === 0 ? 'Nobody has scored yet.' : 'No players match these filters.'}</p>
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
                      unit={scoring.unit}
                      selected={p.id === userId}
                      flash={p.id === highlight}
                      onClick={() => openPlayer(p.id)}
                      meta={[
                        p.userType === 'student' ? 'Student' : 'External',
                        scoring.unit === 'quests'
                          ? `${fmt(p.points)} points`
                          : `${fmt(p.quests)} ${p.quests === 1 ? 'quest' : 'quests'}`,
                        reached(p.reachedAt),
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
          </>
        )}
      </section>

      {userId && (
        <LeaderboardPlayerDrawer
          userId={userId}
          player={
            selectedUser && {
              id: selectedUser.id,
              name: selectedUser.displayName,
              userType: selectedUser.userType,
              photoBase64: selectedUser.photoBase64,
            }
          }
          ranks={selectedRow ? [{ key: 'event', label: 'in this event', icon: event.icon, rank: selectedRow.rank }] : []}
          event={{
            name: event.name,
            start: event.startAt,
            end: event.endAt,
            questIds: event.scoring === 'challenges' ? event.questIds : null,
            scoring: event.scoring,
            score: selectedRow?.score ?? 0,
            rank: selectedRow?.rank ?? null,
          }}
          loading={!users.length}
          onClose={closePlayer}
        />
      )}

      {confirm === 'end' && (
        <ConfirmDialog
          title={`End “${event.name}” now?`}
          message={`It closes straight away and its final results are saved${
            event.prizeEnabled ? `, and the top ${event.prizeTopN} get their prize` : ''
          }.${event.autoRepeat ? ' It won’t start another season.' : ''} Players' permanent points don't change.`}
          confirmLabel="End now"
          onCancel={() => setConfirm(null)}
          onConfirm={async () => {
            await endEventNow(event, adminId);
            setConfirm(null);
            setToast('Ended. Final results saved.');
          }}
        />
      )}
      {confirm === 'delete' && (
        <ConfirmDialog
          title={`Delete “${event.name}”?`}
          message={
            started
              ? 'Its standings and results are deleted too, and players will no longer see it in the app. Prizes already given stay with the players. This can’t be undone.'
              : 'This can’t be undone.'
          }
          confirmLabel="Delete"
          onCancel={() => setConfirm(null)}
          onConfirm={async () => {
            await deleteEvent(event.id);
            navigate(backTo, { replace: true });
          }}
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
