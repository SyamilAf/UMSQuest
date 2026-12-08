import { useEffect, useMemo, useState } from 'react';
import { useAuth } from '../auth/AuthContext';
import ConfirmDialog from '../components/ConfirmDialog';
import { BmMissingChip, BmRef, LangSwitch } from '../components/LangBits';
import { BM_FILTERS, bmMissing, cleanMs, text } from '../data/translations';
import { TITLE_NAME_MAX, deleteTitle, saveTitle, useTitlesLive } from '../data/titlesData';

const fmt = (n) => (n ?? 0).toLocaleString('en-MY');

const STATUS_FILTERS = [
  { value: 'all', label: 'All' },
  { value: 'active', label: 'Active' },
  { value: 'inactive', label: 'Inactive' },
];

/** Add or edit one title: its name (English and Malay), the points it needs, and whether players can earn it. */
function TitleDialog({ title, titles, adminId, onClose, onSaved }) {
  const isNew = !title;
  const [lang, setLang] = useState('en');
  const [name, setName] = useState(title?.name ?? '');
  const [nameMs, setNameMs] = useState(text(title?.ms?.name));
  const [points, setPoints] = useState(title ? String(title.pointsThreshold) : '');
  const [active, setActive] = useState(title?.isActive ?? true);
  const [errors, setErrors] = useState({});
  const [saving, setSaving] = useState(false);
  const [saveError, setSaveError] = useState('');
  const bm = lang === 'ms';

  useEffect(() => {
    const onKey = (e) => {
      if (e.key === 'Escape' && !saving) {
        e.stopPropagation();
        onClose();
      }
    };
    window.addEventListener('keydown', onKey, true);
    return () => window.removeEventListener('keydown', onKey, true);
  }, [onClose, saving]);

  const sameStart = points !== '' ? titles.find((t) => t.id !== title?.id && t.pointsThreshold === Number(points)) : null;

  async function save() {
    const e = {};
    if (!name.trim()) e.name = 'Give the title a name.';
    if (!/^\d+$/.test(points) || Number(points) > 10_000_000) e.points = 'Enter whole points, from 0 to 10,000,000.';
    setErrors(e);
    if (Object.keys(e).length) {
      setLang('en');
      return;
    }
    setSaving(true);
    setSaveError('');
    try {
      await saveTitle({
        id: title?.id,
        name: name.trim(),
        pointsThreshold: Number(points),
        isActive: active,
        ms: cleanMs({ name: nameMs }),
        adminId,
      });
      onSaved(isNew ? 'Title added' : 'Title saved');
    } catch (err) {
      console.warn('[save title]', err);
      setSaveError(
        err?.code === 'permission-denied'
          ? 'Firestore blocked this save. Check that the latest rules are published.'
          : 'The title could not be saved. Please try again.',
      );
      setSaving(false);
    }
  }

  return (
    <div className="modal-layer" role="dialog" aria-modal="true" aria-labelledby="title-dialog-head">
      <button type="button" className="modal-backdrop" aria-label="Cancel" onClick={() => !saving && onClose()} />
      <div className="modal title-modal">
        <h3 id="title-dialog-head">{isNew ? 'Add Title' : `Edit ${title.name}`}</h3>
        <LangSwitch lang={lang} onChange={setLang} missing={text(name) && !text(nameMs) ? 1 : 0} />

        {bm ? (
          <label className="form-field">
            <span>Title name</span>
            <BmRef text={name} />
            <input value={nameMs} onChange={(e) => setNameMs(e.target.value)} maxLength={TITLE_NAME_MAX} placeholder="cth. Peneroka Kampus" />
          </label>
        ) : (
          <label className="form-field">
            <span>
              Title name <em>*</em>
            </span>
            <input value={name} onChange={(e) => setName(e.target.value)} maxLength={TITLE_NAME_MAX} placeholder="e.g. Campus Explorer" autoFocus />
            {errors.name && <small className="field-error">{errors.name}</small>}
          </label>
        )}

        <label className="form-field">
          <span>
            Points needed <em>*</em>
          </span>
          <span className="input-suffix">
            <input inputMode="numeric" value={points} onChange={(e) => setPoints(e.target.value.replace(/\D/g, ''))} placeholder="e.g. 1000" />
            <i>pts</i>
          </span>
          {errors.points ? (
            <small className="field-error">{errors.points}</small>
          ) : sameStart ? (
            <small className="field-warn">“{sameStart.name}” also starts at {fmt(sameStart.pointsThreshold)} points.</small>
          ) : (
            <small className="form-hint inline">Total points a player needs to hold this title</small>
          )}
        </label>

        <label className="toggle-field">
          <input type="checkbox" checked={active} onChange={(e) => setActive(e.target.checked)} />
          <span>
            <strong>Active</strong>
            <small>Players can earn it. Inactive titles are skipped.</small>
          </span>
        </label>

        {saveError && <div className="form-error">{saveError}</div>}
        <div className="modal-actions">
          <button type="button" className="btn btn-ghost" onClick={onClose} disabled={saving}>
            Cancel
          </button>
          <button type="button" className="btn btn-primary" onClick={save} disabled={saving}>
            {saving ? 'Saving…' : isNew ? 'Add title' : 'Save changes'}
          </button>
        </div>
      </div>
    </div>
  );
}

