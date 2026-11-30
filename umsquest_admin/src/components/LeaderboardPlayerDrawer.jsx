import { useEffect, useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import Avatar from './Avatar';
import { TypeChip } from './UserChips';
import { pointsHistory } from '../data/leaderboardData';
import { rangeText } from '../data/leaderboardEvents';
import { typeOf } from '../data/questsData';
import { useCatalog, useUserDetails } from '../data/usersData';
import { csvDateTime, downloadCsv, fileDate, toCsv } from '../utils/csv';

const fmt = (n) => (n ?? 0).toLocaleString('en-MY');
const dateOnly = (d) => (d ? d.toLocaleDateString('en-MY', { day: 'numeric', month: 'short', year: 'numeric' }) : '—');
const dateTime = (d) =>
  d
    ? d.toLocaleString('en-MY', { day: 'numeric', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit' })
    : '—';
const monthKey = (d) => (d ? `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}` : 'unknown');
const monthLabel = (d) => (d ? d.toLocaleDateString('en-MY', { month: 'long', year: 'numeric' }) : 'Unknown date');

const VIEWS = [
  { value: 'quest', label: 'By quest' },
  { value: 'timeline', label: 'Timeline' },
];
const STEP = 10;

const modeIcon = (mode) => (mode ? typeOf(mode).icon : '🎯');

function QuestRow({ q }) {
  const [open, setOpen] = useState(false);
  return (
    <li className={`lb-quest ${open ? 'open' : ''}`}>
      <button type="button" className="lb-quest-head" onClick={() => setOpen((v) => !v)} aria-expanded={open}>
        <span className="record-icon">{modeIcon(q.mode)}</span>
        <span className="lb-quest-name">
          <strong>{q.name}</strong>
          <small>
            {q.count === 1 ? 'Completed once' : `Completed ${fmt(q.count)} times`}
            {q.studentQuest && ' · Student quest'}
            {q.removed && ' · Quest removed'}
            {' · '}last {dateOnly(q.last)}
          </small>
        </span>
        <span className="lb-plus">+{fmt(q.points)}</span>
        <span className="lb-caret" aria-hidden>
          ›
        </span>
      </button>
      {open && (
        <ul className="lb-completions">
          {q.completions.map((c, i) => (
            <li key={i}>
              <time>{dateTime(c.at)}</time>
              {c.legacy && <span className="chip chip-muted">Before snapshots</span>}
              <span className="lb-plus small">+{fmt(c.points)}</span>
            </li>
          ))}
        </ul>
      )}
    </li>
  );
}

function Timeline({ items }) {
  const groups = [];
  for (const c of items) {
    const key = monthKey(c.at);
    let g = groups[groups.length - 1];
    if (!g || g.key !== key) {
      g = { key, label: monthLabel(c.at), points: 0, items: [] };
      groups.push(g);
    }
    g.points += c.points;
    g.items.push(c);
  }
  return (
    <div className="lb-timeline">
      {groups.map((g) => (
        <section key={g.key}>
          <header>
            <span>{g.label}</span>
            <span>+{fmt(g.points)}</span>
          </header>
          <ul className="record-list">
            {g.items.map((c, i) => (
              <li key={i}>
                <span className="record-icon">{modeIcon(c.mode)}</span>
                <span className="record-name">
                  {c.name}
                  <small> · {dateTime(c.at)}</small>
                </span>
                <span className="lb-plus small">+{fmt(c.points)}</span>
              </li>
            ))}
          </ul>
        </section>
      ))}
    </div>
  );
}

/**
 * player: { id, name, userType, photoBase64, totalPoints? }
 * ranks: [{ key, label, icon, rank }]
 * event (optional): only completions counted by that event are shown --
 *   { name, start, end, questIds (null = every quest), scoring, score, rank }
 */
export default function LeaderboardPlayerDrawer({ userId, player, ranks = [], event = null, loading, onClose }) {
  const details = useUserDetails(userId);
  const catalog = useCatalog();
  const [view, setView] = useState('quest');
  const [only, setOnly] = useState('all');
  const [visible, setVisible] = useState(STEP);

  useEffect(() => {
    const onKey = (e) => e.key === 'Escape' && onClose();
    window.addEventListener('keydown', onKey);
    const previous = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => {
      window.removeEventListener('keydown', onKey);
      document.body.style.overflow = previous;
    };
  }, [onClose]);

  useEffect(() => {
    setVisible(STEP);
  }, [view, only, userId]);

  const data = details.data;
  const history = useMemo(() => {
    if (!data) return null;
    const all = pointsHistory(data.completedQuests, catalog.quests);
    if (!event) return all;
    // Only what this event counts: inside its window, and its quests.
    const start = event.start.getTime();
    const end = event.end.getTime();
    const only = event.questIds ? new Set(event.questIds) : null;
    const counts = (c) => c.at && c.at.getTime() >= start && c.at.getTime() < end && (!only || only.has(c.questId));
    const byQuest = all.byQuest
      .map((q) => {
        const completions = q.completions.filter(counts);
        return { ...q, completions, count: completions.length, points: completions.reduce((s, c) => s + c.points, 0), last: completions[0]?.at };
      })
      .filter((q) => q.count > 0)
      .sort((a, b) => b.points - a.points);
    const timeline = all.timeline.filter(counts);
    return {
      byQuest,
      timeline,
      total: timeline.reduce((s, c) => s + c.points, 0),
      studentTotal: timeline.reduce((s, c) => s + (c.studentQuest ? c.points : 0), 0),
    };
  }, [data, catalog.quests, event]);

  const isStudent = player?.userType === 'student';
  const spent = useMemo(
    () =>
      data
        ? data.rewards.reduce((sum, r) => sum + (r.pointsSpent ?? catalog.rewards[r.rewardId]?.pointsCost ?? 0), 0)
        : 0,
    [data, catalog.rewards],
  );
  const xp = history ? history.timeline.reduce((s, c) => s + c.xp, 0) : 0;

  const byQuest = history ? history.byQuest.filter((q) => only === 'all' || q.studentQuest) : [];
  const timeline = history ? history.timeline.filter((c) => only === 'all' || c.studentQuest) : [];
  const list = view === 'quest' ? byQuest : timeline;

  // The leaderboard copy is written by the app; flag it if it's behind.
  const outOfDate = !event && history && player && typeof player.totalPoints === 'number' && history.total !== player.totalPoints;

  function exportHistory() {
    const csv = toCsv(history.timeline, [
      { label: 'Completed at', value: (c) => csvDateTime(c.at) },
      { label: 'Quest', value: (c) => c.name },
      { label: 'Quest type', value: (c) => (c.mode ? typeOf(c.mode).label : '') },
      { label: 'Student quest', value: (c) => (c.studentQuest ? 'Yes' : 'No') },
      { label: 'Points', value: (c) => c.points },
      { label: 'XP', value: (c) => c.xp },
    ]);
    const slug = (player?.name ?? 'player').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
    downloadCsv(`umsquest-${event ? 'event-' : ''}points-${slug || 'player'}-${fileDate()}.csv`, csv);
  }

  return (
    <div className="drawer-layer" role="dialog" aria-modal="true" aria-label="Player ranking details">
      <button type="button" className="drawer-backdrop" aria-label="Close" onClick={onClose} />
      <aside className="drawer">
        <button type="button" className="drawer-close" aria-label="Close" onClick={onClose}>
          ✕
        </button>

        {!player ? (
          <div className="drawer-body">
            <p className="empty">
              {loading ? 'Loading…' : 'This player isn’t on the leaderboard. Suspended accounts are left out.'}
            </p>
          </div>
        ) : (
          <div className="drawer-body">
            <header className="drawer-profile">
              <Avatar name={player.name} photoBase64={player.photoBase64} size={76} />
              <div>
                <h2>{player.name}</h2>
                <div className="drawer-chips">
                  <TypeChip type={player.userType} />
                  {ranks.map((r) => (
                    <span key={r.key} className={`chip lb-rank-chip ${r.rank <= 3 ? `top-${r.rank}` : ''}`}>
                      {r.icon} #{fmt(r.rank)} {r.label}
                    </span>
                  ))}
                </div>
              </div>
            </header>

            <div className="drawer-actions">
              <Link to={`/users/${player.id}`} className="btn btn-ghost">
                Open user profile
              </Link>
              {history && history.timeline.length > 0 && (
                <button type="button" className="btn btn-ghost" onClick={exportHistory}>
                  <span aria-hidden>⤓</span> Export points history
                </button>
              )}
            </div>

            {event ? (
              <section className="drawer-section">
                <div className="progress-tiles">
                  <div>
                    <span>Event score</span>
                    <strong>{fmt(event.score)}</strong>
                  </div>
                  <div>
                    <span>Event rank</span>
                    <strong>{event.rank ? `#${fmt(event.rank)}` : '—'}</strong>
                  </div>
                  <div>
                    <span>Quests</span>
                    <strong>{history ? fmt(history.timeline.length) : '—'}</strong>
                  </div>
                  <div>
                    <span>Points</span>
                    <strong>{history ? fmt(history.total) : '—'}</strong>
                  </div>
                </div>
                <p className="tile-note">
                  Counted in “{event.name}”: {rangeText(event.start, event.end)}
                  {event.questIds ? ` · ${event.questIds.length} selected ${event.questIds.length === 1 ? 'quest' : 'quests'}` : ''}
                </p>
                {history && history.timeline.length > 0 && history.total !== event.score && event.scoring !== 'quests' && (
                  <p className="tile-note">The event score updates at its next calculation.</p>
                )}
              </section>
            ) : (
            <section className="drawer-section">
              <div className="progress-tiles">
                <div>
                  <span>Points</span>
                  <strong>{history ? fmt(history.total) : '—'}</strong>
                </div>
                <div>
                  <span>{isStudent ? 'Student pts' : 'Rank'}</span>
                  <strong>
                    {isStudent ? (history ? fmt(history.studentTotal) : '—') : ranks[0] ? `#${fmt(ranks[0].rank)}` : '—'}
                  </strong>
                </div>
                <div>
                  <span>Quests</span>
                  <strong>{history ? fmt(history.timeline.length) : '—'}</strong>
                </div>
                <div>
                  <span>Level</span>
                  <strong>{history ? Math.floor(xp / 200) + 1 : '—'}</strong>
                </div>
              </div>
              {history && (
                <p className="tile-note">
                  {fmt(history.byQuest.length)} different {history.byQuest.length === 1 ? 'quest' : 'quests'} ·{' '}
                  {fmt(spent)} spent on rewards · {fmt(Math.max(0, history.total - spent))} available
                </p>
              )}
            </section>
            )}

            {outOfDate && (
              <div className="lb-note">
                <strong>Leaderboard shows {fmt(player.totalPoints)} points</strong>
                <span>
                  Their completion records add up to {fmt(history.total)}. The app updates their leaderboard entry the next
                  time they open it.
                </span>
              </div>
            )}

            {details.error ? (
              <p className="empty">Could not load this player’s points ({details.error.code}).</p>
            ) : details.loading || !history ? (
              <p className="empty">Loading points…</p>
            ) : (
              <section className="drawer-section">
                <div className="drawer-section-head">
                  <h4>{event ? 'Counted in this event' : 'Where the points came from'}</h4>
                  <span className="pill small">{fmt(view === 'quest' ? byQuest.length : timeline.length)}</span>
                </div>
                <div className="lb-history-controls">
                  <div className="segmented" role="tablist">
                    {VIEWS.map((o) => (
                      <button
                        key={o.value}
                        type="button"
                        role="tab"
                        aria-selected={view === o.value}
                        className={view === o.value ? 'on' : ''}
                        onClick={() => setView(o.value)}
                      >
                        {o.label}
                      </button>
                    ))}
                  </div>
                  {isStudent && (
                    <select className="select" value={only} onChange={(e) => setOnly(e.target.value)}>
                      <option value="all">All quests</option>
                      <option value="student">Student quests only</option>
                    </select>
                  )}
                </div>

                {list.length === 0 ? (
                  <p className="empty">
                    {history.timeline.length === 0
                      ? event
                        ? 'Nothing counted in this event yet.'
                        : 'No points earned yet.'
                      : 'No student quests completed yet.'}
                  </p>
                ) : view === 'quest' ? (
                  <ul className="lb-quests">
                    {byQuest.slice(0, visible).map((q) => (
                      <QuestRow key={q.questId} q={q} />
                    ))}
                  </ul>
                ) : (
                  <Timeline items={timeline.slice(0, visible)} />
                )}

                {list.length > visible && (
                  <button type="button" className="show-more" onClick={() => setVisible((v) => v + STEP * 3)}>
                    Show more ({fmt(list.length - visible)} left)
                  </button>
                )}
              </section>
            )}
          </div>
        )}
      </aside>
    </div>
  );
}
