import { useEffect, useMemo, useState } from 'react';
import { Link, useLocation, useNavigate, useParams } from 'react-router-dom';
import { useAuth } from '../auth/AuthContext';
import { BmMissingChip } from '../components/LangBits';
import { BM_FILTERS, bmMissing } from '../data/translations';
import BadgeDetailDrawer from '../components/BadgeDetailDrawer';
import { BadgeArt, BadgeStatusChip, RarityChip } from '../components/BadgeBits';
import { EligibilityChip } from '../components/QuestBits';
import { importStarterBadges, missingStarterBadges } from '../data/badgeActions';
import { BADGE_CATEGORIES, EMPTY_EARN_STATS, badgeCategoryOf, useBadgeEarners, useBadgesLive } from '../data/badgesData';
import { useBadgeLookups } from '../data/useBadgeLookups';

const fmt = (n) => (n ?? 0).toLocaleString('en-MY');

const FILTERS = [
  { value: 'all', label: 'All' },
  { value: 'active', label: 'Active' },
  { value: 'draft', label: 'Draft' },
  { value: 'inactive', label: 'Inactive' },
  { value: 'general', label: 'General' },
  { value: 'student', label: 'Student Only' },
  { value: 'animated', label: 'Animated' },
];

export default function BadgesPage() {
  const { badgeId } = useParams();
  const navigate = useNavigate();
  const routerLocation = useLocation();
  const { user: admin } = useAuth();
  const { badges, loading, error } = useBadgesLive();
  const earners = useBadgeEarners();
  const lookups = useBadgeLookups();

  const [search, setSearch] = useState('');
  const [bmFilter, setBmFilter] = useState('all');
  const [filter, setFilter] = useState('all');
  const [category, setCategory] = useState('all');
  const [importing, setImporting] = useState(false);
  const [toast, setToast] = useState(routerLocation.state?.toast ?? '');

  useEffect(() => {
    if (!toast) return undefined;
    const t = setTimeout(() => setToast(''), 2600);
    return () => clearTimeout(t);
  }, [toast]);

  useEffect(() => {
    if (routerLocation.state?.toast) navigate(routerLocation.pathname, { replace: true, state: null });
  }, []); // eslint-disable-line react-hooks/exhaustive-deps

  const counts = useMemo(
    () => ({
      total: badges.length,
      active: badges.filter((b) => b.status === 'active').length,
      general: badges.filter((b) => !b.isStudentOnly).length,
      student: badges.filter((b) => b.isStudentOnly).length,
    }),
    [badges],
  );

  const filtered = useMemo(() => {
    const term = search.trim().toLowerCase();
    return badges.filter((b) => {
      if (bmFilter === 'missing' && !bmMissing(b)) return false;
      if (['active', 'draft', 'inactive'].includes(filter) && b.status !== filter) return false;
      if (filter === 'general' && b.isStudentOnly) return false;
      if (filter === 'student' && !b.isStudentOnly) return false;
      if (filter === 'animated' && !b.animated) return false;
      if (category !== 'all' && b.category !== category) return false;
      if (!term) return true;
      return b.name.toLowerCase().includes(term) || b.description.toLowerCase().includes(term);
    });
  }, [badges, search, filter, category, bmFilter]);

  const starters = loading ? [] : missingStarterBadges(badges);
  const selected = badgeId ? badges.find((b) => b.id === badgeId) : null;
  const filtersActive = search || filter !== 'all' || category !== 'all' || bmFilter !== 'all';
  const bmMissingCount = useMemo(() => badges.filter((x) => bmMissing(x)).length, [badges]);

  async function handleImport() {
    setImporting(true);
    try {
      const n = await importStarterBadges(badges, admin?.uid ?? null);
      setToast(n === 1 ? '1 badge added as a draft' : `${n} badges added as drafts`);
    } catch (err) {
      console.warn('[import badges]', err);
      setToast('Adding failed. Check that the latest rules are published.');
    } finally {
      setImporting(false);
    }
  }

  return (
    <div className="page-stack">
      <section className="stat-grid">
        <div className="stat-card static">
          <span className="stat-icon">🏅</span>
          <span className="stat-label">Total Badges</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.total)}</strong>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">✅</span>
          <span className="stat-label">Active</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.active)}</strong>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">👥</span>
          <span className="stat-label">General Badges</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.general)}</strong>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">🎓</span>
          <span className="stat-label">Student Badges</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.student)}</strong>
        </div>
      </section>

      {starters.length > 0 && (
        <section className="import-banner">
          <span className="import-icon">📦</span>
          <div>
            <strong>
              {starters.length === 1
                ? '1 of the app’s original badges isn’t here yet'
                : `${starters.length} of the app’s original badges aren’t here yet`}
            </strong>
            <span>{starters.map((s) => s.name).join(' · ')}</span>
          </div>
          <button type="button" className="btn btn-primary" onClick={handleImport} disabled={importing}>
            {importing ? 'Adding…' : 'Add as drafts'}
          </button>
        </section>
      )}

      <section className="panel">
        <div className="panel-head">
          <div className="panel-head-title">
            <h3>Badges</h3>
            {!loading && <span className="pill">{filtersActive ? `${fmt(filtered.length)} of ${fmt(badges.length)}` : fmt(badges.length)}</span>}
          </div>
          <Link to="/badges/new" className="btn btn-primary">
            <span aria-hidden>＋</span> Create Badge
          </Link>
        </div>

        <div className="toolbar">
          <label className="search-box">
            <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" aria-hidden>
              <circle cx="11" cy="11" r="7" />
              <path d="m20 20-3.5-3.5" />
            </svg>
            <input type="search" placeholder="Search badges" value={search} onChange={(e) => setSearch(e.target.value)} />
          </label>
          <div className="toolbar-filters">
            <div className="segmented" role="tablist">
              {FILTERS.map((o) => (
                <button
                  key={o.value}
                  type="button"
                  role="tab"
                  aria-selected={filter === o.value}
                  className={filter === o.value ? 'on' : ''}
                  onClick={() => setFilter(o.value)}
                >
                  {o.label}
                </button>
              ))}
            </div>
            <select className="select" value={category} onChange={(e) => setCategory(e.target.value)}>
              <option value="all">All categories</option>
              {BADGE_CATEGORIES.map((c) => (
                <option key={c.key} value={c.key}>
                  {c.label}
                </option>
              ))}
            </select>
            <select className="select" value={bmFilter} onChange={(e) => setBmFilter(e.target.value)} aria-label="Bahasa Melayu">
              {BM_FILTERS.map((o) => (
                <option key={o.value} value={o.value}>
                  {o.value === 'missing' ? `${o.label} (${fmt(bmMissingCount)})` : o.label}
                </option>
              ))}
            </select>
          </div>
        </div>

        {error ? (
          <p className="empty">Could not load badges ({error.code}). Check that the Firestore rules are published.</p>
        ) : loading ? (
          <p className="empty">Loading badges…</p>
        ) : filtered.length === 0 ? (
          <p className="empty">{badges.length === 0 ? 'No badges yet. Create your first one.' : 'No badges match these filters.'}</p>
        ) : (
          <ul className="loc-list">
            {filtered.map((b) => {
              const s = earners.byBadge[b.id] ?? EMPTY_EARN_STATS;
              const issue = lookups.issue(b);
              return (
                <li key={b.id}>
                  <button type="button" className={`loc-row ${b.id === badgeId ? 'selected' : ''}`} onClick={() => navigate(`/badges/${b.id}`)}>
                    <BadgeArt badge={b} size={64} />
                    <span className="loc-row-body">
                      <strong>
                        {b.name} {b.animated && <span className="anim-dot" title="Animated">✨</span>}
                      </strong>
                      <span className="loc-row-cat">
                        {badgeCategoryOf(b.category).icon} {badgeCategoryOf(b.category).label} · {lookups.requirement(b)}
                      </span>
                      <span className="loc-row-tags">
                        <BadgeStatusChip status={b.status} />
                        <RarityChip rarity={b.rarity} />
                        <EligibilityChip studentOnly={b.isStudentOnly} />
                        {b.isSecret && <span className="chip chip-tag">🤫 Secret</span>}
                        {issue && <span className="chip chip-warn">Needs attention</span>}
                        {bmMissing(b) && <BmMissingChip />}
                      </span>
                      <span className="quest-row-meta">
                        {earners.loading ? '' : `Earned by ${fmt(s.earned)} ${s.earned === 1 ? 'player' : 'players'}`}
                      </span>
                    </span>
                    <span className="module-arrow">›</span>
                  </button>
                </li>
              );
            })}
          </ul>
        )}
      </section>

      {badgeId && (
        <BadgeDetailDrawer
          badge={selected}
          badges={badges}
          loading={loading}
          stats={earners.byBadge[badgeId] ?? EMPTY_EARN_STATS}
          statsLoading={earners.loading}
          requirement={selected ? lookups.requirement(selected) : ''}
          issue={selected ? lookups.issue(selected) : null}
          onClose={() => navigate('/badges')}
          onToast={setToast}
        />
      )}

      {toast && <div className="toast page-toast" role="status">{toast}</div>}
    </div>
  );
}
