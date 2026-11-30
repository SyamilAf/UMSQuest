import { useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import Avatar from './Avatar';
import { QuestStatusChip, QuestThumb } from './QuestBits';
import { PHASES } from '../data/leaderboardEvents';

const fmt = (n) => (n ?? 0).toLocaleString('en-MY');

/** 1 … 4 5 6 … 20 */
export function pageList(page, pages) {
  const set = new Set([1, pages, page - 1, page, page + 1].filter((n) => n >= 1 && n <= pages));
  const sorted = [...set].sort((a, b) => a - b);
  const out = [];
  sorted.forEach((n, i) => {
    if (i > 0 && n - sorted[i - 1] > 1) out.push(`gap-${n}`);
    out.push(n);
  });
  return out;
}

export const PAGE_SIZES = [25, 50, 100];

export function Pager({ start, shown, total, page, pages, onPage, pageSize, onPageSize, unit = 'players' }) {
  return (
    <div className="lb-pager">
      <span className="lb-pager-info">
        Showing {fmt(start + 1)}–{fmt(start + shown)} of {fmt(total)}
      </span>
      {pages > 1 && (
        <nav className="lb-pages" aria-label="Pages">
          <button type="button" onClick={() => onPage(page - 1)} disabled={page === 1} aria-label="Previous page">
            ‹
          </button>
          {pageList(page, pages).map((n) =>
            typeof n === 'string' ? (
              <i key={n}>…</i>
            ) : (
              <button
                key={n}
                type="button"
                className={n === page ? 'on' : ''}
                aria-current={n === page ? 'page' : undefined}
                onClick={() => onPage(n)}
              >
                {fmt(n)}
              </button>
            ),
          )}
          <button type="button" onClick={() => onPage(page + 1)} disabled={page === pages} aria-label="Next page">
            ›
          </button>
        </nav>
      )}
      <select
        className="select lb-page-size"
        value={pageSize}
        onChange={(e) => onPageSize(Number(e.target.value))}
        aria-label={`${unit} per page`}
      >
        {PAGE_SIZES.map((n) => (
          <option key={n} value={n}>
            {n} per page
          </option>
        ))}
      </select>
    </div>
  );
}

/** One ranked player. */
export function RankRow({ id, rank, name, photoBase64, meta, score, unit = 'points', selected, flash, onClick }) {
  return (
    <li id={`lb-row-${id}`}>
      <button type="button" className={`lb-row ${selected ? 'selected' : ''} ${flash ? 'flash' : ''}`} onClick={onClick}>
        <span className={`lb-rank ${rank <= 3 ? `top top-${rank}` : ''}`}>#{fmt(rank)}</span>
        <Avatar name={name} photoBase64={photoBase64} size={42} />
        <span className="lb-row-body">
          <strong>{name}</strong>
          <span>{meta.filter(Boolean).join(' · ')}</span>
        </span>
        <span className="lb-score">
          <strong>{fmt(score)}</strong>
          <small>{unit}</small>
        </span>
        <span className="module-arrow">›</span>
      </button>
    </li>
  );
}

export function PhaseChip({ phase }) {
  const p = PHASES[phase] ?? PHASES.draft;
  return (
    <span className={`chip ${p.chip}`}>
      {phase === 'live' && <i className="live-dot lb-live-dot" aria-hidden />}
      {p.label}
    </span>
  );
}

export function EventIcon({ icon, size = 56 }) {
  return (
    <span className="lb-event-icon" style={{ width: size, height: size, fontSize: Math.round(size * 0.5) }} aria-hidden>
      {icon}
    </span>
  );
}

/** Search + checkbox list of quests. */
export function QuestMultiPicker({ quests, value, onChange, disabled }) {
  const [term, setTerm] = useState('');
  const list = useMemo(() => {
    const t = term.trim().toLowerCase();
    return [...quests]
      .filter((q) => !t || q.name.toLowerCase().includes(t))
      .sort((a, b) => Number(value.includes(b.id)) - Number(value.includes(a.id)) || a.name.localeCompare(b.name));
  }, [quests, term, value]);
  const toggle = (id) => onChange(value.includes(id) ? value.filter((x) => x !== id) : [...value, id]);

  return (
    <div className="quest-picker">
      <label className="search-box">
        <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" aria-hidden>
          <circle cx="11" cy="11" r="7" />
          <path d="m20 20-3.5-3.5" />
        </svg>
        <input type="search" placeholder="Search quests" value={term} onChange={(e) => setTerm(e.target.value)} />
      </label>
      {quests.length === 0 ? (
        <p className="empty small">
          No quests yet. <Link to="/quests/new">Create one in Quest Management</Link>.
        </p>
      ) : (
        <ul className="quest-pick-list">
          {list.map((q) => {
            const checked = value.includes(q.id);
            return (
              <li key={q.id}>
                <label className={`quest-pick ${checked ? 'on' : ''} ${disabled ? 'disabled' : ''}`}>
                  <input type="checkbox" checked={checked} disabled={disabled} onChange={() => toggle(q.id)} />
                  <QuestThumb quest={q} size={40} />
                  <span className="quest-pick-body">
                    <strong>{q.name}</strong>
                    <small>
                      {fmt(q.points)} points{q.isStudentOnly ? ' · Student only' : ''}
                    </small>
                  </span>
                  <QuestStatusChip status={q.status} />
                </label>
              </li>
            );
          })}
        </ul>
      )}
    </div>
  );
}
