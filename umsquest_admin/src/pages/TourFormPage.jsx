import { lazy, Suspense, useEffect, useMemo, useRef, useState } from 'react';
import { Link, useNavigate, useParams } from 'react-router-dom';
import { useAuth } from '../auth/AuthContext';
import ConfirmDialog from '../components/ConfirmDialog';
import { BmRef, LangSwitch } from '../components/LangBits';
import { StopPicker, TourActiveChip } from '../components/TourBits';
import { deleteTour, saveTour } from '../data/tourActions';
import { imageSrc, useLocations } from '../data/locationsData';
import {
  TOUR_DESCRIPTION_MAX,
  TOUR_NAME_MAX,
  TOUR_THEMES,
  TRAVEL_MODES,
  formatMinutes,
  nextTourOrder,
  stopProblem,
  tourSummary,
  useTourImage,
  useTours,
  validateTour,
} from '../data/toursData';
import { cleanMs, text } from '../data/translations';
import { compressCoverImage } from '../utils/image';

const TourStopsMap = lazy(() => import('../components/TourStopsMap'));

const EMPTY_MS = { name: '', description: '' };
const EMPTY = {
  name: '',
  description: '',
  theme: '',
  travelMode: 'walking',
  stopIds: [],
  startLocationId: '',
  endLocationId: '',
  active: true,
  displayOrder: '',
  ms: EMPTY_MS,
};

const kb = (base64) => Math.round((base64.length * 3) / 4 / 1024);

/** Start or end picker: the app decides when empty. */
function EndPointSelect({ label, value, onChange, emptyLabel, groups, problem, hint }) {
  return (
    <label className="form-field">
      <span>{label}</span>
      <select className="select full" value={value} onChange={(e) => onChange(e.target.value)}>
        <option value="">{emptyLabel}</option>
        {groups
          .filter((g) => g.items.length > 0)
          .map((g) => (
            <optgroup key={g.label} label={g.label}>
              {g.items.map((l) => (
                <option key={l.id} value={l.id}>
                  {l.name}
                </option>
              ))}
            </optgroup>
          ))}
        {value && !groups.some((g) => g.items.some((l) => l.id === value)) && <option value={value}>Unavailable location</option>}
      </select>
      {problem ? <small className="field-warn">{problem}</small> : hint && <small className="form-hint inline">{hint}</small>}
    </label>
  );
}

