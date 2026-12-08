import { useEffect, useMemo, useState } from 'react';
import { Link, useLocation, useNavigate } from 'react-router-dom';
import { useAuth } from '../auth/AuthContext';
import ConfirmDialog from '../components/ConfirmDialog';
import { ActiveSwitch } from '../components/CampusPathBits';
import { BmMissingChip } from '../components/LangBits';
import { TourThumb } from '../components/TourBits';
import { deleteTour, setTourActive } from '../data/tourActions';
import { useLocations } from '../data/locationsData';
import { TOUR_THEMES, formatMinutes, stopProblem, themeLabel, tourSummary, travelModeOf, useTours } from '../data/toursData';
import { bmMissing } from '../data/translations';

const fmt = (n) => n.toLocaleString('en-MY');
const ACTIVE_FILTERS = [
  { value: 'all', label: 'All' },
  { value: 'active', label: 'Active' },
  { value: 'inactive', label: 'Off' },
];

export default function ToursPage() {
  const navigate = useNavigate();
  const routerLocation = useLocation();
  const { user: admin } = useAuth();
  const { tours, loading, error } = useTours();
  const { locations, loading: locationsLoading } = useLocations();

  const [search, setSearch] = useState('');
  const [active, setActive] = useState('all');
  const [theme, setTheme] = useState('all');
  const [busyId, setBusyId] = useState(null);
  const [deleting, setDeleting] = useState(null);
  const [toast, setToast] = useState(routerLocation.state?.toast ?? '');

  useEffect(() => {
    if (!toast) return undefined;
    const t = setTimeout(() => setToast(''), 2600);
    return () => clearTimeout(t);
  }, [toast]);

  // Clear the one-time toast from navigation state so a refresh doesn't repeat it.
  useEffect(() => {
    if (routerLocation.state?.toast) navigate(routerLocation.pathname, { replace: true, state: null });
  }, []); // eslint-disable-line react-hooks/exhaustive-deps

  const byId = useMemo(() => Object.fromEntries(locations.map((l) => [l.id, l])), [locations]);
  const summaries = useMemo(() => Object.fromEntries(tours.map((t) => [t.id, tourSummary(t, byId)])), [tours, byId]);

  const counts = useMemo(
    () => ({
      total: tours.length,
      active: tours.filter((t) => t.active).length,
      stops: locations.filter((l) => !stopProblem(l)).length,
      starts: locations.filter((l) => l.isEntryPoint && l.status === 'active').length,
    }),
    [tours, locations],
  );

  const filtered = useMemo(() => {
    const term = search.trim().toLowerCase();
    return tours.filter((t) => {
      if (active === 'active' && !t.active) return false;
      if (active === 'inactive' && t.active) return false;
      if (theme !== 'all' && t.theme !== theme) return false;
      return !term || t.name.toLowerCase().includes(term) || t.description.toLowerCase().includes(term);
    });
  }, [tours, search, active, theme]);
  const filtersActive = search || active !== 'all' || theme !== 'all';

  async function toggle(tour, next) {
    setBusyId(tour.id);
    try {
      await setTourActive(tour.id, next, admin?.uid ?? null);
      setToast(next ? `“${tour.name}” is active` : `“${tour.name}” is off`);
    } catch (err) {
      console.warn('[toggle tour]', err);
      setToast(err?.code === 'permission-denied' ? 'Firestore blocked this change. Check that the latest rules are published.' : 'Could not change it. Please try again.');
    } finally {
      setBusyId(null);
    }
  }

  return (
    <div className="page-stack">
      <section className="stat-grid">
        <div className="stat-card static">
          <span className="stat-icon">🗺️</span>
          <span className="stat-label">Curated Tours</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.total)}</strong>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">✅</span>
          <span className="stat-label">Active</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.active)}</strong>
        </div>
        <div className="stat-card static" title="Active places with “Include in visitor tours” on, in Location Management">
          <span className="stat-icon">📍</span>
          <span className="stat-label">Tour Stops</span>
          <strong className="stat-value">{locationsLoading ? '—' : fmt(counts.stops)}</strong>
        </div>
        <div className="stat-card static" title="Active places marked “Good place to start a tour”, in Location Management">
          <span className="stat-icon">🚩</span>
          <span className="stat-label">Tour Starts</span>
          <strong className="stat-value">{locationsLoading ? '—' : fmt(counts.starts)}</strong>
        </div>
      </section>

      <p className="tour-page-note">
        Visitors can always get a personal tour: the app picks from every tour stop using their position, time and interests.
        Curated tours below are optional themed sets. The app orders the stops from each visitor’s position.{' '}
        <Link to="/locations?tour=stops" className="link-btn">
          See the tour stops in Location Management →
        </Link>
      </p>

      <section className="panel">
        <div className="panel-head">
          <div className="panel-head-title">
            <h3>Curated tours</h3>
            {!loading && <span className="pill">{filtersActive ? `${fmt(filtered.length)} of ${fmt(tours.length)}` : fmt(tours.length)}</span>}
          </div>
          <Link to="/tours/new" className="btn btn-primary">
            <span aria-hidden>＋</span> Add Tour
          </Link>
        </div>

        <div className="toolbar">
          <label className="search-box">
            <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" aria-hidden>
              <circle cx="11" cy="11" r="7" />
              <path d="m20 20-3.5-3.5" />
            </svg>
            <input type="search" placeholder="Search name or description" value={search} onChange={(e) => setSearch(e.target.value)} />
          </label>
          <div className="toolbar-filters">
            <div className="segmented" role="tablist">
              {ACTIVE_FILTERS.map((o) => (
                <button
                  key={o.value}
                  type="button"
                  role="tab"
                  aria-selected={active === o.value}
                  className={active === o.value ? 'on' : ''}
                  onClick={() => setActive(o.value)}
                >
                  {o.label}
                </button>
              ))}
            </div>
            <select className="select" value={theme} onChange={(e) => setTheme(e.target.value)} aria-label="Theme">
              <option value="all">All themes</option>
              {TOUR_THEMES.map((t) => (
                <option key={t.key} value={t.key}>
                  {t.label}
                </option>
              ))}
            </select>
          </div>
        </div>

        {error ? (
          <p className="empty">Could not load tours ({error.code}). Check that the Firestore rules are published.</p>
        ) : loading ? (
          <p className="empty">Loading tours…</p>
        ) : filtered.length === 0 ? (
          <p className="empty">
            {tours.length === 0
              ? 'No curated tours yet. Add one to group tour stops around a theme, like heritage or nature.'
              : 'No tours match these filters.'}
          </p>
        ) : (
          <div className="path-table tour-table" role="table" aria-label="Curated tours">
            <div className="path-row tour-row head" role="row">
              <span role="columnheader">Tour</span>
              <span role="columnheader">Theme</span>
              <span role="columnheader">Stops</span>
              <span role="columnheader">Travel</span>
              <span role="columnheader">Active</span>
              <span role="columnheader">Order</span>
              <span role="columnheader" className="sr-only">
                Actions
              </span>
            </div>
            {filtered.map((t) => {
              const s = summaries[t.id];
              return (
                <div key={t.id} className={`path-row tour-row ${t.active ? '' : 'off'}`} role="row">
                  <span role="cell" className="tour-name-cell">
                    <TourThumb tour={t} size={48} />
                    <span className="path-name">
                      <Link to={`/tours/${t.id}/edit`}>{t.name}</Link>
                      {t.description && <small>{t.description}</small>}
                      {bmMissing(t) && (
                        <span className="tour-row-chips">
                          <BmMissingChip />
                        </span>
                      )}
                    </span>
                  </span>
                  <span role="cell">
                    <span className="chip chip-tag">{themeLabel(t.theme)}</span>
                  </span>
                  <span role="cell" className="path-num">
                    {locationsLoading ? '—' : s.usableCount === 1 ? '1 stop' : `${fmt(s.usableCount)} stops`}
                    {!locationsLoading &&
                      (s.problemCount > 0 ? (
                        <small className="pick-problem">{s.problemCount} unavailable</small>
                      ) : (
                        <small>{formatMinutes(s.visitMinutes)} at stops</small>
                      ))}
                  </span>
                  <span role="cell" className="path-updated">
                    <span aria-hidden>{travelModeOf(t.travelMode).icon}</span> {travelModeOf(t.travelMode).label}
                  </span>
                  <span role="cell">
                    <ActiveSwitch checked={t.active} disabled={busyId === t.id} label={`Offer “${t.name}” in the app`} onChange={(next) => toggle(t, next)} />
                  </span>
                  <span role="cell" className="path-num">
                    {t.displayOrder ?? '—'}
                  </span>
                  <span role="cell" className="path-actions">
                    <Link to={`/tours/${t.id}/edit`} className="btn btn-ghost">
                      Edit
                    </Link>
                    <button type="button" className="btn btn-ghost-danger" onClick={() => setDeleting(t)}>
                      Delete
                    </button>
                  </span>
                </div>
              );
            })}
          </div>
        )}
      </section>

      {deleting && (
        <ConfirmDialog
          title="Delete this tour?"
          message={`“${deleting.name}” and its cover photo will be removed, and visitors can no longer start it. Players’ past tour progress is kept. To keep it but hide it, switch it off instead.`}
          confirmLabel="Delete tour"
          onCancel={() => setDeleting(null)}
          onConfirm={async () => {
            await deleteTour(deleting.id);
            setDeleting(null);
            setToast('Tour deleted');
          }}
        />
      )}

      {toast && <div className="toast page-toast" role="status">{toast}</div>}
    </div>
  );
}
