import { Link } from 'react-router-dom';
import { MODULES } from '../config/modules';
import { useDashboardData } from '../data/dashboardData';
import { maintenancePhase, useAppStatus } from '../data/settingsData';
import { useMinuteTick } from '../data/notificationsData';

const fmt = (n) => (n == null ? '—' : n.toLocaleString('en-MY'));

function timeAgo(date) {
  const s = Math.max(0, Math.floor((Date.now() - date.getTime()) / 1000));
  if (s < 60) return 'just now';
  const m = Math.floor(s / 60);
  if (m < 60) return `${m}m ago`;
  const h = Math.floor(m / 60);
  if (h < 24) return `${h}h ago`;
  const d = Math.floor(h / 24);
  if (d < 7) return `${d}d ago`;
  return date.toLocaleDateString('en-MY', { day: 'numeric', month: 'short' });
}

const ACTIVITY_ICON = { quest: '🎯', reward: '🎁', feedback: '💬', signup: '👋' };

function StatCard({ icon, label, value, sub, sub2, to }) {
  return (
    <Link to={to} className="stat-card">
      <span className="stat-icon">{icon}</span>
      <span className="stat-label">{label}</span>
      <strong className="stat-value">{fmt(value)}</strong>
      <span className="stat-sub">{sub}</span>
      {sub2 && <span className="stat-sub">{sub2}</span>}
    </Link>
  );
}

export default function DashboardPage() {
  const { stats, moduleCounts, activity, activityLoading, topPlayers, topPlayersLoading } = useDashboardData();
  const { status, loading: statusLoading } = useAppStatus();
  const now = useMinuteTick();
  const phase = maintenancePhase(status, new Date(now));

  return (
    <div className="dashboard">
      <section className="hero">
        <div>
          <span className="hero-eyebrow">Welcome back, Admin</span>
          <h2>UMSQuest Control Center</h2>
          {!statusLoading && (
            <Link to="/settings/maintenance" className={`status-chip ${phase === 'active' ? 'warn' : 'ok'}`}>
              <span className="status-dot" />
              {phase === 'active' ? 'Mobile app in maintenance' : phase === 'scheduled' ? 'Mobile app online · maintenance scheduled' : 'Mobile app online'}
            </Link>
          )}
        </div>
        <span className="hero-icon">🛠️</span>
      </section>

      <section className="stat-grid">
        <StatCard
          icon="👥"
          label="Total Users"
          value={stats.players}
          sub={stats.registered == null ? ' ' : `${fmt(stats.registered)} registered · ${fmt(stats.guests)} guests`}
          sub2={stats.visitors == null ? ' ' : `${fmt(stats.students)} students · ${fmt(stats.visitors)} visitors`}
          to="/users"
        />
        <StatCard
          icon="🎯"
          label="Active Quests"
          value={stats.activeQuests}
          sub={stats.studentOnlyQuests == null ? ' ' : `${fmt(stats.studentOnlyQuests)} student-only`}
          to="/quests"
        />
        <StatCard
          icon="🎁"
          label="Reward Claims"
          value={stats.claimsTotal}
          sub={stats.claimsWeek == null ? ' ' : `${fmt(stats.claimsWeek)} this week`}
          to="/rewards"
        />
        <StatCard
          icon="💬"
          label="New Feedback"
          value={stats.newFeedback}
          sub={stats.feedbackTotal == null ? ' ' : `${fmt(stats.feedbackTotal)} total`}
          to="/insights?tab=feedback&status=New"
        />
      </section>

      <div className="dash-columns">
        <section className="panel">
          <div className="panel-head">
            <h3>Modules</h3>
            <span className="pill">{MODULES.length}</span>
          </div>
          <div className="module-grid">
            {MODULES.map((m) => {
              const count = moduleCounts[m.key];
              return (
                <Link key={m.key} to={m.path} className="module-card">
                  <span className="module-icon" style={{ background: m.tint }}>
                    {m.icon}
                  </span>
                  <span className="module-name">{m.title}</span>
                  {count != null && (
                    <span className={`module-count ${m.key === 'insights' && count > 0 ? 'alert' : ''} ${count === 'Live' ? 'live' : ''}`}>
                      {typeof count === 'number' ? fmt(count) : count}
                    </span>
                  )}
                  <span className="module-arrow">›</span>
                </Link>
              );
            })}
          </div>
        </section>

        <div className="side-stack">
          <section className="panel">
            <div className="panel-head">
              <h3>Recent Activity</h3>
              <span className="live-tag">
                <span className="live-dot" /> Live
              </span>
            </div>
            {activityLoading ? (
              <p className="empty">Loading…</p>
            ) : activity.length === 0 ? (
              <p className="empty">No player activity yet.</p>
            ) : (
              <ul className="activity-list">
                {activity.map((a) => (
                  <li key={a.id}>
                    <span className="activity-icon">{ACTIVITY_ICON[a.kind]}</span>
                    <span className="activity-text">
                      <strong>{a.who ?? '…'}</strong> {a.what}
                    </span>
                    <time>{timeAgo(a.at)}</time>
                  </li>
                ))}
              </ul>
            )}
          </section>

          <section className="panel">
            <div className="panel-head">
              <h3>Top Players</h3>
              <Link to="/leaderboard" className="panel-link">
                View all
              </Link>
            </div>
            {topPlayersLoading ? (
              <p className="empty">Loading…</p>
            ) : topPlayers.length === 0 ? (
              <p className="empty">No players on the leaderboard yet.</p>
            ) : (
              <ol className="top-list">
                {topPlayers.map((p, i) => (
                  <li key={p.id}>
                    <span className={`rank rank-${i + 1}`}>{i + 1}</span>
                    <span className="top-avatar">
                      {p.photoBase64 ? (
                        <img src={`data:image/jpeg;base64,${p.photoBase64}`} alt="" />
                      ) : (
                        (p.displayName || '?').charAt(0).toUpperCase()
                      )}
                    </span>
                    <span className="top-name">
                      <strong>{p.displayName || 'Explorer'}</strong>
                      <span>
                        Lv {p.level ?? 1} · {p.userType === 'student' ? 'Student' : 'Visitor'}
                      </span>
                    </span>
                    <span className="top-points">{fmt(p.totalPoints ?? 0)} pts</span>
                  </li>
                ))}
              </ol>
            )}
          </section>
        </div>
      </div>
    </div>
  );
}
