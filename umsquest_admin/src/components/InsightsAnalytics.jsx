import { useMemo, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { DailyBarChart } from './InsightsCharts';
import { RANGE_PRESETS, computeAnalytics, durationText, rangeFor, rangeLabel, useProgressRecords } from '../data/analyticsData';
import { FEEDBACK_TYPES, feedbackTypeOf, useFeedbackLive } from '../data/feedbackData';
import { categoryOf, useLocations } from '../data/locationsData';
import { typeOf, useQuestsLive } from '../data/questsData';
import { useUsers } from '../data/usersData';
import { useTours } from '../data/toursData';
import { computeTourAnalytics, formatDistance, useTourProgressRecords } from '../data/tourAnalyticsData';
import { csvDateTime, downloadCsv, fileDate, toCsv } from '../utils/csv';

const fmt = (n) => (n ?? 0).toLocaleString('en-MY');
const pct = (part, whole) => (whole ? Math.round((part / whole) * 100) : 0);
const STUDENT = '#3b82f6';
const EXTERNAL = '#8b5cf6';
const GUEST = '#f59e0b';

const REPORTS = [
  { key: 'summary', label: 'Summary of key figures', blurb: 'One row per figure on this page' },
  { key: 'daily', label: 'Daily activity', blurb: 'Completions, active players, sign-ups and feedback per day' },
  { key: 'users', label: 'User engagement', blurb: 'One row per player with their activity in the period' },
  { key: 'quests', label: 'Quest performance', blurb: 'One row per quest' },
  { key: 'locations', label: 'Location popularity', blurb: 'One row per location, ranked by verified visits' },
  { key: 'feedback', label: 'Feedback', blurb: 'Every feedback item sent in the period' },
  { key: 'tours', label: 'Campus tours', blurb: 'One row per tour started in the period' },
];
const TOUR_STATUS_LABEL = { in_progress: 'In progress', completed: 'Completed', abandoned: 'Stopped' };

function Kpi({ label, value, sub }) {
  return (
    <div className="an-kpi">
      <span>{label}</span>
      <strong>{value}</strong>
      {sub && <small>{sub}</small>}
    </div>
  );
}

/** Three-part bar: students vs external users vs guests. */
function SplitBar({ label, students, external, guests = 0 }) {
  const total = students + external + guests;
  const parts = [
    ['Students', students, STUDENT],
    ['External', external, EXTERNAL],
    ['Guests', guests, GUEST],
  ];
  return (
    <div className="an-split">
      <div className="an-split-head">
        <span>{label}</span>
        <strong>{fmt(total)}</strong>
      </div>
      <div
        className="an-split-bar"
        role="img"
        aria-label={`${label}: ${students} students, ${external} external users, ${guests} guests`}
      >
        {parts.map(([name, n, color]) =>
          n > 0 ? <i key={name} style={{ width: `${pct(n, total)}%`, background: color }} title={`${name}: ${fmt(n)}`} /> : null,
        )}
      </div>
      <div className="an-split-legend">
        {parts.map(([name, n, color]) => (
          <span key={name}>
            <b style={{ background: color }} /> {name} {fmt(n)} ({pct(n, total)}%)
          </span>
        ))}
      </div>
    </div>
  );
}

function RankBars({ rows, value, max, render, empty }) {
  if (rows.length === 0) return <p className="empty">{empty}</p>;
  const top = max ?? Math.max(1, ...rows.map(value));
  return (
    <ol className="an-bars">
      {rows.map((r, i) => (
        <li key={r.id ?? i}>
          {render(r, i)}
          <span className="ins-track">
            <i style={{ width: `${(value(r) / top) * 100}%`, background: '#16b97a' }} />
          </span>
        </li>
      ))}
    </ol>
  );
}

export default function InsightsAnalytics() {
  const navigate = useNavigate();
  const [preset, setPreset] = useState('30');
  const [from, setFrom] = useState('');
  const [to, setTo] = useState('');
  const [questSort, setQuestSort] = useState('completions');
  const [showAllQuests, setShowAllQuests] = useState(false);
  const [showAllLocations, setShowAllLocations] = useState(false);
  const [showAllStops, setShowAllStops] = useState(false);
  const [report, setReport] = useState('summary');
  const [toast, setToast] = useState('');

  const progress = useProgressRecords();
  const { users, loading: usersLoading } = useUsers();
  const { quests, loading: questsLoading } = useQuestsLive();
  const { locations, loading: locationsLoading } = useLocations();
  const { feedback, loading: feedbackLoading } = useFeedbackLive();
  const tourRecords = useTourProgressRecords();
  const { tours } = useTours();

  const range = rangeFor(preset, from, to);
  const loading = progress.loading || usersLoading || questsLoading || locationsLoading || feedbackLoading;

  const a = useMemo(
    () =>
      range && !progress.loading
        ? computeAnalytics({ range, users, records: progress.records, quests, locations, feedback })
        : null,
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [range?.start.getTime(), range?.end.getTime(), users, progress.records, progress.loading, quests, locations, feedback],
  );

  // Tour figures load on their own: until the tourProgress rules are published
  // they're unavailable, and the rest of the page still works.
  const t = useMemo(
    () =>
      range && !tourRecords.loading && !tourRecords.error
        ? computeTourAnalytics({ range, records: tourRecords.records, tours, locations })
        : null,
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [range?.start.getTime(), range?.end.getTime(), tourRecords.records, tourRecords.loading, tourRecords.error, tours, locations],
  );
  const visitedStops = useMemo(() => (t ? t.stopRows.filter((r) => r.visits > 0) : []), [t]);

  const questRows = useMemo(() => {
    if (!a) return [];
    const rows = [...a.questPerf.rows];
    const by = {
      completions: (x, y) => y.completions - x.completions,
      players: (x, y) => y.completers - x.completers,
      rate: (x, y) => (x.rate ?? 101) - (y.rate ?? 101),
      name: (x, y) => x.name.localeCompare(y.name),
    }[questSort];
    return rows.sort((x, y) => by(x, y) || x.name.localeCompare(y.name));
  }, [a, questSort]);

  function flash(text) {
    setToast(text);
    setTimeout(() => setToast(''), 2600);
  }

  function exportReport() {
    if (!a) return;
    const e = a.engagement;
    const q = a.questPerf;
    const f = a.feedbackStats;
    const usersById = new Map(users.map((u) => [u.id, u]));
    const period = rangeLabel(a.range);
    let rows;
    let columns;
    switch (report) {
      case 'daily':
        rows = a.daily;
        columns = [
          { label: 'Date', value: (d) => fileDate(d.date) },
          { label: 'Quest completions', value: (d) => d.completions },
          { label: 'Active players', value: (d) => d.players },
          { label: 'New sign-ups', value: (d) => d.signups },
          { label: 'Feedback received', value: (d) => d.feedback },
        ];
        break;
      case 'users': {
        const per = new Map();
        for (const c of a.periodCompletions) {
          const s = per.get(c.userId) ?? { quests: 0, points: 0 };
          s.quests += 1;
          s.points += c.points;
          per.set(c.userId, s);
        }
        rows = users.filter((u) => u.accountStatus !== 'deleted');
        columns = [
          { label: 'Name', value: (u) => u.displayName },
          { label: 'Email', value: (u) => u.email },
          { label: 'Account type', value: (u) => (u.isGuest ? 'Guest' : u.userType === 'student' ? 'Student' : 'External') },
          { label: 'Saved from guest', value: (u) => csvDateTime(u.convertedFromGuestAt) },
          { label: 'Student ID', value: (u) => u.studentId ?? '' },
          { label: 'Faculty', value: (u) => u.faculty ?? '' },
          { label: 'Account status', value: (u) => u.accountStatus },
          { label: 'Joined', value: (u) => csvDateTime(u.createdAt) },
          { label: 'Last sign-in', value: (u) => csvDateTime(u.lastSignInAt) },
          { label: 'Quests completed in period', value: (u) => per.get(u.id)?.quests ?? 0 },
          { label: 'Points earned in period', value: (u) => per.get(u.id)?.points ?? 0 },
          { label: 'Active in period', value: (u) => (a.activeIds.has(u.id) ? 'Yes' : 'No') },
          { label: 'Returning player', value: (u) => (a.returningIds.has(u.id) ? 'Yes' : 'No') },
        ];
        break;
      }
      case 'quests':
        rows = questRows;
        columns = [
          { label: 'Quest', value: (r) => r.name },
          { label: 'Type', value: (r) => (r.mode ? typeOf(r.mode).label : '') },
          { label: 'Status', value: (r) => r.status },
          { label: 'Student only', value: (r) => (r.isStudentOnly ? 'Yes' : 'No') },
          { label: 'Completions', value: (r) => r.completions },
          { label: 'Players who completed', value: (r) => r.completers },
          { label: 'Players who started', value: (r) => (r.tracksStarts ? r.starters : '') },
          { label: 'Completion rate (%)', value: (r) => (r.tracksStarts && r.rate != null ? r.rate : '') },
          { label: 'Quiz pass rate (%)', value: (r) => (r.quizTries ? pct(r.quizPasses, r.quizTries) : '') },
          { label: 'Points awarded', value: (r) => r.points },
        ];
        break;
      case 'locations':
        rows = a.locationRows;
        columns = [
          { label: 'Rank', value: (r) => a.locationRows.indexOf(r) + 1 },
          { label: 'Location', value: (r) => r.name },
          { label: 'Category', value: (r) => categoryOf(r.category).label },
          { label: 'Status', value: (r) => r.status },
          { label: 'Verified visits', value: (r) => r.visits },
          { label: 'Unique visitors', value: (r) => r.visitors },
          { label: 'Quests at this location', value: (r) => r.quests },
        ];
        break;
      case 'tours': {
        if (!t) {
          flash(tourRecords.blocked ? 'Tour records can’t be read yet. Publish the latest Firestore rules first.' : 'Tour records are still loading.');
          return;
        }
        const tourName = new Map(t.tourRows.map((r) => [r.id, r.name]));
        const placeName = new Map(locations.map((l) => [l.id, l.name]));
        const names = (list) => list.map((id) => placeName.get(id) ?? 'Deleted location').join('; ');
        rows = [...t.startedRecords].sort((x, y) => x.startedAt - y.startedAt);
        columns = [
          { label: 'Started', value: (r) => csvDateTime(new Date(r.startedAt)) },
          { label: 'Completed', value: (r) => (r.completedAt ? csvDateTime(new Date(r.completedAt)) : '') },
          { label: 'Status', value: (r) => TOUR_STATUS_LABEL[r.status] ?? r.status },
          { label: 'Tour', value: (r) => tourName.get(r.tourId) ?? r.tourId },
          { label: 'Player', value: (r) => usersById.get(r.userId)?.displayName ?? '' },
          {
            label: 'Account type',
            value: (r) => {
              const u = usersById.get(r.userId);
              return !u ? '' : u.isGuest ? 'Guest' : u.userType === 'student' ? 'Student' : 'External';
            },
          },
          { label: 'Planned stops', value: (r) => r.plannedStopIds.length },
          { label: 'Visited stops', value: (r) => r.visitedStopIds.length },
          { label: 'Skipped stops', value: (r) => r.skippedStopIds.length },
          { label: 'Visited', value: (r) => names(r.visitedStopIds) },
          { label: 'Distance (m)', value: (r) => (r.distanceMeters == null ? '' : Math.round(r.distanceMeters)) },
        ];
        break;
      }
      case 'feedback':
        rows = f.items;
        columns = [
          { label: 'Submitted', value: (x) => csvDateTime(x.createdAt) },
          { label: 'Status', value: (x) => x.status },
          { label: 'Category', value: (x) => feedbackTypeOf(x.type).label },
          { label: 'Title', value: (x) => x.title },
          { label: 'Message', value: (x) => x.message },
          { label: 'Rating', value: (x) => x.rating ?? '' },
          { label: 'Player', value: (x) => usersById.get(x.userId)?.displayName ?? x.userName },
          {
            label: 'Account type',
            value: (x) => (usersById.get(x.userId)?.isGuest ? 'Guest' : x.userType === 'student' ? 'Student' : 'External'),
          },
          { label: 'Related quest', value: (x) => x.relatedQuestName ?? '' },
          { label: 'Related location', value: (x) => x.relatedLocationName ?? '' },
        ];
        break;
      default:
        rows = [
          ['Period', period],
          ['Registered users', e.registered],
          ['Students', e.students],
          ['External users', e.external],
          ['Guests', e.guests],
          ['New sign-ups', e.newUsers],
          ['New guests', e.newGuests],
          ['Guests who saved their account', e.guestsSaved],
          ['Guests who saved their account (%)', pct(e.guestsSaved, e.guestPool)],
          ['Active players (completed a quest, guests included)', e.active],
          ['Active students', e.activeStudents],
          ['Active external users', e.activeExternal],
          ['Active guests', e.activeGuests],
          ['Returning players', e.returning],
          ['First-time players', e.firstTime],
          ['Quest completions', q.completions],
          ['Points awarded', q.points],
          ['Quests played', q.played],
          ['Completion rate, exploration and quiz quests (%)', q.rate ?? ''],
          ['Locations visited', a.locationRows.filter((l) => l.visits > 0).length],
          ['Verified location visits', a.locationRows.reduce((s, l) => s + l.visits, 0)],
          ...(t
            ? [
                ['Tours started', t.started],
                ['Tours completed', t.completed],
                ['Tour completion rate (%)', t.rate ?? ''],
                ['Distance covered on completed tours (m)', Math.round(t.distance)],
              ]
            : []),
          ['Feedback received', f.total],
          ['Average rating', f.avg == null ? '' : f.avg.toFixed(2)],
          ['Feedback resolved (%)', f.resolvedPct ?? ''],
          ['Average time to resolve', durationText(f.avgResolveMs)],
        ].map(([metric, value]) => ({ metric, value }));
        columns = [
          { label: 'Figure', value: (r) => r.metric },
          { label: 'Value', value: (r) => r.value },
        ];
    }
    downloadCsv(`umsquest-${report}-report-${fileDate(a.range.start)}-to-${fileDate(new Date(a.range.end.getTime() - 1))}.csv`, toCsv(rows, columns));
    flash(`Exported ${fmt(rows.length)} ${rows.length === 1 ? 'row' : 'rows'}`);
  }

  const reportInfo = REPORTS.find((r) => r.key === report);

  return (
    <>
      <section className="panel an-filters">
        <div className="an-filter-row">
          <span className="an-filter-label">Showing data for</span>
          <div className="segmented" role="tablist" aria-label="Date range">
            {RANGE_PRESETS.map((p) => (
              <button
                key={p.value}
                type="button"
                role="tab"
                aria-selected={preset === p.value}
                className={preset === p.value ? 'on' : ''}
                onClick={() => {
                  setPreset(p.value);
                  if (p.value === 'custom' && !from) {
                    const r = rangeFor('30');
                    setFrom(fileDate(r.start));
                    setTo(fileDate(new Date(r.end.getTime() - 1)));
                  }
                }}
              >
                {p.label}
              </button>
            ))}
          </div>
          {preset === 'custom' && (
            <div className="lb-points-range fb-dates">
              <input type="date" value={from} max={to || undefined} onChange={(e) => setFrom(e.target.value)} aria-label="From" />
              <i>–</i>
              <input type="date" value={to} min={from || undefined} onChange={(e) => setTo(e.target.value)} aria-label="To" />
            </div>
          )}
          <span className="an-range-text">{range ? rangeLabel(range) : 'Choose a valid date range'}</span>
          <button
            type="button"
            className="btn btn-ghost an-refresh"
            onClick={() => {
              progress.refresh();
              tourRecords.refresh();
            }}
            disabled={progress.loading}
          >
            <span aria-hidden className={progress.loading ? 'lb-spin' : ''}>
              ↻
            </span>
            {progress.loading ? 'Loading…' : 'Refresh'}
          </button>
        </div>
      </section>

      {progress.error ? (
        <section className="panel">
          <p className="empty">Could not load quest records ({progress.error.code}).</p>
        </section>
      ) : !a || loading ? (
        <section className="panel">
          <p className="empty">{range ? 'Crunching the numbers…' : 'Choose a start and end date.'}</p>
        </section>
      ) : (
        <>
          {/* ---------------- User engagement ---------------- */}
          <section className="panel">
            <div className="panel-head">
              <h3>👥 User engagement</h3>
            </div>
            <div className="an-kpis">
              <Kpi
                label="Registered users"
                value={fmt(a.engagement.registered)}
                sub={`${fmt(a.engagement.newUsers)} new in this period · ${fmt(a.engagement.guests)} guests`}
              />
              <Kpi
                label="Active players"
                value={fmt(a.engagement.active)}
                sub={`${pct(a.engagement.active, a.engagement.accounts)}% of all accounts (guests included) completed a quest`}
              />
              <Kpi
                label="Returning players"
                value={fmt(a.engagement.returning)}
                sub={a.engagement.active ? `${pct(a.engagement.returning, a.engagement.active)}% of active players had played before` : 'No active players'}
              />
              <Kpi label="Quests per active player" value={a.engagement.perActive.toFixed(1)} sub={`${fmt(a.engagement.firstTime)} played for the first time`} />
              <Kpi
                label="Guests who saved their account"
                value={fmt(a.engagement.guestsSaved)}
                sub={
                  a.engagement.guestPool
                    ? `${pct(a.engagement.guestsSaved, a.engagement.guestPool)}% of ${fmt(a.engagement.guestPool)} guest ${a.engagement.guestPool === 1 ? 'account' : 'accounts'} in this period`
                    : 'No guest accounts in this period'
                }
              />
            </div>
            <div className="an-grid">
              <div>
                <h4 className="ins-sub">Active players per day</h4>
                <DailyBarChart
                  daily={a.daily}
                  valueKey="players"
                  title="Active players per day"
                  tooltip={(d) => [
                    `${fmt(d.players)} active ${d.players === 1 ? 'player' : 'players'}`,
                    `${fmt(d.completions)} quest ${d.completions === 1 ? 'completion' : 'completions'}`,
                    `${fmt(d.signups)} new ${d.signups === 1 ? 'sign-up' : 'sign-ups'}`,
                  ]}
                />
              </div>
              <div className="an-splits">
                <h4 className="ins-sub">Students vs external users vs guests</h4>
                <SplitBar label="All accounts" students={a.engagement.students} external={a.engagement.external} guests={a.engagement.guests} />
                <SplitBar
                  label="Active in this period"
                  students={a.engagement.activeStudents}
                  external={a.engagement.activeExternal}
                  guests={a.engagement.activeGuests}
                />
                <SplitBar
                  label="Joined in this period"
                  students={a.engagement.newStudents}
                  external={a.engagement.newExternal}
                  guests={a.engagement.newGuests}
                />
                <p className="tile-note">
                  Active = completed at least one quest in the period. Returning = active and had completed a quest before it.
                  Guests are included in activity figures; a guest who saved their account is counted as external.{' '}
                  {fmt(a.engagement.seen)} users last signed in during this period.
                </p>
              </div>
            </div>
          </section>

          {/* ---------------- Quest performance ---------------- */}
          <section className="panel">
            <div className="panel-head">
              <h3>🎯 Quest performance</h3>
            </div>
            <div className="an-kpis">
              <Kpi label="Quest completions" value={fmt(a.questPerf.completions)} sub={`${fmt(a.questPerf.points)} points awarded`} />
              <Kpi
                label="Completion rate"
                value={a.questPerf.rate == null ? '—' : `${a.questPerf.rate}%`}
                sub="Players who started an exploration or quiz quest and finished it"
              />
              <Kpi label="Quests played" value={`${fmt(a.questPerf.played)}`} sub={`of ${fmt(a.questPerf.activeQuests)} published quests`} />
            </div>
            <div className="an-grid two">
              <div>
                <h4 className="ins-sub">Most completed</h4>
                <RankBars
                  rows={a.questPerf.top}
                  value={(r) => r.completions}
                  empty="No quests completed in this period."
                  render={(r, i) => (
                    <>
                      <span className={`rank ${i < 3 ? `rank-${i + 1}` : ''}`}>{i + 1}</span>
                      <Link to={`/quests/${r.id}`} className="an-name">
                        {r.name}
                      </Link>
                      <span className="an-num">
                        {fmt(r.completions)} <small>· {fmt(r.completers)} players</small>
                      </span>
                    </>
                  )}
                />
              </div>
              <div>
                <h4 className="ins-sub">Low completion</h4>
                {a.questPerf.low.length === 0 ? (
                  <p className="empty">No published quests.</p>
                ) : (
                  <ul className="an-low">
                    {a.questPerf.low.map((r) => (
                      <li key={r.id}>
                        <span className="an-mode">{r.mode ? typeOf(r.mode).icon : '🎯'}</span>
                        <Link to={`/quests/${r.id}`} className="an-name">
                          {r.name}
                        </Link>
                        <span className={`chip ${r.completions === 0 ? 'chip-danger' : 'chip-warn'}`}>
                          {r.completions === 0
                            ? 'Not completed'
                            : r.tracksStarts && r.rate != null
                              ? `${r.rate}% finish · ${fmt(r.completions)}`
                              : `${fmt(r.completions)} ${r.completions === 1 ? 'completion' : 'completions'}`}
                        </span>
                      </li>
                    ))}
                  </ul>
                )}
              </div>
            </div>

            <div className="an-table-head">
              <h4 className="ins-sub">All quests</h4>
              <select className="select" value={questSort} onChange={(e) => setQuestSort(e.target.value)} aria-label="Sort quests">
                <option value="completions">Most completions</option>
                <option value="players">Most players</option>
                <option value="rate">Lowest completion rate</option>
                <option value="name">Name A–Z</option>
              </select>
            </div>
            <div className="an-table" role="table">
              <div className="an-tr an-th" role="row">
                <span>Quest</span>
                <span>Completions</span>
                <span>Players</span>
                <span>Completion rate</span>
                <span>Points</span>
              </div>
              {(showAllQuests ? questRows : questRows.slice(0, 8)).map((r) => (
                <div className="an-tr" role="row" key={r.id}>
                  <span className="an-qname">
                    <i>{r.mode ? typeOf(r.mode).icon : '🎯'}</i>
                    <Link to={`/quests/${r.id}`}>{r.name}</Link>
                    {r.status !== 'active' && <small className="chip chip-muted">{r.status === 'removed' ? 'Removed' : r.status}</small>}
                  </span>
                  <span>{fmt(r.completions)}</span>
                  <span>{fmt(r.completers)}</span>
                  <span>
                    {r.tracksStarts ? (
                      r.rate == null ? (
                        '—'
                      ) : (
                        <span className="an-rate">
                          <b style={{ width: `${r.rate}%` }} />
                          {r.rate}% <small>of {fmt(r.starters)}</small>
                        </span>
                      )
                    ) : (
                      <small className="an-muted">Recorded when finished</small>
                    )}
                  </span>
                  <span>{fmt(r.points)}</span>
                </div>
              ))}
            </div>
            {questRows.length > 8 && (
              <button type="button" className="show-more" onClick={() => setShowAllQuests((v) => !v)}>
                {showAllQuests ? 'Show fewer' : `Show all ${fmt(questRows.length)} quests`}
              </button>
            )}
          </section>

          {/* ---------------- Location popularity ---------------- */}
          <section className="panel">
            <div className="panel-head">
              <h3>📍 Location popularity</h3>
              <span className="pill">{fmt(a.locationRows.filter((l) => l.visits > 0).length)} visited</span>
            </div>
            <p className="tile-note an-note">
              Ranked by verified visits: GPS check-ins, photo challenges and explorations finished at the location in this period.
            </p>
            <RankBars
              rows={showAllLocations ? a.locationRows : a.locationRows.slice(0, 10)}
              value={(r) => r.visits}
              max={Math.max(1, ...a.locationRows.map((r) => r.visits))}
              empty="No locations yet."
              render={(r, i) => (
                <>
                  <span className={`rank ${i < 3 && r.visits > 0 ? `rank-${i + 1}` : ''}`}>{i + 1}</span>
                  <Link to={`/locations/${r.id}`} className="an-name">
                    {categoryOf(r.category).icon} {r.name}
                  </Link>
                  <span className="an-num">
                    {r.visits ? (
                      <>
                        {fmt(r.visits)} {r.visits === 1 ? 'visit' : 'visits'} <small>· {fmt(r.visitors)} visitors</small>
                      </>
                    ) : (
                      <small>{r.quests ? 'No visits' : 'No quests here yet'}</small>
                    )}
                  </span>
                </>
              )}
            />
            {a.locationRows.length > 10 && (
              <button type="button" className="show-more" onClick={() => setShowAllLocations((v) => !v)}>
                {showAllLocations ? 'Show fewer' : `Show all ${fmt(a.locationRows.length)} locations`}
              </button>
            )}
          </section>

          {/* ---------------- Campus tours ---------------- */}
          <section className="panel">
            <div className="panel-head">
              <h3>🗺️ Campus tours</h3>
              {t && <span className="pill">{fmt(t.started)} started</span>}
            </div>
            {tourRecords.blocked ? (
              <p className="empty">Tour records can’t be read yet. Publish the latest Firestore rules (tourProgress) to see tour figures.</p>
            ) : tourRecords.error ? (
              <p className="empty">Could not load tour records ({tourRecords.error.code}).</p>
            ) : !t ? (
              <p className="empty">Loading tour records…</p>
            ) : (
              <>
                <div className="an-kpis">
                  <Kpi label="Tours started" value={fmt(t.started)} sub={`${fmt(t.starters)} ${t.starters === 1 ? 'player' : 'players'}, guests included`} />
                  <Kpi label="Tours completed" value={fmt(t.completed)} sub={`${fmt(t.completers)} ${t.completers === 1 ? 'player' : 'players'}`} />
                  <Kpi label="Completion rate" value={t.rate == null ? '—' : `${t.rate}%`} sub="Of the tours started in this period, finished so far" />
                  <Kpi label="Distance covered" value={formatDistance(t.distance)} sub="On tours completed in this period" />
                </div>
                <div className="an-grid two">
                  <div>
                    <h4 className="ins-sub">By tour</h4>
                    <RankBars
                      rows={t.tourRows}
                      value={(r) => r.started}
                      empty="No tours started in this period."
                      render={(r) => (
                        <>
                          <span aria-hidden>{r.personal ? '🧍' : '🗺️'}</span>
                          {r.curated ? (
                            <Link to={`/tours/${r.id}/edit`} className="an-name">
                              {r.name}
                            </Link>
                          ) : (
                            <span className="an-name">{r.name}</span>
                          )}
                          <span className="an-num">
                            {fmt(r.started)} started <small>· {fmt(r.completed)} completed</small>
                          </span>
                        </>
                      )}
                    />
                  </div>
                  <div>
                    <h4 className="ins-sub">Most visited tour stops</h4>
                    <p className="tile-note an-note tour-an-note">Stops visited on tours started in this period, curated and personal.</p>
                    <RankBars
                      rows={showAllStops ? visitedStops : visitedStops.slice(0, 10)}
                      value={(r) => r.visits}
                      max={Math.max(1, ...visitedStops.map((r) => r.visits))}
                      empty="No tour stops visited in this period."
                      render={(r, i) => (
                        <>
                          <span className={`rank ${i < 3 ? `rank-${i + 1}` : ''}`}>{i + 1}</span>
                          {r.exists ? (
                            <Link to={`/locations/${r.id}`} className="an-name">
                              {categoryOf(r.category).icon} {r.name}
                            </Link>
                          ) : (
                            <span className="an-name">{r.name}</span>
                          )}
                          <span className="an-num">
                            {fmt(r.visits)} {r.visits === 1 ? 'visit' : 'visits'} <small>· {fmt(r.visitors)} {r.visitors === 1 ? 'visitor' : 'visitors'}</small>
                          </span>
                        </>
                      )}
                    />
                    {visitedStops.length > 10 && (
                      <button type="button" className="show-more" onClick={() => setShowAllStops((v) => !v)}>
                        {showAllStops ? 'Show fewer' : `Show all ${fmt(visitedStops.length)} stops`}
                      </button>
                    )}
                  </div>
                </div>
              </>
            )}
          </section>

          {/* ---------------- Feedback analysis ---------------- */}
          <section className="panel">
            <div className="panel-head">
              <h3>💬 Feedback analysis</h3>
              <Link to="/insights?tab=feedback" className="panel-link">
                Open Feedback
              </Link>
            </div>
            <div className="an-kpis">
              <Kpi label="Feedback received" value={fmt(a.feedbackStats.total)} />
              <Kpi
                label="Average rating"
                value={a.feedbackStats.avg == null ? '—' : `${a.feedbackStats.avg.toFixed(1)} / 5`}
                sub={`From ${fmt(a.feedbackStats.ratings)} ${a.feedbackStats.ratings === 1 ? 'rating' : 'ratings'}`}
              />
              <Kpi label="Resolved" value={a.feedbackStats.resolvedPct == null ? '—' : `${a.feedbackStats.resolvedPct}%`} />
              <Kpi label="Avg. time to resolve" value={durationText(a.feedbackStats.avgResolveMs)} />
            </div>
            <div className="an-grid three">
              <div>
                <h4 className="ins-sub">By category</h4>
                <ul className="an-cat-table">
                  {FEEDBACK_TYPES.map((t) => {
                    const items = a.feedbackStats.items.filter((f) => f.type === t.key);
                    const rated = items.filter((f) => f.rating != null);
                    const avg = rated.length ? rated.reduce((s, f) => s + f.rating, 0) / rated.length : null;
                    return (
                      <li key={t.key}>
                        <button type="button" onClick={() => navigate(`/insights?tab=feedback&type=${t.key}`)}>
                          <span className="fb-cat" style={{ '--cat': t.color }}>
                            {t.icon} {t.short}
                          </span>
                          <strong>{fmt(items.length)}</strong>
                          <small>{avg == null ? 'No ratings' : `★ ${avg.toFixed(1)}`}</small>
                        </button>
                      </li>
                    );
                  })}
                </ul>
              </div>
              <div>
                <h4 className="ins-sub">Ratings</h4>
                <ul className="an-stars">
                  {a.feedbackStats.distribution.map((d) => (
                    <li key={d.stars}>
                      <span>{d.stars} ★</span>
                      <span className="ins-track">
                        <i style={{ width: `${pct(d.count, a.feedbackStats.ratings)}%`, background: '#f59e0b' }} />
                      </span>
                      <strong>{fmt(d.count)}</strong>
                    </li>
                  ))}
                </ul>
                <div className="an-status-row">
                  {a.feedbackStats.byStatus.map((s) => (
                    <span key={s.status}>
                      {s.status} <b>{fmt(s.count)}</b>
                    </span>
                  ))}
                </div>
              </div>
              <div>
                <h4 className="ins-sub">Recurring issues</h4>
                {a.feedbackStats.recurring.length === 0 && a.feedbackStats.words.length === 0 ? (
                  <p className="empty">Nothing reported more than once in this period.</p>
                ) : (
                  <>
                    {a.feedbackStats.recurring.length > 0 && (
                      <ul className="an-recurring">
                        {a.feedbackStats.recurring.map((r) => (
                          <li key={`${r.kind}:${r.id ?? r.name}`}>
                            <span>{r.kind === 'quest' ? '🎯' : '📍'}</span>
                            {r.id ? (
                              <Link to={r.kind === 'quest' ? `/quests/${r.id}` : `/locations/${r.id}`}>{r.name}</Link>
                            ) : (
                              <span className="an-name">{r.name}</span>
                            )}
                            <small>
                              {fmt(r.count)} reports{r.open ? ` · ${fmt(r.open)} open` : ''}
                            </small>
                          </li>
                        ))}
                      </ul>
                    )}
                    {a.feedbackStats.words.length > 0 && (
                      <>
                        <p className="an-caption">Words that keep coming up in bug, quest and location reports:</p>
                        <div className="an-words">
                          {a.feedbackStats.words.map((w) => (
                            <span key={w.word}>
                              {w.word} <b>{w.count}</b>
                            </span>
                          ))}
                        </div>
                      </>
                    )}
                  </>
                )}
              </div>
            </div>
          </section>

          {/* ---------------- Report export ---------------- */}
          <section className="panel an-export">
            <div className="panel-head">
              <h3>⤓ Export a report</h3>
            </div>
            <div className="an-export-row">
              <label className="form-field">
                <span>Report type</span>
                <select className="select full" value={report} onChange={(e) => setReport(e.target.value)}>
                  {REPORTS.map((r) => (
                    <option key={r.key} value={r.key}>
                      {r.label}
                    </option>
                  ))}
                </select>
                <small className="form-hint inline">{reportInfo.blurb}</small>
              </label>
              <div className="form-field">
                <span>Date range</span>
                <p className="an-export-range">{rangeLabel(a.range)}</p>
                <small className="form-hint inline">Change it at the top of this page.</small>
              </div>
              <button type="button" className="btn btn-primary an-export-btn" onClick={exportReport}>
                <span aria-hidden>⤓</span> Export CSV
              </button>
            </div>
          </section>
        </>
      )}

      {toast && (
        <div className="toast page-toast" role="status">
          {toast}
        </div>
      )}
    </>
  );
}
