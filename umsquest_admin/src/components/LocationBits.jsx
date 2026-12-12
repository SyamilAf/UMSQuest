import { categoryOf, closedNow, formatDay, imageSrc, STATUS_LABEL } from '../data/locationsData';

export function LocationStatusChip({ status }) {
  const cls = status === 'active' ? 'chip-ok' : status === 'draft' ? 'chip-warn' : 'chip-muted';
  return <span className={`chip ${cls}`}>{STATUS_LABEL[status] ?? status}</span>;
}

/** "Tour" (or "Tour · Must see") on a tour stop, "Tour start" on an entry point. */
export function TourChips({ location }) {
  return (
    <>
      {location.touristHighlight && (
        <span className="chip chip-tour">{location.tourPriority === 'must_see' ? 'Tour · Must see' : 'Tour'}</span>
      )}
      {location.isEntryPoint && <span className="chip chip-muted">Tour start</span>}
    </>
  );
}

/** Shown while a location is closed for now (renovation, construction...). */
export function ClosedChip({ location }) {
  if (!closedNow(location)) return null;
  return <span className="chip chip-danger">{location.reopensOn ? `Closed until ${formatDay(location.reopensOn)}` : 'Closed for now'}</span>;
}

export function QuestCountChip({ count }) {
  return <span className="chip chip-muted">{count === 1 ? '1 quest' : `${count} quests`}</span>;
}

/** Cover thumbnail, or the category icon on a soft tile when there's no photo. */
export function LocationThumb({ location, size = 72, src }) {
  const image = src ?? imageSrc(location.coverThumb);
  const category = categoryOf(location.category);
  return (
    <span className="loc-thumb" style={{ width: size, height: size, fontSize: Math.round(size * 0.42) }}>
      {image ? <img src={image} alt="" /> : <span aria-hidden>{category.icon}</span>}
    </span>
  );
}

const MODE_LABEL = { gps: 'GPS check-in', photo: 'Photo', explore: 'Explore' };
const FREQ_LABEL = { daily: 'Daily', weekly: 'Weekly', special: 'Special' };

export function QuestMiniList({ quests, emptyText }) {
  if (quests.length === 0) return <p className="empty">{emptyText}</p>;
  return (
    <ul className="record-list">
      {quests.map((q) => (
        <li key={q.id}>
          <span className="record-icon">🎯</span>
          <span className="record-name">
            {q.name || 'Untitled quest'}
            <small>
              {' '}
              · {FREQ_LABEL[q.frequency] ?? q.frequency ?? 'Quest'}
              {q.mode ? ` · ${MODE_LABEL[q.mode] ?? q.mode}` : ''}
              {q.isActive === false ? ' · inactive' : ''}
            </small>
          </span>
          {q.points != null && <time>{q.points} pts</time>}
        </li>
      ))}
    </ul>
  );
}
