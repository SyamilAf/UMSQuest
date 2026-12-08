import { useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import { LocationThumb } from './LocationBits';
import { TOUR_INTEREST_LABEL, TOUR_PRIORITY_LABEL, imageSrc } from '../data/locationsData';
import { stopProblem } from '../data/toursData';

export function TourActiveChip({ active }) {
  return <span className={`chip ${active ? 'chip-ok' : 'chip-muted'}`}>{active ? 'Active' : 'Off'}</span>;
}

/** Cover thumbnail, or a map on a soft tile when there's no photo. */
export function TourThumb({ tour, size = 56, src }) {
  const image = src ?? imageSrc(tour.coverThumb);
  return (
    <span className="loc-thumb" style={{ width: size, height: size, fontSize: Math.round(size * 0.42) }}>
      {image ? <img src={image} alt="" /> : <span aria-hidden>🗺️</span>}
    </span>
  );
}

const stopDetail = (l) =>
  [
    TOUR_PRIORITY_LABEL[l.tourPriority],
    l.visitMinutes ? `${l.visitMinutes} min` : null,
    l.interests.map((k) => TOUR_INTEREST_LABEL[k]).join(', ') || null,
  ]
    .filter(Boolean)
    .join(' · ');

/**
 * Tick the tour's stops from the tour-highlight locations. Chosen stops come
 * first; a chosen stop the app can't use shows why, and can only be removed.
 * locations: all normalized locations; value: the chosen IDs.
 */
export function StopPicker({ locations, value, onToggle }) {
  const [term, setTerm] = useState('');
  const byId = useMemo(() => Object.fromEntries(locations.map((l) => [l.id, l])), [locations]);

  const rows = useMemo(() => {
    const t = term.trim().toLowerCase();
    const chosen = value.map((id) => ({ id, location: byId[id], problem: stopProblem(byId[id]) }));
    const available = locations
      .filter((l) => !value.includes(l.id) && !stopProblem(l))
      .map((l) => ({ id: l.id, location: l, problem: null }));
    const name = (r) => r.location?.name ?? '';
    return [...chosen.sort((a, b) => name(a).localeCompare(name(b))), ...available.sort((a, b) => name(a).localeCompare(name(b)))].filter(
      (r) => !t || name(r).toLowerCase().includes(t),
    );
  }, [locations, byId, value, term]);

  const hasCandidates = locations.some((l) => !stopProblem(l));

  return (
    <div className="quest-picker">
      <label className="search-box">
        <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" aria-hidden>
          <circle cx="11" cy="11" r="7" />
          <path d="m20 20-3.5-3.5" />
        </svg>
        <input type="search" placeholder="Search tour stops" value={term} onChange={(e) => setTerm(e.target.value)} />
      </label>
      {!hasCandidates && value.length === 0 ? (
        <p className="empty small">
          No places are in visitor tours yet. Turn on “Include in visitor tours” on a location in{' '}
          <Link to="/locations">Location Management</Link>.
        </p>
      ) : rows.length === 0 ? (
        <p className="empty small">No tour stops match “{term.trim()}”.</p>
      ) : (
        <ul className="quest-pick-list">
          {rows.map(({ id, location, problem }) => {
            const checked = value.includes(id);
            return (
              <li key={id}>
                <label className={`quest-pick ${checked ? 'on' : ''} ${problem ? 'problem' : ''}`}>
                  <input type="checkbox" checked={checked} onChange={() => onToggle(id)} />
                  {location ? <LocationThumb location={location} size={40} /> : <span className="loc-thumb missing" aria-hidden>?</span>}
                  <span className="quest-pick-body">
                    <strong>{location?.name ?? 'Deleted location'}</strong>
                    <small className={problem ? 'pick-problem' : ''}>{problem ?? stopDetail(location)}</small>
                  </span>
                  {location?.isEntryPoint && <span className="chip chip-muted">Tour start</span>}
                </label>
              </li>
            );
          })}
        </ul>
      )}
    </div>
  );
}