/**
 * Title Management: the names players hold as their total points grow.
 * Read by the app's Profile, Rewards, dashboard and leaderboard.
 */
export default function TitlesPage() {
  const { user: admin } = useAuth();
  const { titles, loading, error } = useTitlesLive();
  const [status, setStatus] = useState('all');
  const [bmFilter, setBmFilter] = useState('all');
  const [editing, setEditing] = useState(null); // a title, or 'new'
  const [deleting, setDeleting] = useState(null);
  const [toast, setToast] = useState('');

  useEffect(() => {
    if (!toast) return undefined;
    const t = setTimeout(() => setToast(''), 2600);
    return () => clearTimeout(t);
  }, [toast]);

  const isMissing = (t) => bmMissing(t, ['name']);
  const filtered = useMemo(
    () =>
      titles.filter((t) => {
        if (status === 'active' && !t.isActive) return false;
        if (status === 'inactive' && t.isActive) return false;
        if (bmFilter === 'missing' && !isMissing(t)) return false;
        return true;
      }),
    [titles, status, bmFilter],
  );
  const missingCount = titles.filter(isMissing).length;
  const filtersActive = status !== 'all' || bmFilter !== 'all';

  return (
    <div className="page-stack">
      <section className="panel">
        <div className="panel-head">
          <div className="panel-head-title">
            <h3>Titles</h3>
            {!loading && <span className="pill">{filtersActive ? `${fmt(filtered.length)} of ${fmt(titles.length)}` : fmt(titles.length)}</span>}
          </div>
          <button type="button" className="btn btn-primary" onClick={() => setEditing('new')}>
            <span aria-hidden>＋</span> Add Title
          </button>
        </div>
        <p className="form-hint title-intro">
          A player holds the highest active title their total points reach. Before the first one, the app shows “Explorer”.
        </p>

        <div className="toolbar">
          <div className="toolbar-filters">
            <div className="segmented" role="tablist">
              {STATUS_FILTERS.map((o) => (
                <button
                  key={o.value}
                  type="button"
                  role="tab"
                  aria-selected={status === o.value}
                  className={status === o.value ? 'on' : ''}
                  onClick={() => setStatus(o.value)}
                >
                  {o.label}
                </button>
              ))}
            </div>
            <select className="select" value={bmFilter} onChange={(e) => setBmFilter(e.target.value)} aria-label="Bahasa Melayu">
              {BM_FILTERS.map((o) => (
                <option key={o.value} value={o.value}>
                  {o.value === 'missing' ? `${o.label} (${fmt(missingCount)})` : o.label}
                </option>
              ))}
            </select>
          </div>
        </div>

        {error ? (
          <p className="empty">Could not load titles ({error.code}). Check that the Firestore rules are published.</p>
        ) : loading ? (
          <p className="empty">Loading titles…</p>
        ) : filtered.length === 0 ? (
          <p className="empty">{titles.length === 0 ? 'No titles yet. Add the first one.' : 'No titles match these filters.'}</p>
        ) : (
          <ul className="loc-list">
            {filtered.map((t) => (
              <li key={t.id} className="title-row">
                <button type="button" className="loc-row" onClick={() => setEditing(t)}>
                  <span className="title-icon" aria-hidden>
                    🎖️
                  </span>
                  <span className="loc-row-body">
                    <strong>{t.name}</strong>
                    <span className="loc-row-cat">From {fmt(t.pointsThreshold)} points</span>
                    <span className="loc-row-tags">
                      <span className={`chip ${t.isActive ? 'chip-ok' : 'chip-muted'}`}>{t.isActive ? 'Active' : 'Inactive'}</span>
                      {isMissing(t) && <BmMissingChip />}
                    </span>
                    {text(t.ms.name) && <span className="quest-row-meta">BM: {text(t.ms.name)}</span>}
                  </span>
                  <span className="module-arrow">›</span>
                </button>
                <button type="button" className="btn btn-ghost-danger title-delete" onClick={() => setDeleting(t)} aria-label={`Delete ${t.name}`}>
                  Delete
                </button>
              </li>
            ))}
          </ul>
        )}
      </section>

      {editing && (
        <TitleDialog
          title={editing === 'new' ? null : editing}
          titles={titles}
          adminId={admin?.uid ?? null}
          onClose={() => setEditing(null)}
          onSaved={(message) => {
            setEditing(null);
            setToast(message);
          }}
        />
      )}
      {deleting && (
        <ConfirmDialog
          title={`Delete “${deleting.name}”?`}
          message="Players who reached it will show their next lower title instead (or “Explorer”). Nothing else changes for them."
          confirmLabel="Delete title"
          onCancel={() => setDeleting(null)}
          onConfirm={async () => {
            await deleteTitle(deleting.id);
            setDeleting(null);
            setToast('Title deleted');
          }}
        />
      )}
      {toast && <div className="toast page-toast" role="status">{toast}</div>}
    </div>
  );
}
