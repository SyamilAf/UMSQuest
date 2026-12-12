import { useEffect, useMemo, useState } from 'react';
import { Link, useLocation, useNavigate, useParams } from 'react-router-dom';
import { useAuth } from '../auth/AuthContext';
import LocationDetailDrawer from '../components/LocationDetailDrawer';
import { ClosedChip, LocationStatusChip, LocationThumb, QuestCountChip, TourChips } from '../components/LocationBits';
import { BmMissingChip } from '../components/LangBits';
import { BM_FILTERS, bmMissing } from '../data/translations';
import { importBuiltInLandmarks, missingBuiltIns } from '../data/locationActions';
import {
  LOCATION_CATEGORIES,
  categoryOf,
  questsForLocation,
  useLocations,
  useQuests,
} from '../data/locationsData';
import { useTours } from '../data/toursData';

const PAGE_SIZE = 25;
const fmt = (n) => n.toLocaleString('en-MY');

const STATUS_FILTERS = [
  { value: 'all', label: 'All' },
  { value: 'active', label: 'Active' },
  { value: 'draft', label: 'Draft' },
  { value: 'inactive', label: 'Inactive' },
];

const TOUR_FILTERS = [
  { value: 'all', label: 'Tours: any', test: () => true },
  { value: 'stops', label: 'Tour stops', test: (l) => l.touristHighlight },
  { value: 'must_see', label: 'Must see', test: (l) => l.touristHighlight && l.tourPriority === 'must_see' },
  { value: 'start', label: 'Tour starts', test: (l) => l.isEntryPoint },
  { value: 'none', label: 'Not in tours', test: (l) => !l.touristHighlight && !l.isEntryPoint },
];
const TOUR_TEST = Object.fromEntries(TOUR_FILTERS.map((o) => [o.value, o.test]));