export default function TourFormPage() {
  const { tourId } = useParams();
  const isNew = !tourId;
  const navigate = useNavigate();
  const { user: admin } = useAuth();
  const { tours, loading } = useTours();
  const { locations, loading: locationsLoading } = useLocations();

  const existing = isNew ? null : tours.find((t) => t.id === tourId);
  const existingImage = useTourImage(existing?.id, existing?.hasCoverImage);

  const [values, setValues] = useState(EMPTY);
  const [initialised, setInitialised] = useState(false);
  const [cover, setCover] = useState(undefined); // undefined = unchanged, null = removed, {full, thumb}
  const [coverBusy, setCoverBusy] = useState(false);
  const [coverError, setCoverError] = useState('');
  const [errors, setErrors] = useState({});
  const [saving, setSaving] = useState(false);
  const [savingText, setSavingText] = useState('');
  const [saveError, setSaveError] = useState('');
  const [dirty, setDirty] = useState(false);
  const [confirmDelete, setConfirmDelete] = useState(false);
  const [lang, setLang] = useState('en');
  const bm = lang === 'ms';
  const fileRef = useRef(null);

  // Fill the form once the tours have loaded: the existing tour, or the next display order for a new one.
  useEffect(() => {
    if (initialised || loading) return;
    if (isNew) {
      setValues((v) => ({ ...v, displayOrder: String(nextTourOrder(tours)) }));
    } else if (existing) {
      setValues({
        name: existing.name,
        description: existing.description,
        theme: existing.theme,
        travelMode: existing.travelMode,
        stopIds: existing.stopIds,
        startLocationId: existing.startLocationId ?? '',
        endLocationId: existing.endLocationId ?? '',
        active: existing.active,
        displayOrder: String(existing.displayOrder ?? tours.findIndex((t) => t.id === existing.id) + 1),
        ms: { name: text(existing.ms.name), description: text(existing.ms.description) },
      });
    } else return;
    setInitialised(true);
  }, [existing, initialised, isNew, loading, tours]);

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
  const setMs = (field) => (value) => {
    setValues((v) => ({ ...v, ms: { ...v.ms, [field]: value } }));
    setDirty(true);
  };
  const toggleStop = (id) => set('stopIds')((ids) => (ids.includes(id) ? ids.filter((x) => x !== id) : [...ids, id]));

  const byId = useMemo(() => Object.fromEntries(locations.map((l) => [l.id, l])), [locations]);
  const summary = tourSummary({ stopIds: values.stopIds }, byId);
  const selected = useMemo(() => new Set(values.stopIds), [values.stopIds]);

  // On the map: every place that can be a stop, plus chosen stops that no longer can.
  const mapPlaces = useMemo(
    () =>
      locations
        .filter((l) => selected.has(l.id) || !stopProblem(l) || l.id === values.startLocationId || l.id === values.endLocationId)
        .map((l) => ({ ...l, problem: stopProblem(l) })),
    [locations, selected, values.startLocationId, values.endLocationId],
  );

  const active = useMemo(() => locations.filter((l) => l.status === 'active'), [locations]);
  const endGroups = useMemo(
    () => [
      { label: 'Tour starts', items: active.filter((l) => l.isEntryPoint) },
      { label: 'Stops in this tour', items: active.filter((l) => !l.isEntryPoint && selected.has(l.id)) },
      { label: 'Other places', items: active.filter((l) => !l.isEntryPoint && !selected.has(l.id)) },
    ],
    [active, selected],
  );
  const endProblem = (id) => {
    if (!id || locationsLoading) return null;
    const l = byId[id];
    if (!l) return 'This location was deleted. Choose another or leave it to the app.';
    if (l.status !== 'active') return 'This location is hidden in the app (not active).';
    return null;
  };
  const bikeReturns = active.filter((l) => l.tags.includes('Bike Rental'));

  const duplicateName = values.name.trim()
    ? tours.find((t) => t.id !== tourId && t.name.trim().toLowerCase() === values.name.trim().toLowerCase())
    : null;
  const bmToDo = ['name', 'description'].filter((f) => text(values[f]) && !text(values.ms[f])).length;

  async function handleFile(file) {
    if (!file) return;
    setCoverError('');
    setCoverBusy(true);
    try {
      setCover(await compressCoverImage(file));
      setDirty(true);
    } catch (err) {
      setCoverError(err.message);
    } finally {
      setCoverBusy(false);
      if (fileRef.current) fileRef.current.value = '';
    }
  }

  async function handleSave() {
    const found = validateTour(values);
    setErrors(found);
    if (Object.keys(found).length) {
      setLang('en'); // the errors are on the English fields
      setTimeout(() => document.querySelector('.field-error')?.scrollIntoView({ behavior: 'smooth', block: 'center' }), 0);
      return;
    }
    setSaving(true);
    setSaveError('');
    try {
      await saveTour({
        id: isNew ? undefined : tourId,
        values,
        ms: cleanMs(values.ms),
        cover,
        adminId: admin?.uid ?? null,
        onProgress: setSavingText,
      });
      setDirty(false);
      navigate('/tours', { state: { toast: isNew ? 'Tour added' : 'Changes saved' } });
    } catch (err) {
      console.warn('[save tour]', err);
      setSaveError(
        err?.code === 'permission-denied'
          ? 'Firestore blocked this save. Check that the latest rules are published.'
          : 'The tour could not be saved. Please try again.',
      );
      setSaving(false);
      setSavingText('');
    }
  }

  function handleCancel() {
    if (dirty && !window.confirm('Discard your unsaved changes?')) return;
    navigate('/tours');
  }

  if (!isNew && !existing) {
    return (
      <div className="panel module-placeholder">
        <h2>{loading ? 'Loading tour…' : 'Tour not found'}</h2>
        {!loading && (
          <Link to="/tours" className="panel-link">
            ← Back to tours
          </Link>
        )}
      </div>
    );
  }

  const coverSrc =
    cover === null ? null : cover ? imageSrc(cover.full) : imageSrc(existingImage.image) ?? imageSrc(existing?.coverThumb);
  const stopCount = values.stopIds.length;

  return (
    <div className="form-page">
      <div className="form-page-head">
        <button type="button" className="back-link" onClick={handleCancel}>
          ← Campus Tours
        </button>
        <div className="form-page-title">
          <h2>{isNew ? 'Add Tour' : `Edit ${existing.name}`}</h2>
          {!isNew && <TourActiveChip active={existing.active} />}
        </div>
        <LangSwitch lang={lang} onChange={setLang} missing={bmToDo} />
      </div>

      <div className="form-grid">
        <div className="form-side">
          <section className="panel form-card">
            <h3 className="form-card-title">Details</h3>

            {bm ? (
              <>
                <label className="form-field">
                  <span>Name</span>
                  <BmRef text={values.name} />
                  <input value={values.ms.name} onChange={(e) => setMs('name')(e.target.value)} maxLength={TOUR_NAME_MAX} placeholder="cth. Jejak Warisan UMS" />
                </label>
                <label className="form-field">
                  <span>
                    Description
                    <i className="counter">
                      {values.ms.description.trim().length}/{TOUR_DESCRIPTION_MAX}
                    </i>
                  </span>
                  <BmRef text={values.description} />
                  <textarea
                    rows={3}
                    maxLength={TOUR_DESCRIPTION_MAX}
                    value={values.ms.description}
                    onChange={(e) => setMs('description')(e.target.value)}
                    placeholder="Apa yang pelawat akan lihat dalam lawatan ini"
                  />
                </label>
              </>
            ) : (
              <>
                <label className="form-field">
                  <span>
                    Name <em>*</em>
                  </span>
                  <input value={values.name} onChange={(e) => set('name')(e.target.value)} maxLength={TOUR_NAME_MAX} placeholder="e.g. UMS Heritage Trail" />
                  {errors.name && <small className="field-error">{errors.name}</small>}
                  {!errors.name && duplicateName && <small className="field-warn">Another tour is already called “{duplicateName.name}”.</small>}
                </label>
                <label className="form-field">
                  <span>
                    Description <em>*</em>
                    <i className="counter">
                      {values.description.trim().length}/{TOUR_DESCRIPTION_MAX}
                    </i>
                  </span>
                  <textarea
                    rows={3}
                    maxLength={TOUR_DESCRIPTION_MAX}
                    value={values.description}
                    onChange={(e) => set('description')(e.target.value)}
                    placeholder="What visitors will see on this tour"
                  />
                  {errors.description && <small className="field-error">{errors.description}</small>}
                </label>
              </>
            )}

            <div className="form-row">
              <label className="form-field">
                <span>
                  Theme <em>*</em>
                </span>
                <select className="select full" value={values.theme} onChange={(e) => set('theme')(e.target.value)}>
                  <option value="" disabled>
                    Choose a theme
                  </option>
                  {TOUR_THEMES.map((t) => (
                    <option key={t.key} value={t.key}>
                      {bm ? `${t.label} · ${t.ms}` : t.label}
                    </option>
                  ))}
                </select>
                {errors.theme && <small className="field-error">{errors.theme}</small>}
              </label>
              <label className="form-field">
                <span>Display order</span>
                <input inputMode="numeric" value={values.displayOrder} onChange={(e) => set('displayOrder')(e.target.value.replace(/\D/g, '').slice(0, 3))} />
                {errors.displayOrder ? (
                  <small className="field-error">{errors.displayOrder}</small>
                ) : (
                  <small className="form-hint inline">Lower numbers come first in the app</small>
                )}
              </label>
            </div>

            <div className="form-field">
              <span>Suggested travel</span>
              <div className="segmented full" role="radiogroup" aria-label="Suggested travel">
                {TRAVEL_MODES.map((m) => (
                  <button
                    key={m.key}
                    type="button"
                    role="radio"
                    aria-checked={values.travelMode === m.key}
                    className={values.travelMode === m.key ? 'on' : ''}
                    onClick={() => set('travelMode')(m.key)}
                  >
                    <span aria-hidden>{m.icon}</span> {bm ? m.ms : m.label}
                  </button>
                ))}
              </div>
              <small className="form-hint inline">The app suggests this mode; visitors can still change it.</small>
            </div>

            <label className="toggle-field">
              <input type="checkbox" checked={values.active} onChange={(e) => set('active')(e.target.checked)} />
              <span>
                <strong>Offer in the app</strong>
                <small>When off, the tour stays saved but visitors don’t see it.</small>
              </span>
            </label>
          </section>

          <section className="panel form-card">
            <h3 className="form-card-title">Cover photo</h3>
            <input ref={fileRef} type="file" accept="image/jpeg,image/png,image/webp" hidden onChange={(e) => handleFile(e.target.files?.[0])} />
            {coverSrc ? (
              <div className="cover-preview">
                <img src={coverSrc} alt="" />
                <div className="cover-actions">
                  <button type="button" className="btn btn-ghost" onClick={() => fileRef.current?.click()} disabled={coverBusy}>
                    Replace
                  </button>
                  <button
                    type="button"
                    className="btn btn-ghost-danger"
                    onClick={() => {
                      setCover(null);
                      setDirty(true);
                    }}
                    disabled={coverBusy}
                  >
                    Remove
                  </button>
                </div>
              </div>
            ) : (
              <button
                type="button"
                className={`dropzone ${coverBusy ? 'busy' : ''}`}
                onClick={() => fileRef.current?.click()}
                onDragOver={(e) => e.preventDefault()}
                onDrop={(e) => {
                  e.preventDefault();
                  handleFile(e.dataTransfer.files?.[0]);
                }}
                disabled={coverBusy}
              >
                <span className="dropzone-icon">🖼️</span>
                <strong>{coverBusy ? 'Optimising photo…' : 'Upload a photo'}</strong>
                <span>JPG, PNG or WebP · drag & drop or click</span>
              </button>
            )}
            {cover && <p className="form-hint">Optimised to {kb(cover.full)} KB for the app.</p>}
            {coverError && <small className="field-error">{coverError}</small>}
          </section>
        </div>

        <div className="form-side">
          <section className="panel form-card">
            <h3 className="form-card-title">
              Stops <em>*</em>
              <span className="form-card-count">
                {stopCount === 1 ? '1 stop' : `${stopCount} stops`} · {formatMinutes(summary.visitMinutes)} at the stops
              </span>
            </h3>
            <p className="tour-order-note">
              <span aria-hidden>🗺️</span>
              The app orders the stops from each visitor’s position.
            </p>
            <Suspense fallback={<div className="map-frame" />}>
              <TourStopsMap
                places={mapPlaces}
                selected={selected}
                startId={values.startLocationId}
                endId={values.endLocationId}
                onToggle={toggleStop}
              />
            </Suspense>
            <div className="path-legend tour-legend">
              <span>
                <i className="tour-pin on legend" aria-hidden />
                In this tour
              </span>
              <span>
                <i className="tour-pin legend" aria-hidden />
                Tour stop, not chosen
              </span>
              <span>
                <i className="tour-pin ends legend" aria-hidden>
                  S
                </i>
                Start
              </span>
              <span>
                <i className="tour-pin ends legend" aria-hidden>
                  E
                </i>
                End
              </span>
            </div>
            <p className="form-hint">
              Click a pin or tick a place below. Minutes at the stops don’t include travel between them; the app adds that for each visitor.
            </p>
            {errors.stopIds && <small className="field-error">{errors.stopIds}</small>}
            {summary.problemCount > 0 && (
              <small className="field-warn">
                {summary.problemCount === 1 ? '1 stop' : `${summary.problemCount} stops`} can’t be used by the app right now. The app skips
                them; untick them or fix the location.
              </small>
            )}
            {locationsLoading ? (
              <p className="empty small">Loading places…</p>
            ) : (
              <StopPicker locations={locations} value={values.stopIds} onToggle={toggleStop} />
            )}
          </section>

          <section className="panel form-card">
            <h3 className="form-card-title">Start and end</h3>
            <p className="form-hint top">Optional. Leave them empty and the app starts at the stop nearest the visitor.</p>
            <EndPointSelect
              label="Start at"
              value={values.startLocationId}
              onChange={set('startLocationId')}
              emptyLabel="The stop nearest the visitor"
              groups={endGroups}
              problem={endProblem(values.startLocationId)}
              hint="Tour starts are places marked “Good place to start a tour”."
            />
            <EndPointSelect
              label="End at"
              value={values.endLocationId}
              onChange={set('endLocationId')}
              emptyLabel="Wherever the last stop is"
              groups={endGroups}
              problem={endProblem(values.endLocationId)}
            />
            {values.travelMode === 'cycling' && !values.endLocationId && bikeReturns.length > 0 && (
              <span className="preset-row tour-suggest">
                <small>Cycling tours often end where the bike goes back:</small>
                {bikeReturns.map((l) => (
                  <button key={l.id} type="button" className="preset" onClick={() => set('endLocationId')(l.id)}>
                    End at {l.name}
                  </button>
                ))}
              </span>
            )}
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
          {saving ? savingText || 'Saving…' : isNew ? 'Add tour' : 'Save changes'}
        </button>
      </div>

      {confirmDelete && (
        <ConfirmDialog
          title="Delete this tour?"
          message={`“${existing.name}” and its cover photo will be removed, and visitors can no longer start it. Players’ past tour progress is kept. To keep it but hide it, turn off “Offer in the app” instead.`}
          confirmLabel="Delete tour"
          onCancel={() => setConfirmDelete(false)}
          onConfirm={async () => {
            await deleteTour(tourId);
            setDirty(false);
            navigate('/tours', { state: { toast: 'Tour deleted' } });
          }}
        />
      )}
    </div>
  );
}
