import { lazy, Suspense, useEffect, useMemo, useRef, useState } from 'react';
import { Link, useNavigate, useParams } from 'react-router-dom';
import { useAuth } from '../auth/AuthContext';
import GalleryEditor from '../components/GalleryEditor';
import { BmRef, LangSwitch } from '../components/LangBits';
import OpeningHoursField from '../components/OpeningHoursField';
import LocationPreview from '../components/LocationPreview';
import LocationTourCard, { visitMinutesError } from '../components/LocationTourCard';
import { LocationStatusChip } from '../components/LocationBits';
import { saveLocation } from '../data/locationActions';
import { GALLERY_MAX, useLocationPhotos } from '../data/locationPhotos';
import { hoursErrors, hoursMsForForm, hoursMsFrom } from '../data/openingHours';
import {
  CAMPUS_CENTER,
  campusToday,
  formatDay,
  nextDay,
  LOCATION_CATEGORIES,
  SUGGESTED_TAGS,
  DEFAULT_TOUR_PRIORITY,
  VISIT_MINUTES_DEFAULT,
  distanceMeters,
  imageSrc,
  questsForLocation,
  useLocationImage,
  useLocations,
  useQuests,
} from '../data/locationsData';
import { compressCoverImage } from '../utils/image';
import { cleanMs, tagMapFrom, tagMsFor, tagsMsFrom, text } from '../data/translations';

const MapPicker = lazy(() => import('../components/MapPicker'));

const SHORT_MAX = 160;
const MS_TEXT = { name: '', description: '', fullDescription: '', address: '', openingHours: '', closureNote: '' };
const CLOSURE_MAX = 160;
const EMPTY_MS = { ...MS_TEXT, extraHours: {} }; // extraHours: line id -> { label, hours }

const EMPTY = {
  name: '',
  category: '',
  description: '',
  fullDescription: '',
  latitude: '',
  longitude: '',
  address: '',
  openingHours: '',
  openingHoursLabel: '',
  extraHours: [],
  temporarilyClosed: false,
  closureNote: '',
  reopensOn: '',
  tags: [],
  ms: EMPTY_MS, // Bahasa Melayu text fields
  msTags: {}, // English tag -> the Malay typed for it (suggested tags have built-in Malay)
  // Campus Tours (see locationsData.js)
  touristHighlight: false,
  tourPriority: DEFAULT_TOUR_PRIORITY,
  visitMinutes: String(VISIT_MINUTES_DEFAULT),
  isEntryPoint: false,
  interests: [],
};

const toNumber = (v) => (v === '' || v == null ? NaN : Number(v));
const kb = (base64) => Math.round((base64.length * 3) / 4 / 1024);

function validate(values) {
  const errors = {};
  if (!values.name.trim()) errors.name = 'Enter a name.';
  if (!values.category) errors.category = 'Choose a category.';
  if (!values.description.trim()) errors.description = 'Write a short description.';
  else if (values.description.trim().length > SHORT_MAX) errors.description = `Keep it under ${SHORT_MAX} characters.`;
  const lat = toNumber(values.latitude);
  const lng = toNumber(values.longitude);
  if (!Number.isFinite(lat) || !Number.isFinite(lng)) errors.coordinates = 'Click the map to place the location.';
  else if (lat < -90 || lat > 90 || lng < -180 || lng > 180) errors.coordinates = 'These coordinates are not valid.';
  if (values.temporarilyClosed && values.reopensOn && values.reopensOn <= campusToday()) {
    errors.reopensOn = 'This day has already come. Pick a later day, or leave it empty.';
  }
  const hours = hoursErrors(values);
  if (hours) errors.hours = hours;
  const minutes = visitMinutesError(values);
  if (minutes) errors.visitMinutes = minutes;
  return errors;
}

