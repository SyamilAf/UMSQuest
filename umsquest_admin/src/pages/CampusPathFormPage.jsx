import { lazy, Suspense, useEffect, useMemo, useState } from 'react';
import { Link, useNavigate, useParams } from 'react-router-dom';
import { useAuth } from '../auth/AuthContext';
import ConfirmDialog from '../components/ConfirmDialog';
import { PathActiveChip } from '../components/CampusPathBits';
import { deleteCampusPath, saveCampusPath } from '../data/campusPathActions';
import {
  CAMPUS_PATH_TYPES,
  PATH_MAX_POINTS,
  PATH_NAME_MAX,
  PATH_NOTE_MAX,
  connectionsFor,
  formatPathLength,
  pathLength,
  useCampusPaths,
  validateCampusPath,
} from '../data/campusPathsData';
import { CAMPUS_CENTER, useLocations } from '../data/locationsData';

const PathMap = lazy(() => import('../components/PathMap'));

const EMPTY = { name: '', type: '', points: [], note: '', active: true };
const LONG_PATH = 2000; // longer than this is unusual for a campus shortcut
const FAR_FROM_CAMPUS = 3000;

export default function CampusPathFormPage() {
  const { pathId } = useParams();
  const isNew = !pathId;
  const navigate = useNavigate();
  const { user: admin } = useAuth();
  const { paths, loading } = useCampusPaths();
  const { locations } = useLocations();

  const existing = isNew ? null : paths.find((p) => p.id === pathId);
  const [values, setValues] = useState(EMPTY);
  const [initialised, setInitialised] = useState(isNew);
  const [errors, setErrors] = useState({});
  const [saving, setSaving] = useState(false);
  const [saveError, setSaveError] = useState('');
  const [dirty, setDirty] = useState(false);
  const [confirmDelete, setConfirmDelete] = useState(false);

  // Fill the form once the shortcut has loaded (edit mode).
  useEffect(() => {
    if (initialised || !existing) return;
    setValues({ name: existing.name, type: existing.type, points: existing.points, note: existing.note, active: existing.active });
    setInitialised(true);
  }, [existing, initialised]);

  // Warn before leaving with unsaved changes (tab close / reload).
  useEffect(() => {
    if (!dirty) return undefined;
    const onBeforeUnload = (e) => {
      e.preventDefault();
      e.returnValue = '';
    };
    window.addEventListener('beforeunload', onBeforeUnload);
    return () => window.removeEventListener('beforeunload', onBeforeUnload);
  }, [dirty]);

  const set = (field) => (value) => {
    setValues((v) => ({ ...v, [field]: typeof value === 'function' ? value(v[field]) : value }));
    setDirty(true);
    if (errors[field]) setErrors((e) => ({ ...e, [field]: undefined }));
  };
  const setPoints = set('points');

  const others = useMemo(() => paths.filter((p) => p.id !== pathId), [paths, pathId]);
  const placed = useMemo(() => locations.filter((l) => l.latitude != null), [locations]);
  const length = pathLength(values.points);
  // The shortcuts this one shares a point with (snapped onto).
  const connections = useMemo(() => connectionsFor(values.points, others), [values.points, others]);
  const duplicateName = values.name.trim()
    ? others.find((p) => p.name.trim().toLowerCase() === values.name.trim().toLowerCase())
    : null;
  const farFromCampus =
    values.points.length > 0 &&
    values.points.some((p) => {
      const dLat = (p.lat - CAMPUS_CENTER.latitude) * 111320;
      const dLng = (p.lng - CAMPUS_CENTER.longitude) * 111320 * Math.cos((CAMPUS_CENTER.latitude * Math.PI) / 180);
      return Math.hypot(dLat, dLng) > FAR_FROM_CAMPUS;
    });

  async function handleSave() {
    const found = validateCampusPath(values);
    setErrors(found);
    if (Object.keys(found).length) {
      document.querySelector('.field-error')?.scrollIntoView({ behavior: 'smooth', block: 'center' });
      return;
    }
    setSaving(true);
    setSaveError('');
    try {
      await saveCampusPath({ id: isNew ? undefined : pathId, values, adminId: admin?.uid ?? null });
      setDirty(false);
      navigate('/shortcuts', { state: { toast: isNew ? 'Shortcut added' : 'Changes saved' } });
    } catch (err) {
      console.warn('[save shortcut]', err);
      setSaveError(
        err?.code === 'permission-denied'
          ? 'Firestore blocked this save. Check that the latest rules are published.'
          : 'The shortcut could not be saved. Please try again.',
      );
      setSaving(false);
    }
  }

  function handleCancel() {
    if (dirty && !window.confirm('Discard your unsaved changes?')) return;
    navigate('/shortcuts');
  }

  function clearPoints() {
    if (values.points.length > 2 && !window.confirm(`Remove all ${values.points.length} points?`)) return;
    setPoints([]);
  }

  if (!isNew && !existing) {
    return (
      <div className="panel module-placeholder">
        <h2>{loading ? 'Loading shortcut…' : 'Shortcut not found'}</h2>
        {!loading && (
          <Link to="/shortcuts" className="panel-link">
            ← Back to shortcuts
          </Link>
        )}
      </div>
    );
  }

  const tooMany = values.points.length >= PATH_MAX_POINTS;

  return (
    <div className="form-page">
      <div className="form-page-head">
        <button type="button" className="back-link" onClick={handleCancel}>
          ← Campus Shortcuts
        </button>
        <div className="form-page-title">
          <h2>{isNew ? 'Add Shortcut' : `Edit ${existing.name}`}</h2>
          {!isNew && <PathActiveChip active={existing.active} />}
        </div>
      </div>

      <div className="form-grid path-form-grid">
        <div className="form-side">
          <section className="panel form-card">
            <h3 className="form-card-title">
              Route on the map <em>*</em>
              <span className="form-card-count">
                {values.points.length === 1 ? '1 point' : `${values.points.length} points`} · {formatPathLength(length)}
              </span>
            </h3>
            <Suspense fallback={<div className="map-frame path-map" />}>
              <PathMap
                className="path-map"
                points={values.points}
                onChange={tooMany ? (next) => next.length <= values.points.length && setPoints(next) : setPoints}
                type={values.type || 'footpath'}
                paths={others}
                locations={placed}
              />
            </Suspense>
            <div className="path-tools">
              <button
                type="button"
                className="btn btn-ghost"
                onClick={() => setPoints((pts) => pts.slice(0, -1))}
                disabled={values.points.length === 0}
              >
                ↶ Undo last point
              </button>
              <button type="button" className="btn btn-ghost-danger" onClick={clearPoints} disabled={values.points.length === 0}>
                Clear
              </button>
              <span className="path-length" aria-live="polite">
                Length <strong>{formatPathLength(length)}</strong>
              </span>
            </div>
            <p className="form-hint">
              Click the map to add points in walking order, from one end of the shortcut to the other. Drag a point to
              move it; right-click a point to remove it. Grey dots are locations; faint lines are other shortcuts.
              A point dropped near a point of another shortcut in use snaps onto it (a ring shows where) and connects
              the two, so a shortcut can start, end or cross at another one's point.
            </p>
            <p className="path-connections" aria-live="polite">
              {connections.length === 0 ? (
                <span className="muted">Not connected to another shortcut.</span>
              ) : (
                <>
                  <span aria-hidden>🔗</span> Connected to{' '}
                  {connections.map((c, i) => (
                    <span key={c.id}>
                      {i > 0 && '; '}
                      <strong>{c.name}</strong> (this {c.at} meets its {c.on}
                      {c.active ? '' : '; that shortcut is off'})
                    </span>
                  ))}
                </>
              )}
            </p>
            {errors.points && <small className="field-error">{errors.points}</small>}
            {!errors.points && tooMany && (
              <small className="field-warn">That's the most points a shortcut can have ({PATH_MAX_POINTS}).</small>
            )}
            {!errors.points && length > LONG_PATH && (
              <small className="field-warn">This shortcut is over {formatPathLength(LONG_PATH)} long. Check the points.</small>
            )}
            {!errors.points && farFromCampus && (
              <small className="field-warn">Part of this shortcut is more than 3 km from the UMS campus.</small>
            )}
          </section>
        </div>

        <div className="form-side">
          <section className="panel form-card">
            <h3 className="form-card-title">Details</h3>

            <label className="form-field">
              <span>
                Name <em>*</em>
              </span>
              <input
                value={values.name}
                onChange={(e) => set('name')(e.target.value)}
                maxLength={PATH_NAME_MAX}
                placeholder="e.g. Stairs near Library"
              />
              {errors.name && <small className="field-error">{errors.name}</small>}
              {!errors.name && duplicateName && (
                <small className="field-warn">Another shortcut is already called “{duplicateName.name}”.</small>
              )}
            </label>

            <div className="form-field">
              <span>
                Type <em>*</em>
              </span>
              <div className="segmented full path-type-picker" role="radiogroup" aria-label="Type">
                {CAMPUS_PATH_TYPES.map((t) => (
                  <button
                    key={t.key}
                    type="button"
                    role="radio"
                    aria-checked={values.type === t.key}
                    className={values.type === t.key ? 'on' : ''}
                    onClick={() => set('type')(t.key)}
                  >
                    <i className="path-swatch" style={{ background: t.color }} aria-hidden />
                    {t.label}
                  </button>
                ))}
              </div>
              {errors.type && <small className="field-error">{errors.type}</small>}
            </div>

            <label className="toggle-field">
              <input type="checkbox" checked={values.active} onChange={(e) => set('active')(e.target.checked)} />
              <span>
                <strong>Use in the app</strong>
                <small>When off, the shortcut stays saved but the app's walking routes don't use it.</small>
              </span>
            </label>

            <label className="form-field">
              <span>
                Note
                <i className="counter">
                  {values.note.trim().length}/{PATH_NOTE_MAX}
                </i>
              </span>
              <textarea
                rows={3}
                maxLength={PATH_NOTE_MAX}
                value={values.note}
                onChange={(e) => set('note')(e.target.value)}
                placeholder="For admins, e.g. Steep; the gate is locked after 10 PM"
              />
              {errors.note && <small className="field-error">{errors.note}</small>}
            </label>
          </section>
        </div>
      </div>

      <div className="form-footer">
        {saveError && <span className="form-footer-error">{saveError}</span>}
        <button type="button" className="btn btn-ghost" onClick={handleCancel} disabled={saving}>
          Cancel
        </button>
        {!isNew && (
          <button type="button" className="btn btn-ghost-danger" onClick={() => setConfirmDelete(true)} disabled={saving}>
            Delete
          </button>
        )}
        <span className="form-footer-spacer" />
        <button type="button" className="btn btn-primary" onClick={handleSave} disabled={saving}>
          {saving ? 'Saving…' : isNew ? 'Add shortcut' : 'Save changes'}
        </button>
      </div>

      {confirmDelete && (
        <ConfirmDialog
          title="Delete this shortcut?"
          message={`“${existing.name}” will be removed and the app stops using it. To keep it but stop using it, turn off “Use in the app” instead.`}
          confirmLabel="Delete shortcut"
          onCancel={() => setConfirmDelete(false)}
          onConfirm={async () => {
            await deleteCampusPath(pathId);
            setDirty(false);
            navigate('/shortcuts', { state: { toast: 'Shortcut deleted' } });
          }}
        />
      )}
    </div>
  );
}
