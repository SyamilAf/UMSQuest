import { useEffect, useMemo, useState } from 'react';
import { Link, useLocation, useNavigate, useParams } from 'react-router-dom';
import { useAuth } from '../auth/AuthContext';
import { BmMissingChip } from '../components/LangBits';
import { BM_FILTERS, bmMissing } from '../data/translations';
import RewardDetailDrawer from '../components/RewardDetailDrawer';
import { RewardStatusChip, RewardThumb, RewardTypeLabel } from '../components/RewardBits';
import { EligibilityChip } from '../components/QuestBits';
import { useQuestsLive } from '../data/questsData';
import { importStarterRewards, importStarterThemes, missingStarterThemes, missingStarters } from '../data/rewardActions';
import { EMPTY_CLAIM_STATS, REWARD_TYPES, STARTER_THEMES, setupIssue, useRewardClaims, useRewardsLive } from '../data/rewardsData';

const fmt = (n) => (n ?? 0).toLocaleString('en-MY');

const FILTERS = [
  { value: 'all', label: 'All' },
  { value: 'active', label: 'Available' },
  { value: 'general', label: 'General' },
  { value: 'student', label: 'Student Only' },
  { value: 'draft', label: 'Draft' },
  { value: 'inactive', label: 'Inactive' },
];