export default function LocationsPage() {
  const { locationId } = useParams();
  const navigate = useNavigate();
  const routerLocation = useLocation();
  const { user: admin } = useAuth();
  const { locations, loading, error } = useLocations();
  const quests = useQuests();

  const [search, setSearch] = useState('');
  const [status, setStatus] = useState('all');
  const [category, setCategory] = useState('all');
  const [bmFilter, setBmFilter] = useState('all');
  // ?tour=stops etc. opens the list already filtered (linked from Campus Tours).
  const [tourFilter, setTourFilter] = useState(() => {
    const v = new URLSearchParams(routerLocation.search).get('tour');
    return TOUR_TEST[v] ? v : 'all';
  });
  const { tours } = useTours();
  const [visible, setVisible] = useState(PAGE_SIZE);
  const [importing, setImporting] = useState(false);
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

  const questsByLocation = useMemo(() => {
    const map = {};
    for (const l of locations) map[l.id] = questsForLocation(l, quests.docs);
    return map;
  }, [locations, quests.docs]);

  const counts = useMemo(
    () => ({
      total: locations.length,
      active: locations.filter((l) => l.status === 'active').length,
      withQuests: locations.filter((l) => (questsByLocation[l.id]?.length ?? 0) > 0).length,
      drafts: locations.filter((l) => l.status === 'draft').length,
    }),
    [locations, questsByLocation],
  );

  const filtered = useMemo(() => {
    const term = search.trim().toLowerCase();
    return locations.filter((l) => {
      if (status !== 'all' && l.status !== status) return false;
      if (category !== 'all' && l.category !== category) return false;
      if (bmFilter === 'missing' && !bmMissing(l)) return false;
      if (!TOUR_TEST[tourFilter](l)) return false;
      if (!term) return true;
      return (
        l.name.toLowerCase().includes(term) ||
        l.address.toLowerCase().includes(term) ||
        l.tags.some((t) => t.toLowerCase().includes(term))
      );
    });
  }, [locations, search, status, category, bmFilter, tourFilter]);

  const missing = loading ? [] : missingBuiltIns(locations);
  const selected = locationId ? locations.find((l) => l.id === locationId) : null;
  const filtersActive = search || status !== 'all' || category !== 'all' || bmFilter !== 'all' || tourFilter !== 'all';
  const tourCounts = useMemo(
    () => Object.fromEntries(TOUR_FILTERS.map((o) => [o.value, locations.filter(o.test).length])),
    [locations],
  );
  const bmMissingCount = useMemo(() => locations.filter((l) => bmMissing(l)).length, [locations]);
  const resetPaging = (setter) => (value) => {
    setter(value);
    setVisible(PAGE_SIZE);
  };

  async function handleImport() {
    setImporting(true);
    try {
      const n = await importBuiltInLandmarks(locations, admin?.uid ?? null);
      setToast(n === 1 ? '1 landmark imported' : `${n} landmarks imported`);
    } catch (err) {
      console.warn('[import landmarks]', err);
      setToast('Import failed. Check that the latest rules are published.');
    } finally {
      setImporting(false);
    }
  }

  return (
    <div className="page-stack">
      <section className="stat-grid">
        <div className="stat-card static">
          <span className="stat-icon">📍</span>
          <span className="stat-label">Total Locations</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.total)}</strong>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">✅</span>
          <span className="stat-label">Active</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.active)}</strong>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">🎯</span>
          <span className="stat-label">With Quests</span>
          <strong className="stat-value">{loading || quests.loading ? '—' : fmt(counts.withQuests)}</strong>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">📝</span>
          <span className="stat-label">Drafts</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.drafts)}</strong>
        </div>
      </section>

      {missing.length > 0 && (
        <section className="import-banner">
          <span className="import-icon">📦</span>
          <div>
            <strong>
              {missing.length === 1
                ? "1 of the app's built-in landmarks isn't managed here yet"
                : `${missing.length} of the app's built-in landmarks aren't managed here yet`}
            </strong>
            <span>{missing.map((m) => m.name).join(', ')}</span>
          </div>
          <button type="button" className="btn btn-primary" onClick={handleImport} disabled={importing}>
            {importing ? 'Importing…' : 'Import landmarks'}
          </button>
        </section>
      )}

      <section className="panel">
        <div className="panel-head">
          <div className="panel-head-title">
            <h3>Locations</h3>
            {!loading && (
              <span className="pill">
                {filtersActive ? `${fmt(filtered.length)} of ${fmt(locations.length)}` : fmt(locations.length)}
              </span>
            )}
          </div>
          <Link to="/locations/new" className="btn btn-primary">
            <span aria-hidden>＋</span> Add Location
          </Link>
        </div>

        <div className="toolbar">
          <label className="search-box">
            <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" aria-hidden>
              <circle cx="11" cy="11" r="7" />
              <path d="m20 20-3.5-3.5" />
            </svg>
            <input
              type="search"
              placeholder="Search name, area or tag"
              value={search}
              onChange={(e) => resetPaging(setSearch)(e.target.value)}
            />
          </label>
          <div className="toolbar-filters">
            <div className="segmented" role="tablist">
              {STATUS_FILTERS.map((o) => (
                <button
                  key={o.value}
                  type="button"
                  role="tab"
                  aria-selected={status === o.value}
                  className={status === o.value ? 'on' : ''}
                  onClick={() => resetPaging(setStatus)(o.value)}
                >
                  {o.label}
                </button>
              ))}
            </div>
            <select className="select" value={category} onChange={(e) => resetPaging(setCategory)(e.target.value)}>
              <option value="all">All categories</option>
              {LOCATION_CATEGORIES.map((c) => (
                <option key={c.key} value={c.key}>
                  {c.label}
                </option>
              ))}
            </select>
            <select className="select" value={tourFilter} onChange={(e) => resetPaging(setTourFilter)(e.target.value)} aria-label="Tours">
              {TOUR_FILTERS.map((o) => (
                <option key={o.value} value={o.value}>
                  {o.value === 'all' ? o.label : `${o.label} (${fmt(tourCounts[o.value])})`}
                </option>
              ))}
            </select>
            <select className="select" value={bmFilter} onChange={(e) => resetPaging(setBmFilter)(e.target.value)} aria-label="Bahasa Melayu">
              {BM_FILTERS.map((o) => (
                <option key={o.value} value={o.value}>
                  {o.value === 'missing' ? `${o.label} (${fmt(bmMissingCount)})` : o.label}
                </option>
              ))}
            </select>
          </div>
        </div>

        {error ? (
          <p className="empty">Could not load locations ({error.code}). Check that the Firestore rules are published.</p>
        ) : loading ? (
          <p className="empty">Loading locations…</p>
        ) : filtered.length === 0 ? (
          <p className="empty">
            {locations.length === 0 ? 'No locations yet. Add your first campus attraction.' : 'No locations match these filters.'}
          </p>
        ) : (
          <>
            <ul className="loc-list">
              {filtered.slice(0, visible).map((l) => (
                <li key={l.id}>
                  <button
                    type="button"
                    className={`loc-row ${l.id === locationId ? 'selected' : ''}`}
                    onClick={() => navigate(`/locations/${l.id}`)}
                  >
                    <LocationThumb location={l} size={72} />
                    <span className="loc-row-body">
                      <strong>{l.name}</strong>
                      <span className="loc-row-cat">{categoryOf(l.category).label}</span>
                      {l.description && <span className="loc-row-desc">{l.description}</span>}
                      <span className="loc-row-tags">
                        <LocationStatusChip status={l.status} />
                        <ClosedChip location={l} />
                        <TourChips location={l} />
                        {!quests.loading && <QuestCountChip count={questsByLocation[l.id]?.length ?? 0} />}
                        {bmMissing(l) && <BmMissingChip />}
                      </span>
                    </span>
                    <span className="module-arrow">›</span>
                  </button>
                </li>
              ))}
            </ul>
            {visible < filtered.length && (
              <button type="button" className="show-more" onClick={() => setVisible((v) => v + PAGE_SIZE)}>
                Show more ({fmt(filtered.length - visible)} left)
              </button>
            )}
          </>
        )}
      </section>

      {locationId && (
        <LocationDetailDrawer
          locationId={locationId}
          location={selected}
          loading={loading}
          linkedQuests={selected ? questsByLocation[selected.id] ?? [] : []}
          tours={tours}
          allLocations={locations}
          onClose={() => navigate('/locations')}
          onToast={setToast}
        />
      )}

      {toast && <div className="toast page-toast" role="status">{toast}</div>}
    </div>
  );
}
