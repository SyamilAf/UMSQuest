import { lazy, Suspense, useEffect, useMemo, useState } from 'react';
import { Link, useLocation, useNavigate } from 'react-router-dom';
import { useAuth } from '../auth/AuthContext';
import ConfirmDialog from '../components/ConfirmDialog';
import { ActiveSwitch, PathTypeChip } from '../components/CampusPathBits';
import { timeAgo } from '../components/FeedbackBits';
import { deleteCampusPath, setCampusPathActive } from '../data/campusPathActions';
import { CAMPUS_PATH_TYPES, formatPathLength, pathConnections, useCampusPaths } from '../data/campusPathsData';
import { useLocations } from '../data/locationsData';
import { formatInZone, useGeneralSettings } from '../data/settingsData';

const PathMap = lazy(() => import('../components/PathMap'));

const fmt = (n) => n.toLocaleString('en-MY');
const joinsNote = (joins = []) =>
  joins.length === 0 ? '' : ` It joins ${joins.map((c) => `“${c.name}”`).join(', ')}, which will stay but no longer connect through it.`;
const ACTIVE_FILTERS = [
  { value: 'all', label: 'All' },
  { value: 'active', label: 'In use' },
  { value: 'inactive', label: 'Off' },
];

export default function CampusPathsPage() {
  const navigate = useNavigate();
  const routerLocation = useLocation();
  const { user: admin } = useAuth();
  const { paths, loading, error } = useCampusPaths();
  const { locations } = useLocations();
  const { general } = useGeneralSettings();

  const [search, setSearch] = useState('');
  const [active, setActive] = useState('all');
  const [type, setType] = useState('all');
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

  const counts = useMemo(() => {
    const on = paths.filter((p) => p.active);
    return {
      total: paths.length,
      active: on.length,
      inactive: paths.length - on.length,
      activeLength: on.reduce((sum, p) => sum + p.lengthMeters, 0),
    };
  }, [paths]);

  // Which shortcuts share a point with which (see pathConnections).
  const links = useMemo(() => pathConnections(paths), [paths]);
  const filtered = useMemo(() => {
    const term = search.trim().toLowerCase();
    return paths.filter((p) => {
      if (active === 'active' && !p.active) return false;
      if (active === 'inactive' && p.active) return false;
      if (type !== 'all' && p.type !== type) return false;
      return !term || p.name.toLowerCase().includes(term) || p.note.toLowerCase().includes(term);
    });
  }, [paths, search, active, type]);

  const placed = useMemo(() => locations.filter((l) => l.latitude != null), [locations]);
  const filtersActive = search || active !== 'all' || type !== 'all';

  async function toggle(path, next) {
    setBusyId(path.id);
    try {
      await setCampusPathActive(path.id, next, admin?.uid ?? null);
      setToast(next ? `“${path.name}” is in use` : `“${path.name}” is off`);
    } catch (err) {
      console.warn('[toggle shortcut]', err);
      setToast(err?.code === 'permission-denied' ? 'Firestore blocked this change. Check that the latest rules are published.' : 'Could not change it. Please try again.');
    } finally {
      setBusyId(null);
    }
  }

  return (
    <div className="page-stack">
      <section className="stat-grid">
        <div className="stat-card static">
          <span className="stat-icon">🚶</span>
          <span className="stat-label">Total Shortcuts</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.total)}</strong>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">✅</span>
          <span className="stat-label">In Use</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.active)}</strong>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">⏸️</span>
          <span className="stat-label">Off</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.inactive)}</strong>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">📏</span>
          <span className="stat-label">Length In Use</span>
          <strong className="stat-value">{loading ? '—' : formatPathLength(counts.activeLength)}</strong>
        </div>
      </section>

      <section className="panel">
        <div className="panel-head">
          <div className="panel-head-title">
            <h3>Shortcuts map</h3>
          </div>
          <div className="path-legend">
            {CAMPUS_PATH_TYPES.map((t) => (
              <span key={t.key}>
                <i className="path-swatch" style={{ background: t.color }} aria-hidden />
                {t.label}
              </span>
            ))}
            <span>
              <i className="path-swatch dashed" aria-hidden />
              Off
            </span>
            <span>
              <i className="path-joint join" aria-hidden />
              Joined
            </span>
            <span>
              <i className="path-joint" aria-hidden />
              Loose end
            </span>
          </div>
        </div>
        <p className="form-hint top path-map-hint">
          Walking shortcuts that Mapbox's map is missing. The app adds the ones in use to its walking routes. Click a line to edit it.
        </p>
        <Suspense fallback={<div className="map-frame path-overview" />}>
          <PathMap className="path-overview" paths={paths} locations={placed} onPathClick={(id) => navigate(`/shortcuts/${id}/edit`)} />
        </Suspense>
      </section>

      <section className="panel">
        <div className="panel-head">
          <div className="panel-head-title">
            <h3>Shortcuts</h3>
            {!loading && (
              <span className="pill">{filtersActive ? `${fmt(filtered.length)} of ${fmt(paths.length)}` : fmt(paths.length)}</span>
            )}
          </div>
          <Link to="/shortcuts/new" className="btn btn-primary">
            <span aria-hidden>＋</span> Add Shortcut
          </Link>
        </div>

        <div className="toolbar">
          <label className="search-box">
            <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" aria-hidden>
              <circle cx="11" cy="11" r="7" />
              <path d="m20 20-3.5-3.5" />
            </svg>
            <input type="search" placeholder="Search name or note" value={search} onChange={(e) => setSearch(e.target.value)} />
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
            <select className="select" value={type} onChange={(e) => setType(e.target.value)}>
              <option value="all">All types</option>
              {CAMPUS_PATH_TYPES.map((t) => (
                <option key={t.key} value={t.key}>
                  {t.label}
                </option>
              ))}
            </select>
          </div>
        </div>

        {error ? (
          <p className="empty">Could not load shortcuts ({error.code}). Check that the Firestore rules are published.</p>
        ) : loading ? (
          <p className="empty">Loading shortcuts…</p>
        ) : filtered.length === 0 ? (
          <p className="empty">
            {paths.length === 0 ? 'No shortcuts yet. Add stairs, footpaths or covered walkways the map is missing.' : 'No shortcuts match these filters.'}
          </p>
        ) : (
          <div className="path-table" role="table" aria-label="Campus shortcuts">
            <div className="path-row head" role="row">
              <span role="columnheader">Name</span>
              <span role="columnheader">Type</span>
              <span role="columnheader">Length</span>
              <span role="columnheader">In use</span>
              <span role="columnheader">Last updated</span>
              <span role="columnheader" className="sr-only">
                Actions
              </span>
            </div>
            {filtered.map((p) => (
              <div key={p.id} className={`path-row ${p.active ? '' : 'off'}`} role="row">
                <span role="cell" className="path-name">
                  <Link to={`/shortcuts/${p.id}/edit`}>{p.name}</Link>
                  {p.note && <small>{p.note}</small>}
                  {links[p.id]?.length > 0 && (
                    <small className="path-links">
                      <span aria-hidden>🔗</span> Joins{' '}
                      {links[p.id].map((c, i) => (
                        <span key={c.id}>
                          {i > 0 && ', '}
                          <Link to={`/shortcuts/${c.id}/edit`} title={`This ${c.at} meets its ${c.on}`}>
                            {c.name}
                          </Link>
                          {!c.active && ' (off)'}
                        </span>
                      ))}
                    </small>
                  )}
                </span>
                <span role="cell">
                  <PathTypeChip type={p.type} />
                </span>
                <span role="cell" className="path-num">
                  {formatPathLength(p.lengthMeters)}
                  <small>{p.points.length} points</small>
                </span>
                <span role="cell">
                  <ActiveSwitch
                    checked={p.active}
                    disabled={busyId === p.id}
                    label={`Use “${p.name}” in the app`}
                    onChange={(next) => toggle(p, next)}
                  />
                </span>
                <span role="cell" className="path-updated" title={p.updatedAt ? formatInZone(p.updatedAt, general.timeZone) : ''}>
                  {timeAgo(p.updatedAt)}
                </span>
                <span role="cell" className="path-actions">
                  <Link to={`/shortcuts/${p.id}/edit`} className="btn btn-ghost">
                    Edit
                  </Link>
                  <button type="button" className="btn btn-ghost-danger" onClick={() => setDeleting(p)}>
                    Delete
                  </button>
                </span>
              </div>
            ))}
          </div>
        )}
      </section>

      {deleting && (
        <ConfirmDialog
          title="Delete this shortcut?"
          message={`“${deleting.name}” will be removed and the app stops using it.${joinsNote(links[deleting.id])} To keep it but stop using it, switch it off instead.`}
          confirmLabel="Delete shortcut"
          onCancel={() => setDeleting(null)}
          onConfirm={async () => {
            await deleteCampusPath(deleting.id);
            setDeleting(null);
            setToast('Shortcut deleted');
          }}
        />
      )}

      {toast && <div className="toast page-toast" role="status">{toast}</div>}
    </div>
  );
}
