import { useEffect, useMemo, useState } from 'react';
import { Link, useLocation, useNavigate, useParams, useSearchParams } from 'react-router-dom';
import { useAuth } from '../auth/AuthContext';
import QuestDetailDrawer from '../components/QuestDetailDrawer';
import { AvailabilityChip, EligibilityChip, QuestStatusChip, QuestThumb, QuestTypeLabel, RewardLockChip } from '../components/QuestBits';
import { BmMissingChip } from '../components/LangBits';
import { useLocations } from '../data/locationsData';
import { BM_FILTERS, bmMissing } from '../data/translations';
import { linkQuestsToLocations } from '../data/questActions';
import {
  EMPTY_STATS,
  QUEST_TYPES,
  availabilityOf,
  suggestLocationFor,
  useQuestProgress,
  useQuestsLive,
} from '../data/questsData';

const PAGE_SIZE = 25;
const fmt = (n) => n.toLocaleString('en-MY');

const STATUS_FILTERS = [
  { value: 'all', label: 'All' },
  { value: 'active', label: 'Published' },
  { value: 'draft', label: 'Draft' },
  { value: 'inactive', label: 'Inactive' },
];

export default function QuestsPage() {
  const { questId } = useParams();
  const [searchParams, setSearchParams] = useSearchParams();
  const navigate = useNavigate();
  const routerLocation = useLocation();
  const { user: admin } = useAuth();
  const { quests, loading, error } = useQuestsLive();
  const progress = useQuestProgress();
  const { locations } = useLocations();

  const [search, setSearch] = useState('');
  const [status, setStatus] = useState('all');
  const [type, setType] = useState('all');
  const [bmFilter, setBmFilter] = useState('all');
  const [visible, setVisible] = useState(PAGE_SIZE);
  const [linking, setLinking] = useState(false);
  const [toast, setToast] = useState(routerLocation.state?.toast ?? '');

  const locationFilter = searchParams.get('location');
  const filterLocation = locationFilter ? locations.find((l) => l.id === locationFilter) : null;

  useEffect(() => {
    if (!toast) return undefined;
    const t = setTimeout(() => setToast(''), 2600);
    return () => clearTimeout(t);
  }, [toast]);

  useEffect(() => {
    if (routerLocation.state?.toast) navigate(routerLocation.pathname + routerLocation.search, { replace: true, state: null });
  }, []); // eslint-disable-line react-hooks/exhaustive-deps

  const locationById = useMemo(() => Object.fromEntries(locations.map((l) => [l.id, l])), [locations]);

  // Older quests (made before Quest Management) that clearly belong to a location.
  const linkSuggestions = useMemo(
    () =>
      quests
        .map((q) => ({ quest: q, location: suggestLocationFor(q, locations) }))
        .filter((s) => s.location),
    [quests, locations],
  );

  const counts = useMemo(
    () => ({
      total: quests.length,
      published: quests.filter((q) => q.status === 'active').length,
      drafts: quests.filter((q) => q.status === 'draft').length,
    }),
    [quests],
  );

  const filtered = useMemo(() => {
    const term = search.trim().toLowerCase();
    return quests.filter((q) => {
      if (status !== 'all' && q.status !== status) return false;
      if (type !== 'all' && q.mode !== type) return false;
      if (bmFilter === 'missing' && !bmMissing(q)) return false;
      if (locationFilter) {
        const atLocation =
          q.locationId === locationFilter || q.checkpoints.some((c) => c.locationId === locationFilter);
        if (!atLocation) return false;
      }
      if (!term) return true;
      return q.name.toLowerCase().includes(term) || q.locationName.toLowerCase().includes(term);
    });
  }, [quests, search, status, type, locationFilter, bmFilter]);

  const selected = questId ? quests.find((q) => q.id === questId) : null;
  const filtersActive = search || status !== 'all' || type !== 'all' || locationFilter || bmFilter !== 'all';
  const bmMissingCount = useMemo(() => quests.filter((q) => bmMissing(q)).length, [quests]);
  const resetPaging = (setter) => (value) => {
    setter(value);
    setVisible(PAGE_SIZE);
  };

  async function handleLink() {
    setLinking(true);
    try {
      await linkQuestsToLocations(
        linkSuggestions.map((s) => ({ questId: s.quest.id, locationId: s.location.id })),
        admin?.uid ?? null,
      );
      setToast(linkSuggestions.length === 1 ? '1 quest linked' : `${linkSuggestions.length} quests linked`);
    } catch (err) {
      console.warn('[link quests]', err);
      setToast('Linking failed. Check that the latest rules are published.');
    } finally {
      setLinking(false);
    }
  }

  const locationLabel = (q) => {
    if (q.mode === 'explore' && q.checkpoints.length > 1) return `${q.checkpoints.length} checkpoints`;
    return locationById[q.locationId]?.name ?? (q.locationName || 'No location');
  };

  return (
    <div className="page-stack">
      <section className="stat-grid">
        <div className="stat-card static">
          <span className="stat-icon">🎯</span>
          <span className="stat-label">Total Quests</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.total)}</strong>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">✅</span>
          <span className="stat-label">Published</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.published)}</strong>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">📝</span>
          <span className="stat-label">Drafts</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.drafts)}</strong>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">🏁</span>
          <span className="stat-label">Completions</span>
          <strong className="stat-value">{progress.loading ? '—' : fmt(progress.totalCompletions)}</strong>
        </div>
      </section>

      {linkSuggestions.length > 0 && (
        <section className="import-banner">
          <span className="import-icon">🔗</span>
          <div>
            <strong>
              {linkSuggestions.length === 1
                ? '1 existing quest can be linked to its location'
                : `${linkSuggestions.length} existing quests can be linked to their locations`}
            </strong>
            <span>{linkSuggestions.map((s) => `${s.quest.name} → ${s.location.name}`).join(' · ')}</span>
          </div>
          <button type="button" className="btn btn-primary" onClick={handleLink} disabled={linking}>
            {linking ? 'Linking…' : 'Link quests'}
          </button>
        </section>
      )}

      <section className="panel">
        <div className="panel-head">
          <div className="panel-head-title">
            <h3>Quests</h3>
            {!loading && (
              <span className="pill">
                {filtersActive ? `${fmt(filtered.length)} of ${fmt(quests.length)}` : fmt(quests.length)}
              </span>
            )}
          </div>
          <Link to={locationFilter ? `/quests/new?location=${locationFilter}` : '/quests/new'} className="btn btn-primary">
            <span aria-hidden>＋</span> Create Quest
          </Link>
        </div>

        {locationFilter && (
          <div className="filter-chip-row">
            <span className="filter-chip">
              📍 At {filterLocation?.name ?? 'this location'}
              <button
                type="button"
                aria-label="Clear location filter"
                onClick={() => {
                  searchParams.delete('location');
                  setSearchParams(searchParams);
                }}
              >
                ✕
              </button>
            </span>
          </div>
        )}

        <div className="toolbar">
          <label className="search-box">
            <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" aria-hidden>
              <circle cx="11" cy="11" r="7" />
              <path d="m20 20-3.5-3.5" />
            </svg>
            <input
              type="search"
              placeholder="Search quests or locations"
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
            <select className="select" value={type} onChange={(e) => resetPaging(setType)(e.target.value)}>
              <option value="all">All types</option>
              {QUEST_TYPES.map((t) => (
                <option key={t.key} value={t.key}>
                  {t.label}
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
          <p className="empty">Could not load quests ({error.code}). Check that the Firestore rules are published.</p>
        ) : loading ? (
          <p className="empty">Loading quests…</p>
        ) : filtered.length === 0 ? (
          <p className="empty">{quests.length === 0 ? 'No quests yet. Create your first one.' : 'No quests match these filters.'}</p>
        ) : (
          <>
            <ul className="loc-list">
              {filtered.slice(0, visible).map((q) => {
                const stats = progress.byQuest[q.id] ?? EMPTY_STATS;
                return (
                  <li key={q.id}>
                    <button
                      type="button"
                      className={`loc-row ${q.id === questId ? 'selected' : ''}`}
                      onClick={() => navigate(`/quests/${q.id}${routerLocation.search}`)}
                    >
                      <QuestThumb quest={q} size={72} />
                      <span className="loc-row-body">
                        <strong>{q.name}</strong>
                        <span className="loc-row-cat">
                          <QuestTypeLabel mode={q.mode} /> · {locationLabel(q)}
                        </span>
                        <span className="loc-row-tags">
                          <QuestStatusChip status={q.status} />
                          <EligibilityChip studentOnly={q.isStudentOnly} />
                          <AvailabilityChip availability={availabilityOf(q)} />
                          <RewardLockChip quest={q} />
                          {bmMissing(q) && <BmMissingChip />}
                        </span>
                        <span className="quest-row-meta">
                          ⚡ {fmt(q.points)} points
                          {!progress.loading && (
                            <>
                              {' '}
                              · {fmt(stats.completions)} {stats.completions === 1 ? 'completion' : 'completions'}
                            </>
                          )}
                        </span>
                      </span>
                      <span className="module-arrow">›</span>
                    </button>
                  </li>
                );
              })}
            </ul>
            {visible < filtered.length && (
              <button type="button" className="show-more" onClick={() => setVisible((v) => v + PAGE_SIZE)}>
                Show more ({fmt(filtered.length - visible)} left)
              </button>
            )}
          </>
        )}
      </section>

      {questId && (
        <QuestDetailDrawer
          questId={questId}
          quest={selected}
          loading={loading}
          stats={progress.byQuest[questId] ?? EMPTY_STATS}
          statsLoading={progress.loading}
          locations={locations}
          onClose={() => navigate(`/quests${routerLocation.search}`)}
          onToast={setToast}
        />
      )}

      {toast && <div className="toast page-toast" role="status">{toast}</div>}
    </div>
  );
}
