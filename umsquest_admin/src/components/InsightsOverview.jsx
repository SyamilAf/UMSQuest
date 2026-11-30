import { useMemo, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { FeedbackStatusChip, timeAgo } from './FeedbackBits';
import { DailyBarChart } from './InsightsCharts';
import { FEEDBACK_TYPES, averageRating, feedbackTypeOf, useFeedbackLive } from '../data/feedbackData';
import { change, useQuestActivity } from '../data/insightsData';
import { useServerCount } from '../data/useLive';
import { collection, query, where } from 'firebase/firestore';
import { db } from '../firebase';

const fmt = (n) => (n ?? 0).toLocaleString('en-MY');
const DAY = 24 * 60 * 60 * 1000;
const RANGES = [
  { value: 7, label: '7 days' },
  { value: 30, label: '30 days' },
];

function Delta({ now, before }) {
  const pct = change(now, before);
  if (pct == null) return null;
  const up = pct >= 0;
  return (
    <span className={`ins-delta ${up ? 'up' : 'down'}`}>
      {up ? '▲' : '▼'} {Math.abs(pct)}%
    </span>
  );
}

export default function InsightsOverview() {
  const navigate = useNavigate();
  const [days, setDays] = useState(7);
  const activity = useQuestActivity(days);
  const { feedback, loading: feedbackLoading } = useFeedbackLive();
  const players = useServerCount(() => collection(db, 'leaderboardEntries'), []);
  const playersWithQuest = useServerCount(() => query(collection(db, 'leaderboardEntries'), where('totalPoints', '>', 0)), []);

  const fb = useMemo(() => {
    const weekAgo = Date.now() - 7 * DAY;
    const rated = feedback.filter((f) => f.rating != null);
    return {
      total: feedback.length,
      thisWeek: feedback.filter((f) => (f.createdAt?.getTime() ?? 0) >= weekAgo).length,
      newCount: feedback.filter((f) => f.status === 'New').length,
      inProgress: feedback.filter((f) => f.status === 'In Progress').length,
      avg: averageRating(feedback),
      ratings: rated.length,
      byType: FEEDBACK_TYPES.map((t) => ({
        ...t,
        count: feedback.filter((f) => f.type === t.key).length,
        open: feedback.filter((f) => f.type === t.key && f.status !== 'Resolved').length,
      })),
      latest: feedback.slice(0, 5),
    };
  }, [feedback]);

  const completionRate =
    players.count && playersWithQuest.count != null ? Math.round((playersWithQuest.count / players.count) * 100) : null;
  const maxType = Math.max(1, ...fb.byType.map((t) => t.count));
  const data = activity.data;
  const lowRated = feedback.filter((f) => f.rating != null && f.rating <= 2 && f.status !== 'Resolved').length;

  return (
    <>
      <section className="stat-grid">
        <div className="stat-card static">
          <span className="stat-icon">💬</span>
          <span className="stat-label">Total Feedback</span>
          <strong className="stat-value">{feedbackLoading ? '—' : fmt(fb.total)}</strong>
          <span className="stat-sub">{feedbackLoading ? ' ' : `${fmt(fb.thisWeek)} in the last 7 days`}</span>
        </div>
        <Link to="/insights?tab=feedback&status=New" className="stat-card ins-link-card">
          <span className="stat-icon">📥</span>
          <span className="stat-label">Needs Review</span>
          <strong className={`stat-value ${fb.newCount > 0 ? 'ins-alert' : ''}`}>{feedbackLoading ? '—' : fmt(fb.newCount)}</strong>
          <span className="stat-sub">{feedbackLoading ? ' ' : `Awaiting review · ${fmt(fb.inProgress)} in progress`}</span>
        </Link>
        <div className="stat-card static">
          <span className="stat-icon">⭐</span>
          <span className="stat-label">Avg. Rating</span>
          <strong className="stat-value">
            {feedbackLoading ? '—' : fb.avg == null ? '—' : fb.avg.toFixed(1)}
            {fb.avg != null && <small className="ins-of">/5</small>}
          </strong>
          <span className="stat-sub">{fb.ratings ? `From ${fmt(fb.ratings)} submitted ${fb.ratings === 1 ? 'rating' : 'ratings'}` : 'No ratings yet'}</span>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">🎯</span>
          <span className="stat-label">Quest Completion</span>
          <strong className="stat-value">{completionRate == null ? '—' : `${completionRate}%`}</strong>
          <span className="stat-sub">
            {completionRate == null ? ' ' : `${fmt(playersWithQuest.count)} of ${fmt(players.count)} players finished a quest`}
          </span>
        </div>
      </section>

      <div className="dash-columns">
        <div className="side-stack">
          <section className="panel">
            <div className="panel-head lb-panel-head">
              <div className="panel-head-title">
                <h3>Quest completions</h3>
              </div>
              <div className="segmented" role="tablist" aria-label="Period">
                {RANGES.map((r) => (
                  <button
                    key={r.value}
                    type="button"
                    role="tab"
                    aria-selected={days === r.value}
                    className={days === r.value ? 'on' : ''}
                    onClick={() => setDays(r.value)}
                  >
                    {r.label}
                  </button>
                ))}
              </div>
            </div>
            {activity.error ? (
              <p className="empty">Could not load quest activity ({activity.error.code}).</p>
            ) : !data ? (
              <p className="empty">Loading activity…</p>
            ) : (
              <>
                <div className="ins-kpis">
                  <div>
                    <span>Completions</span>
                    <strong>
                      {fmt(data.total)} <Delta now={data.total} before={data.prevTotal} />
                    </strong>
                  </div>
                  <div>
                    <span>Active players</span>
                    <strong>
                      {fmt(data.players)} <Delta now={data.players} before={data.prevPlayers} />
                    </strong>
                  </div>
                  <div>
                    <span>Points earned</span>
                    <strong>{fmt(data.points)}</strong>
                  </div>
                </div>
                <div className={activity.loading ? 'ins-loading' : ''}>
                  <DailyBarChart
                    daily={data.daily}
                    valueKey="completions"
                    title="Quest completions per day"
                    tooltip={(d) => [
                      `${fmt(d.completions)} ${d.completions === 1 ? 'completion' : 'completions'}`,
                      `${fmt(d.players)} active ${d.players === 1 ? 'player' : 'players'}`,
                    ]}
                  />
                </div>
                <p className="tile-note">
                  Compared with the {days} days before. Active players completed at least one quest.
                </p>
              </>
            )}
          </section>

          <section className="panel">
            <div className="panel-head">
              <h3>Recent feedback</h3>
              <Link to="/insights?tab=feedback" className="panel-link">
                View all
              </Link>
            </div>
            {feedbackLoading ? (
              <p className="empty">Loading…</p>
            ) : fb.latest.length === 0 ? (
              <p className="empty">No feedback yet.</p>
            ) : (
              <ul className="ins-feed">
                {fb.latest.map((f) => {
                  const t = feedbackTypeOf(f.type);
                  return (
                    <li key={f.id}>
                      <button type="button" onClick={() => navigate(`/insights/feedback/${f.id}`)}>
                        <span className="fb-type-tile ins-feed-icon" style={{ '--cat': t.color }} aria-hidden>
                          {t.icon}
                        </span>
                        <span className="ins-feed-body">
                          <strong>{f.title}</strong>
                          <small>
                            {t.label} · {timeAgo(f.createdAt)}
                            {f.rating != null && ` · ${'★'.repeat(f.rating)}`}
                          </small>
                        </span>
                        <FeedbackStatusChip status={f.status} />
                      </button>
                    </li>
                  );
                })}
              </ul>
            )}
          </section>
        </div>

        <div className="side-stack">
          <section className="panel">
            <div className="panel-head">
              <h3>Feedback by category</h3>
              <span className="pill">{fmt(fb.total)}</span>
            </div>
            {feedbackLoading ? (
              <p className="empty">Loading…</p>
            ) : (
              <ul className="ins-cats">
                {fb.byType.map((t) => (
                  <li key={t.key}>
                    <button type="button" onClick={() => navigate(`/insights?tab=feedback&type=${t.key}`)} title={`Open ${t.label} feedback`}>
                      <span className="ins-cat-label">
                        {t.icon} {t.label}
                      </span>
                      <span className="ins-cat-count">
                        {fmt(t.count)}
                        {t.open > 0 && <small> · {fmt(t.open)} open</small>}
                      </span>
                      <span className="ins-track">
                        <i style={{ width: `${(t.count / maxType) * 100}%`, background: t.color }} />
                      </span>
                    </button>
                  </li>
                ))}
              </ul>
            )}
            {lowRated > 0 && (
              <Link to="/insights?tab=feedback" className="ins-flag">
                ⚠️ {fmt(lowRated)} low-rated {lowRated === 1 ? 'message isn’t' : 'messages aren’t'} resolved yet
              </Link>
            )}
          </section>

          <section className="panel">
            <div className="panel-head">
              <h3>Popular in the last {days} days</h3>
            </div>
            {!data ? (
              <p className="empty">Loading…</p>
            ) : data.total === 0 ? (
              <p className="empty">No quests completed in this period.</p>
            ) : (
              <>
                <h4 className="ins-sub">Most completed quests</h4>
                <ol className="ins-rank">
                  {data.topQuests.map((q, i) => (
                    <li key={q.id}>
                      <span className={`rank ${i < 3 ? `rank-${i + 1}` : ''}`}>{i + 1}</span>
                      <Link to={`/quests/${q.id}`}>{q.name}</Link>
                      <span>{fmt(q.count)}</span>
                    </li>
                  ))}
                </ol>
                {data.topLocations.length > 0 && (
                  <>
                    <h4 className="ins-sub">Busiest locations</h4>
                    <ol className="ins-rank">
                      {data.topLocations.map((l, i) => (
                        <li key={l.id ?? l.name}>
                          <span className={`rank ${i < 3 ? `rank-${i + 1}` : ''}`}>{i + 1}</span>
                          {l.id ? <Link to={`/locations/${l.id}`}>{l.name}</Link> : <span className="ins-plain">{l.name}</span>}
                          <span>
                            {fmt(l.players)} {l.players === 1 ? 'visitor' : 'visitors'}
                          </span>
                        </li>
                      ))}
                    </ol>
                  </>
                )}
              </>
            )}
          </section>
        </div>
      </div>
    </>
  );
}