export default function LocationFormPage() {
  const { locationId } = useParams();
  const isNew = !locationId;
  const navigate = useNavigate();
  const { user: admin } = useAuth();
  const { locations, loading } = useLocations();
  const quests = useQuests();

  const existing = isNew ? null : locations.find((l) => l.id === locationId);
  const existingImage = useLocationImage(existing?.id, existing?.hasCoverImage);
  const existingPhotos = useLocationPhotos(isNew ? null : locationId);

  const [values, setValues] = useState(EMPTY);
  const [initialised, setInitialised] = useState(isNew);
  const [cover, setCover] = useState(undefined); // undefined = unchanged, null = removed, {full, thumb}
  const [coverBusy, setCoverBusy] = useState(false);
  const [coverError, setCoverError] = useState('');
  const [customTag, setCustomTag] = useState('');
  const [errors, setErrors] = useState({});
  const [saving, setSaving] = useState(null); // 'draft' | 'active' | 'save'
  const [saveError, setSaveError] = useState('');
  const [previewOpen, setPreviewOpen] = useState(false);
  const [dirty, setDirty] = useState(false);
  const [gallery, setGallery] = useState([]);
  const [galleryReady, setGalleryReady] = useState(isNew);
  const [galleryChanged, setGalleryChanged] = useState(false);
  const [savingText, setSavingText] = useState('');
  const [lang, setLang] = useState('en');
  const bm = lang === 'ms';
  const fileRef = useRef(null);

  // Load the existing gallery once (edit mode).
  useEffect(() => {
    if (galleryReady || existingPhotos.loading) return;
    setGallery(existingPhotos.photos.map((p) => ({ ...p, isNew: false })));
    setGalleryReady(true);
  }, [existingPhotos, galleryReady]);

  function changeGallery(items) {
    setGallery(items);
    setGalleryChanged(true);
    setDirty(true);
  }

  // Fill the form once the location has loaded (edit mode).
  useEffect(() => {
    if (initialised || !existing) return;
    setValues({
      name: existing.name,
      category: existing.category,
      description: existing.description,
      fullDescription: existing.fullDescription,
      latitude: existing.latitude ?? '',
      longitude: existing.longitude ?? '',
      address: existing.address,
      openingHours: existing.openingHours,
      openingHoursLabel: existing.openingHoursLabel,
      extraHours: existing.extraHours,
      temporarilyClosed: existing.temporarilyClosed,
      closureNote: existing.closureNote,
      reopensOn: existing.reopensOn,
      tags: existing.tags,
      ms: {
        ...Object.fromEntries(Object.keys(MS_TEXT).map((k) => [k, text(existing.ms[k])])),
        ...hoursMsForForm(existing),
      },
      msTags: tagMapFrom(existing.tags, existing.ms.tags),
      touristHighlight: existing.touristHighlight,
      tourPriority: existing.tourPriority,
      visitMinutes: String(existing.visitMinutes ?? VISIT_MINUTES_DEFAULT),
      isEntryPoint: existing.isEntryPoint,
      interests: existing.interests,
    });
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
    setValues((v) => ({ ...v, [field]: value }));
    setDirty(true);
    if (errors[field] || (field === 'latitude' || field === 'longitude' ? errors.coordinates : false)) {
      setErrors((e) => ({ ...e, [field]: undefined, coordinates: undefined }));
    }
  };

  const setMs = (field) => (value) => {
    setValues((v) => ({ ...v, ms: { ...v.ms, [field]: value } }));
    setDirty(true);
  };
  const setTagMs = (tag, value) => {
    setValues((v) => ({ ...v, msTags: { ...v.msTags, [tag]: value } }));
    setDirty(true);
  };
  const bmToDo = ['name', 'description'].filter((f) => text(values[f]) && !text(values.ms[f])).length;

  // Everything in Malay, in the shape it's saved (and previewed) in.
  const msToSave = () => ({
    ...values.ms,
    ...hoursMsFrom(values),
    tags: tagsMsFrom(values.tags, values.msTags),
  });

  const point = useMemo(() => {
    const lat = toNumber(values.latitude);
    const lng = toNumber(values.longitude);
    return Number.isFinite(lat) && Number.isFinite(lng) ? { latitude: lat, longitude: lng } : null;
  }, [values.latitude, values.longitude]);

  const others = useMemo(
    () => locations.filter((l) => l.id !== locationId && l.latitude != null),
    [locations, locationId],
  );

  // Duplicate hints: same name, or another location within 25 m.
  const duplicateName = values.name.trim()
    ? others.find((l) => l.name.trim().toLowerCase() === values.name.trim().toLowerCase())
    : null;
  const nearby = point ? others.find((l) => distanceMeters(point, l) <= 25) : null;
  const farFromCampus = point ? distanceMeters(point, CAMPUS_CENTER) > 3000 : false;

  function placePin({ latitude, longitude }) {
    setValues((v) => ({ ...v, latitude: Number(latitude.toFixed(7)), longitude: Number(longitude.toFixed(7)) }));
    setDirty(true);
    setErrors((e) => ({ ...e, coordinates: undefined }));
  }

  // Pasting "6.0380, 116.1251" into the latitude box fills both.
  function handleLatPaste(e) {
    const text = e.clipboardData.getData('text');
    const match = text.match(/(-?\d+(?:\.\d+)?)\s*[,\s]\s*(-?\d+(?:\.\d+)?)/);
    if (match) {
      e.preventDefault();
      placePin({ latitude: Number(match[1]), longitude: Number(match[2]) });
    }
  }

  async function handleFile(file) {
    if (!file) return;
    setCoverError('');
    setCoverBusy(true);
    try {
      const result = await compressCoverImage(file);
      setCover(result);
      setDirty(true);
    } catch (err) {
      setCoverError(err.message);
    } finally {
      setCoverBusy(false);
      if (fileRef.current) fileRef.current.value = '';
    }
  }

  function toggleTag(tag) {
    set('tags')(values.tags.includes(tag) ? values.tags.filter((t) => t !== tag) : [...values.tags, tag]);
  }

  function addCustomTag() {
    const tag = customTag.trim().replace(/\s+/g, ' ').slice(0, 24);
    if (tag && !values.tags.some((t) => t.toLowerCase() === tag.toLowerCase())) set('tags')([...values.tags, tag]);
    setCustomTag('');
  }

  async function handleSave(mode) {
    const found = validate(values);
    setErrors(found);
    if (Object.keys(found).length) {
      setLang('en'); // the errors are on the English fields
      setTimeout(() => document.querySelector('.field-error')?.scrollIntoView({ behavior: 'smooth', block: 'center' }), 0);
      return;
    }
    setSaving(mode);
    setSaveError('');
    try {
      const status = mode === 'save' ? undefined : mode; // 'save' keeps the current status
      const id = await saveLocation({
        id: isNew ? undefined : locationId,
        values,
        ms: cleanMs(msToSave()),
        status: isNew && !status ? 'draft' : status,
        cover,
        gallery: galleryChanged ? { items: gallery, original: existingPhotos.photos } : undefined,
        adminId: admin?.uid ?? null,
        onProgress: setSavingText,
      });
      setDirty(false);
      const toast = mode === 'active' ? 'Location published' : mode === 'draft' ? 'Saved as draft' : 'Changes saved';
      navigate(`/locations/${id}`, { state: { toast } });
    } catch (err) {
      console.warn('[save location]', err);
      setSaveError(
        err?.code === 'permission-denied'
          ? 'Firestore blocked this save. Check that the latest rules are published.'
          : 'The location could not be saved. Please try again.',
      );
      setSaving(null);
      setSavingText('');
    }
  }

  function handleCancel() {
    if (dirty && !window.confirm('Discard your unsaved changes?')) return;
    navigate(isNew ? '/locations' : `/locations/${locationId}`);
  }

  if (!isNew && !existing) {
    return (
      <div className="panel module-placeholder">
        <h2>{loading ? 'Loading location…' : 'Location not found'}</h2>
        {!loading && (
          <Link to="/locations" className="panel-link">
            ← Back to locations
          </Link>
        )}
      </div>
    );
  }

  const coverSrc =
    cover === null ? null : cover ? imageSrc(cover.full) : imageSrc(existingImage.image) ?? imageSrc(existing?.coverThumb);
  const status = existing?.status ?? 'draft';
  const showDraftPublish = isNew || status === 'draft';
  const previewLocation = {
    ...values,
    ms: msToSave(),
    latitude: point?.latitude,
    longitude: point?.longitude,
    status: isNew ? 'draft' : status,
  };
  const previewQuests = point
    ? questsForLocation({ id: locationId ?? '__new__', name: values.name, ...point }, quests.docs)
    : [];

  return (
    <div className="form-page">
      <div className="form-page-head">
        <button type="button" className="back-link" onClick={handleCancel}>
          ← Locations
        </button>
        <div className="form-page-title">
          <h2>{isNew ? 'Add Location' : `Edit ${existing.name}`}</h2>
          {!isNew && <LocationStatusChip status={status} />}
        </div>
        <LangSwitch lang={lang} onChange={setLang} missing={bmToDo} />
      </div>

      <div className="form-grid">
        <div className="form-side">
          <section className="panel form-card">
            <h3 className="form-card-title">Details</h3>

            {bm ? (
              <label className="form-field">
                <span>Name</span>
                <BmRef text={values.name} />
                <input value={values.ms.name} onChange={(e) => setMs('name')(e.target.value)} maxLength={80} placeholder="cth. Muzium Marin" />
              </label>
            ) : (
            <label className="form-field">
              <span>
                Name <em>*</em>
              </span>
              <input value={values.name} onChange={(e) => set('name')(e.target.value)} maxLength={80} placeholder="e.g. Marine Museum" />
              {errors.name && <small className="field-error">{errors.name}</small>}
              {!errors.name && duplicateName && (
                <small className="field-warn">Another location is already called “{duplicateName.name}”.</small>
              )}
            </label>
            )}

            <label className="form-field">
              <span>
                Category <em>*</em>
              </span>
              <select className="select full" value={values.category} onChange={(e) => set('category')(e.target.value)}>
                <option value="" disabled>
                  Choose a category
                </option>
                {LOCATION_CATEGORIES.map((c) => (
                  <option key={c.key} value={c.key}>
                    {c.icon} {c.label}
                  </option>
                ))}
              </select>
              {errors.category && <small className="field-error">{errors.category}</small>}
            </label>

            {bm ? (
              <>
                <label className="form-field">
                  <span>
                    Short description
                    <i className="counter">
                      {values.ms.description.trim().length}/{SHORT_MAX}
                    </i>
                  </span>
                  <BmRef text={values.description} />
                  <textarea
                    rows={2}
                    maxLength={SHORT_MAX}
                    value={values.ms.description}
                    onChange={(e) => setMs('description')(e.target.value)}
                    placeholder="Satu atau dua ayat untuk kad peta"
                  />
                </label>
                <label className="form-field">
                  <span>Full description</span>
                  <BmRef text={values.fullDescription} empty="No full description in English" />
                  <textarea
                    rows={5}
                    value={values.ms.fullDescription}
                    onChange={(e) => setMs('fullDescription')(e.target.value)}
                    placeholder="Sejarah, perkara menarik, tip untuk pelawat"
                  />
                </label>
              </>
            ) : (
              <>
            <label className="form-field">
              <span>
                Short description <em>*</em>
                <i className="counter">
                  {values.description.trim().length}/{SHORT_MAX}
                </i>
              </span>
              <textarea
                rows={2}
                value={values.description}
                onChange={(e) => set('description')(e.target.value)}
                placeholder="One or two sentences shown on the map card"
              />
              {errors.description && <small className="field-error">{errors.description}</small>}
            </label>

            <label className="form-field">
              <span>Full description</span>
              <textarea
                rows={5}
                value={values.fullDescription}
                onChange={(e) => set('fullDescription')(e.target.value)}
                placeholder="History, what to see, tips for visitors"
              />
            </label>
              </>
            )}

            {bm ? (
              <label className="form-field">
                <span>Address / campus area</span>
                <BmRef text={values.address} empty="No address in English" />
                <input value={values.ms.address} onChange={(e) => setMs('address')(e.target.value)} placeholder="Only if it differs, e.g. berhampiran Fakulti Sains" />
              </label>
            ) : (
              <label className="form-field">
                <span>Address / campus area</span>
                <input value={values.address} onChange={(e) => set('address')(e.target.value)} placeholder="e.g. Jalan UMS, near Faculty of Science" />
              </label>
            )}

            {/* Hours problems show after a failed save, then update as the admin fixes them. */}
            <OpeningHoursField values={values} set={set} setMs={setMs} errors={errors.hours ? hoursErrors(values) : undefined} bm={bm} />

            {bm ? (
              values.temporarilyClosed && (
                <label className="form-field">
                  <span>Why it’s closed</span>
                  <BmRef text={values.closureNote} empty="No reason in English" />
                  <input
                    value={values.ms.closureNote}
                    onChange={(e) => setMs('closureNote')(e.target.value)}
                    maxLength={CLOSURE_MAX}
                    placeholder="cth. Kerja pengubahsuaian hingga Mac 2027"
                  />
                </label>
              )
            ) : (
              <>
                <label className={`toggle-field ${values.temporarilyClosed ? 'closed' : ''}`}>
                  <input type="checkbox" checked={values.temporarilyClosed} onChange={(e) => set('temporarilyClosed')(e.target.checked)} />
                  <span>
                    <strong>Closed for now, until further notice</strong>
                    <small>For renovation, construction or anything else. Players still see the place, marked as closed, and tours skip it.</small>
                  </span>
                </label>
                {values.temporarilyClosed && (
                  <label className="form-field">
                    <span>
                      Why it’s closed
                      <i className="counter">
                        {values.closureNote.trim().length}/{CLOSURE_MAX}
                      </i>
                    </span>
                    <input
                      value={values.closureNote}
                      onChange={(e) => set('closureNote')(e.target.value)}
                      maxLength={CLOSURE_MAX}
                      placeholder="e.g. Renovation works until March 2027"
                    />
                    <small className="form-hint inline">Optional. Players see it on the place’s card.</small>
                  </label>
                )}
                {values.temporarilyClosed && (
                  <div className="form-field">
                    <span>Reopens on</span>
                    <div className="tag-add">
                      <input
                        type="date"
                        value={values.reopensOn}
                        min={nextDay(campusToday())}
                        onChange={(e) => set('reopensOn')(e.target.value)}
                        aria-label="Reopens on"
                      />
                      {values.reopensOn && (
                        <button type="button" className="btn btn-ghost" onClick={() => set('reopensOn')('')}>
                          Clear
                        </button>
                      )}
                    </div>
                    {errors.reopensOn ? (
                      <small className="field-error">{errors.reopensOn}</small>
                    ) : (
                      <small className="form-hint inline">
                        {values.reopensOn
                          ? `Optional. From ${formatDay(values.reopensOn, { long: true })}, the app shows the place as open again by itself.`
                          : 'Optional. Leave it empty to keep the place closed until you switch this off.'}
                      </small>
                    )}
                  </div>
                )}
              </>
            )}

            {bm ? (
              <div className="form-field">
                <span>Tags</span>
                {values.tags.length === 0 ? (
                  <small className="form-hint inline">No tags chosen. Choose them on the English tab.</small>
                ) : (
                  <div className="bm-list">
                    {values.tags.map((t) => (
                      <div key={t} className="bm-option tag-ms">
                        <span aria-hidden>🏷️</span>
                        <BmRef text={t} />
                        <input
                          value={tagMsFor(t, values.msTags)}
                          onChange={(e) => setTagMs(t, e.target.value)}
                          maxLength={24}
                          aria-label={`Malay for the tag ${t}`}
                          placeholder="Tag dalam Bahasa Melayu"
                        />
                      </div>
                    ))}
                    <small className="form-hint inline">Suggested tags come with their Malay already. Your own tags need it typed.</small>
                  </div>
                )}
              </div>
            ) : (
            <div className="form-field">
              <span>Tags</span>
              <div className="tag-picker">
                {[...new Set([...SUGGESTED_TAGS, ...values.tags])].map((t) => (
                  <button
                    key={t}
                    type="button"
                    className={`tag-toggle ${values.tags.includes(t) ? 'on' : ''} ${t === 'EcoCampus' ? 'eco' : ''}`}
                    aria-pressed={values.tags.includes(t)}
                    onClick={() => toggleTag(t)}
                  >
                    {t === 'EcoCampus' ? '🌱 ' : ''}
                    {t}
                  </button>
                ))}
              </div>
              <div className="tag-add">
                <input
                  value={customTag}
                  onChange={(e) => setCustomTag(e.target.value)}
                  onKeyDown={(e) => {
                    if (e.key === 'Enter') {
                      e.preventDefault();
                      addCustomTag();
                    }
                  }}
                  placeholder="Add your own tag"
                  maxLength={24}
                />
                <button type="button" className="btn btn-ghost" onClick={addCustomTag} disabled={!customTag.trim()}>
                  Add
                </button>
              </div>
            </div>
            )}
          </section>

          <section className="panel form-card">
            <h3 className="form-card-title">
              Photo gallery
              <span className="form-card-count">
                {gallery.length}/{GALLERY_MAX}
              </span>
            </h3>
            <p className="form-hint top">More views of the place. Players see these after the cover photo.</p>
            {galleryReady ? (
              <GalleryEditor items={gallery} onChange={changeGallery} disabled={!!saving} lang={lang} />
            ) : (
              <p className="empty">Loading photos…</p>
            )}
          </section>
        </div>

        <div className="form-side">
          <section className="panel form-card">
            <h3 className="form-card-title">
              Map position <em>*</em>
            </h3>
            <Suspense fallback={<div className="map-frame" />}>
              <MapPicker value={point} onChange={placePin} others={others} />
            </Suspense>
            <p className="form-hint">Click the map to drop the pin, or drag it to adjust. Grey dots are other locations.</p>
            <div className="form-row tight">
              <label className="form-field">
                <span>Latitude</span>
                <input
                  inputMode="decimal"
                  value={values.latitude}
                  onChange={(e) => set('latitude')(e.target.value)}
                  onPaste={handleLatPaste}
                  placeholder="6.0353"
                />
              </label>
              <label className="form-field">
                <span>Longitude</span>
                <input
                  inputMode="decimal"
                  value={values.longitude}
                  onChange={(e) => set('longitude')(e.target.value)}
                  placeholder="116.1199"
                />
              </label>
            </div>
            {errors.coordinates && <small className="field-error">{errors.coordinates}</small>}
            {!errors.coordinates && nearby && (
              <small className="field-warn">This is within 25 m of “{nearby.name}”. Make sure it isn’t the same place.</small>
            )}
            {!errors.coordinates && !nearby && farFromCampus && (
              <small className="field-warn">This point is more than 3 km from the UMS campus.</small>
            )}
          </section>

          <section className="panel form-card">
            <h3 className="form-card-title">Cover photo</h3>
            <input
              ref={fileRef}
              type="file"
              accept="image/jpeg,image/png,image/webp"
              hidden
              onChange={(e) => handleFile(e.target.files?.[0])}
            />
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

          <LocationTourCard values={values} set={set} error={errors.visitMinutes} bm={bm} />

        </div>
      </div>

      <div className="form-footer">
        {saveError && <span className="form-footer-error">{saveError}</span>}
        <button type="button" className="btn btn-ghost" onClick={handleCancel} disabled={!!saving}>
          Cancel
        </button>
        <button type="button" className="btn btn-ghost" onClick={() => setPreviewOpen(true)} disabled={!!saving}>
          Preview
        </button>
        <span className="form-footer-spacer" />
        {showDraftPublish ? (
          <>
            <button type="button" className="btn btn-ghost" onClick={() => handleSave('draft')} disabled={!!saving}>
              {saving === 'draft' ? savingText || 'Saving…' : 'Save as draft'}
            </button>
            <button type="button" className="btn btn-primary" onClick={() => handleSave('active')} disabled={!!saving}>
              {saving === 'active' ? savingText || 'Publishing…' : 'Publish'}
            </button>
          </>
        ) : (
          <button type="button" className="btn btn-primary" onClick={() => handleSave('save')} disabled={!!saving}>
            {saving ? savingText || 'Saving…' : 'Save changes'}
          </button>
        )}
      </div>

      {previewOpen && (
        <LocationPreview
          location={previewLocation}
          coverSrc={coverSrc}
          gallery={gallery}
          quests={previewQuests}
          onClose={() => setPreviewOpen(false)}
        />
      )}
    </div>
  );
}