export default function RewardsPage() {
  const { rewardId } = useParams();
  const navigate = useNavigate();
  const routerLocation = useLocation();
  const { user: admin } = useAuth();
  const { rewards, loading, error } = useRewardsLive();
  const claims = useRewardClaims(rewards);
  const { quests } = useQuestsLive();

  const [search, setSearch] = useState('');
  const [bmFilter, setBmFilter] = useState('all');
  const [filter, setFilter] = useState('all');
  const [type, setType] = useState('all');
  const [importing, setImporting] = useState(false);
  const [toast, setToast] = useState(routerLocation.state?.toast ?? '');

  useEffect(() => {
    if (!toast) return undefined;
    const t = setTimeout(() => setToast(''), 2600);
    return () => clearTimeout(t);
  }, [toast]);

  useEffect(() => {
    if (routerLocation.state?.toast) navigate(routerLocation.pathname + routerLocation.search, { replace: true, state: null });
  }, []); // eslint-disable-line react-hooks/exhaustive-deps

  const counts = useMemo(
    () => ({
      total: rewards.length,
      available: rewards.filter((r) => r.status === 'active').length,
      general: rewards.filter((r) => !r.isStudentOnly).length,
      student: rewards.filter((r) => r.isStudentOnly).length,
    }),
    [rewards],
  );

  const filtered = useMemo(() => {
    const term = search.trim().toLowerCase();
    return rewards.filter((r) => {
      if (bmFilter === 'missing' && !bmMissing(r)) return false;
      if (filter === 'general' && r.isStudentOnly) return false;
      if (filter === 'student' && !r.isStudentOnly) return false;
      if (['active', 'draft', 'inactive'].includes(filter) && r.status !== filter) return false;
      if (type !== 'all' && r.rewardType !== type) return false;
      if (!term) return true;
      return r.name.toLowerCase().includes(term) || r.description.toLowerCase().includes(term);
    });
  }, [rewards, search, filter, type, bmFilter]);

  const starters = loading ? [] : missingStarters(rewards);
  // Offered until any of the ready-made themes has been added.
  const themeSet = loading ? [] : missingStarterThemes(rewards);
  const offerThemes = themeSet.length === STARTER_THEMES.length;
  const selected = rewardId ? rewards.find((r) => r.id === rewardId) : null;
  const filtersActive = search || filter !== 'all' || type !== 'all' || bmFilter !== 'all';
  const bmMissingCount = useMemo(() => rewards.filter((x) => bmMissing(x)).length, [rewards]);

  async function handleImport(kind) {
    setImporting(kind);
    try {
      const n =
        kind === 'themes'
          ? await importStarterThemes(rewards, admin?.uid ?? null)
          : await importStarterRewards(rewards, admin?.uid ?? null);
      setToast(n === 1 ? '1 reward added as a draft' : `${n} rewards added as drafts`);
    } catch (err) {
      console.warn('[import rewards]', err);
      setToast('Adding failed. Check that the latest rules are published.');
    } finally {
      setImporting(false);
    }
  }

  return (
    <div className="page-stack">
      <section className="stat-grid">
        <div className="stat-card static">
          <span className="stat-icon">🎁</span>
          <span className="stat-label">Total Rewards</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.total)}</strong>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">✅</span>
          <span className="stat-label">Available</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.available)}</strong>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">👥</span>
          <span className="stat-label">General Rewards</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.general)}</strong>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">🎓</span>
          <span className="stat-label">Student Rewards</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.student)}</strong>
        </div>
      </section>

      {starters.length > 0 && (
        <section className="import-banner">
          <span className="import-icon">📦</span>
          <div>
            <strong>
              {starters.length === 1
                ? '1 of the app’s original rewards isn’t here yet'
                : `${starters.length} of the app’s original rewards aren’t here yet`}
            </strong>
            <span>{starters.map((s) => s.name).join(' · ')}</span>
          </div>
          <button type="button" className="btn btn-primary" onClick={() => handleImport('starters')} disabled={!!importing}>
            {importing === 'starters' ? 'Adding…' : 'Add as drafts'}
          </button>
        </section>
      )}

      {offerThemes && (
        <section className="import-banner">
          <span className="import-icon theme-dots" aria-hidden>
            {themeSet.slice(0, 3).map((t) => (
              <i key={t.id} style={{ background: `linear-gradient(135deg, ${t.config.headerStart}, ${t.config.headerEnd})` }} />
            ))}
          </span>
          <div>
            <strong>{themeSet.length} ready-made app themes</strong>
            <span>{themeSet.map((t) => t.name).join(' · ')}</span>
          </div>
          <button type="button" className="btn btn-primary" onClick={() => handleImport('themes')} disabled={!!importing}>
            {importing === 'themes' ? 'Adding…' : 'Add as drafts'}
          </button>
        </section>
      )}

      <section className="panel">
        <div className="panel-head">
          <div className="panel-head-title">
            <h3>Rewards</h3>
            {!loading && (
              <span className="pill">{filtersActive ? `${fmt(filtered.length)} of ${fmt(rewards.length)}` : fmt(rewards.length)}</span>
            )}
          </div>
          <Link to="/rewards/new" className="btn btn-primary">
            <span aria-hidden>＋</span> Add Reward
          </Link>
        </div>

        <div className="toolbar">
          <label className="search-box">
            <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" aria-hidden>
              <circle cx="11" cy="11" r="7" />
              <path d="m20 20-3.5-3.5" />
            </svg>
            <input type="search" placeholder="Search rewards" value={search} onChange={(e) => setSearch(e.target.value)} />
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
            <select className="select" value={type} onChange={(e) => setType(e.target.value)}>
              <option value="all">All types</option>
              {REWARD_TYPES.map((t) => (
                <option key={t.key} value={t.key}>
                  {t.label}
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
          <p className="empty">Could not load rewards ({error.code}). Check that the Firestore rules are published.</p>
        ) : loading ? (
          <p className="empty">Loading rewards…</p>
        ) : filtered.length === 0 ? (
          <p className="empty">{rewards.length === 0 ? 'No rewards yet. Add your first one.' : 'No rewards match these filters.'}</p>
        ) : (
          <ul className="loc-list">
            {filtered.map((r) => {
              const s = claims.byReward[r.id] ?? EMPTY_CLAIM_STATS;
              const issue = setupIssue(r);
              return (
                <li key={r.id}>
                  <button
                    type="button"
                    className={`loc-row ${r.id === rewardId ? 'selected' : ''}`}
                    onClick={() => navigate(`/rewards/${r.id}`)}
                  >
                    <RewardThumb reward={r} size={72} />
                    <span className="loc-row-body">
                      <strong>{r.name}</strong>
                      <span className="loc-row-cat">
                        <RewardTypeLabel type={r.rewardType} />
                      </span>
                      <span className="loc-row-tags">
                        <RewardStatusChip status={r.status} />
                        <EligibilityChip studentOnly={r.isStudentOnly} />
                        {issue && <span className="chip chip-warn">Setup needed</span>}
                        {bmMissing(r) && <BmMissingChip />}
                      </span>
                      <span className="quest-row-meta">
                        ⭐ {fmt(r.pointsCost)} points
                        {!claims.loading && (
                          <>
                            {' '}
                            · {fmt(s.claims)} {s.claims === 1 ? 'claim' : 'claims'}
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
        )}
      </section>

      {rewardId && (
        <RewardDetailDrawer
          reward={selected}
          rewards={rewards}
          loading={loading}
          stats={claims.byReward[rewardId] ?? EMPTY_CLAIM_STATS}
          statsLoading={claims.loading}
          quests={quests}
          onClose={() => navigate('/rewards')}
          onToast={setToast}
        />
      )}

      {toast && <div className="toast page-toast" role="status">{toast}</div>}
    </div>
  );
}
