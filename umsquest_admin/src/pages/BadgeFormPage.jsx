import { useEffect, useMemo, useRef, useState } from 'react';
import { Link, useLocation, useNavigate, useParams } from 'react-router-dom';
import { useAuth } from '../auth/AuthContext';
import BadgePreview from '../components/BadgePreview';
import { BmRef, LangSwitch } from '../components/LangBits';
import { cleanMs, text } from '../data/translations';
import { BadgeArt, BadgeStatusChip } from '../components/BadgeBits';
import { criteriaFields, nextBadgeOrder, saveBadge } from '../data/badgeActions';
import {
  BADGE_CATEGORIES,
  CRITERIA_TYPES,
  EMPTY_EARN_STATS,
  QUEST_MODE_LABEL,
  RARITIES,
  badgeImageSrc,
  criteriaOf,
  useBadgeEarners,
  useBadgeImage,
  useBadgesLive,
} from '../data/badgesData';
import { QUEST_CATEGORIES } from '../data/questsData';
import { useBadgeLookups } from '../data/useBadgeLookups';
import { prepareBadgeImage } from '../utils/image';

const DESCRIPTION_MAX = 160;
const isInt = (v, min, max) => /^\d+$/.test(String(v)) && Number(v) >= min && Number(v) <= max;
const hourText = (h) => `${((h + 11) % 12) + 1}:00 ${h < 12 ? 'am' : 'pm'}`;

const EMPTY = {
  name: '',
  description: '',
  category: 'exploration',
  rarity: 'common',
  criteriaType: 'questCount',
  criteriaThreshold: '5',
  criteriaQuestId: '',
  criteriaLocationId: '',
  criteriaMode: 'gps',
  criteriaCategory: 'nature',
  timeWhen: 'after',
  hour: '21',
  isStudentOnly: false,
  isSecret: false,
  displayOrder: '',
};

const VALUE_LIMITS = {
  level: [1, 100],
  streak: [2, 365],
  points: [1, 1000000],
  toursCompleted: [1, 100],
};

function validate(v, { publishing, hasArt, questIds, locationIds, badgeCount }) {
  const e = {};
  if (!v.name.trim()) e.name = 'Give the badge a name.';
  if (!v.description.trim()) e.description = 'Describe the badge.';
  else if (v.description.trim().length > DESCRIPTION_MAX) e.description = `Keep it under ${DESCRIPTION_MAX} characters.`;
  if (!isInt(v.displayOrder, 1, 999)) e.displayOrder = 'A number from 1 to 999.';

  const c = criteriaOf(v.criteriaType);
  if (c.value) {
    const [min, max] = VALUE_LIMITS[v.criteriaType] ?? [1, v.criteriaType === 'badgeCount' ? Math.max(1, badgeCount) : 10000];
    if (!isInt(v.criteriaThreshold, min, max)) e.criteriaThreshold = `A number from ${min} to ${max.toLocaleString('en-MY')}.`;
  }
  if (c.quest && (!v.criteriaQuestId || !questIds.has(v.criteriaQuestId))) e.criteria = 'Choose the quest.';
  if (c.location && (!v.criteriaLocationId || !locationIds.has(v.criteriaLocationId))) e.criteria = 'Choose the location.';
  if (publishing && !hasArt) e.image = 'Upload the badge image before publishing.';
  return e;
}

export default function BadgeFormPage() {
  const { badgeId } = useParams();
  const isNew = !badgeId;
  const navigate = useNavigate();
  const routerLocation = useLocation();
  const { user: admin } = useAuth();
  const { badges, loading } = useBadgesLive();
  const earners = useBadgeEarners();
  const lookups = useBadgeLookups();

  const existing = isNew ? null : badges.find((b) => b.id === badgeId);
  const existingImage = useBadgeImage(existing?.id, existing?.hasImage);
  const stats = (badgeId && earners.byBadge[badgeId]) || EMPTY_EARN_STATS;

  const [values, setValues] = useState(EMPTY);
  const [initialised, setInitialised] = useState(false);
  const [image, setImage] = useState(undefined); // undefined unchanged · null removed · new
  const [imageBusy, setImageBusy] = useState(false);
  const [imageError, setImageError] = useState('');
  const [errors, setErrors] = useState({});
  const [saving, setSaving] = useState(null);
  const [saveError, setSaveError] = useState('');
  const [previewOpen, setPreviewOpen] = useState(false);
  const [dirty, setDirty] = useState(false);
  const [toast, setToast] = useState(routerLocation.state?.toast ?? '');
  const [lang, setLang] = useState('en');
  const [ms, setMsValues] = useState({ name: '', description: '' }); // Bahasa Melayu
  const bm = lang === 'ms';
  const fileRef = useRef(null);

  useEffect(() => {
    if (!toast) return undefined;
    const t = setTimeout(() => setToast(''), 2600);
    return () => clearTimeout(t);
  }, [toast]);

  useEffect(() => {
    if (!isNew || initialised || loading) return;
    setValues((v) => ({ ...v, displayOrder: String(nextBadgeOrder(badges)) }));
    setInitialised(true);
  }, [isNew, initialised, loading, badges]);

  useEffect(() => {
    if (isNew || initialised || !existing) return;
    setValues({
      name: existing.name,
      description: existing.description,
      category: existing.category,
      rarity: existing.rarity,
      criteriaType: existing.criteriaType,
      criteriaThreshold: String(existing.criteriaThreshold || ''),
      criteriaQuestId: existing.criteriaQuestId ?? '',
      criteriaLocationId: existing.criteriaLocationId ?? '',
      criteriaMode: existing.criteriaMode ?? 'gps',
      criteriaCategory: existing.criteriaCategory ?? 'nature',
      timeWhen: existing.criteriaBeforeHour != null ? 'before' : 'after',
      hour: String(existing.criteriaBeforeHour ?? existing.criteriaAfterHour ?? 21),
      isStudentOnly: existing.isStudentOnly,
      isSecret: existing.isSecret,
      displayOrder: String(existing.displayOrder ?? badges.findIndex((b) => b.id === existing.id) + 1),
    });
    setMsValues({ name: text(existing.ms.name), description: text(existing.ms.description) });
    setInitialised(true);
  }, [isNew, initialised, existing, badges]);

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
    setErrors((e) => (e[field] || (field.startsWith('criteria') && e.criteria) ? { ...e, [field]: undefined, criteria: undefined } : e));
  };

  const setMs = (field) => (value) => {
    setMsValues((m) => ({ ...m, [field]: value }));
    setDirty(true);
  };
  const bmToDo = ['name', 'description'].filter((f) => text(values[f]) && !text(ms[f])).length;

  async function handleFile(file) {
    if (!file) return;
    setImageError('');
    setImageBusy(true);
    try {
      setImage(await prepareBadgeImage(file));
      setDirty(true);
      setErrors((e) => ({ ...e, image: undefined }));
    } catch (err) {
      setImageError(err.message);
    } finally {
      setImageBusy(false);
      if (fileRef.current) fileRef.current.value = '';
    }
  }

  const questIds = useMemo(() => new Set(lookups.quests.map((q) => q.id)), [lookups.quests]);
  const locationIds = useMemo(() => new Set(lookups.locations.map((l) => l.id)), [lookups.locations]);
  const sortedQuests = useMemo(() => [...lookups.quests].sort((a, b) => a.name.localeCompare(b.name)), [lookups.quests]);
  const sortedLocations = useMemo(() => [...lookups.locations].sort((a, b) => a.name.localeCompare(b.name)), [lookups.locations]);

  const criteria = criteriaOf(values.criteriaType);
  const fieldsPreview = { ...criteriaFields(values) };
  for (const k of Object.keys(fieldsPreview)) if (typeof fieldsPreview[k] === 'symbol') fieldsPreview[k] = null;
  const requirement = lookups.requirement({ ...fieldsPreview, criteriaThreshold: Number(values.criteriaThreshold) || 0 });

  const legacyIcon = !!existing && !existing.hasImage;
  const imageSrc =
    image === null ? null : image ? badgeImageSrc(image) : existingImage.image ? badgeImageSrc(existingImage.image) : null;
  const imageInfo = image ?? (image === null ? null : existingImage.image);
  const hasArt = image ? true : image === null ? false : !!existing?.hasImage;

  async function handleSave(mode) {
    const status = mode === 'save' ? existing?.status : mode;
    const publishing = mode === 'active' || (status === 'active' && !legacyIcon);
    const e = validate(values, {
      publishing,
      hasArt: hasArt || (legacyIcon && image !== null),
      questIds,
      locationIds,
      badgeCount: badges.filter((b) => b.id !== badgeId).length,
    });
    setErrors(e);
    if (Object.values(e).some(Boolean)) {
      setLang('en'); // the errors are on the English fields
      setSaveError('Please fix the highlighted fields.');
      return;
    }
    setSaving(mode);
    setSaveError('');
    const fields = {
      name: values.name.trim(),
      description: values.description.trim(),
      category: values.category,
      rarity: values.rarity,
      isStudentOnly: values.isStudentOnly,
      isSecret: values.isSecret,
      displayOrder: Number(values.displayOrder),
      ...criteriaFields(values),
    };
    try {
      const id = await saveBadge({
        id: isNew ? undefined : badgeId,
        fields,
        ms: cleanMs(ms),
        status: isNew && !status ? 'draft' : status,
        image,
        adminId: admin?.uid ?? null,
      });
      setDirty(false);
      const message = mode === 'active' ? 'Badge published' : mode === 'draft' ? 'Saved as draft' : 'Changes saved';
      navigate(`/badges/${id}`, { state: { toast: message } });
    } catch (err) {
      console.warn('[save badge]', err);
      setSaveError(
        err?.code === 'permission-denied'
          ? 'Firestore blocked this save. Check that the latest rules are published.'
          : 'The badge could not be saved. Please try again.',
      );
      setSaving(null);
    }
  }

  function handleCancel() {
    if (dirty && !window.confirm('Discard your unsaved changes?')) return;
    navigate(isNew ? '/badges' : `/badges/${badgeId}`);
  }

  if (!isNew && !existing) {
    return (
      <div className="panel module-placeholder">
        <h2>{loading ? 'Loading badge…' : 'Badge not found'}</h2>
        {!loading && (
          <Link to="/badges" className="panel-link">
            ← Back to badges
          </Link>
        )}
      </div>
    );
  }

  const status = existing?.status ?? 'draft';
  const showDraftPublish = isNew || status === 'draft';
  const previewBadge = { ...values, ms, icon: existing?.icon, status: isNew ? 'draft' : status, imageThumb: image === null ? null : image?.thumb ?? existing?.imageThumb };

  return (
    <div className="form-page">
      <div className="form-page-head">
        <button type="button" className="back-link" onClick={handleCancel}>
          ← Badges
        </button>
        <div className="form-page-title">
          <h2>{isNew ? 'Create Badge' : `Edit ${existing.name}`}</h2>
          {!isNew && <BadgeStatusChip status={status} />}
        </div>
        <LangSwitch lang={lang} onChange={setLang} missing={bmToDo} />
      </div>

      {!isNew && stats.earned > 0 && (
        <div className="history-note">
          <strong>
            {stats.earned.toLocaleString('en-MY')} {stats.earned === 1 ? 'player has' : 'players have'} earned this badge.
          </strong>
          <span>Changing the requirement doesn’t take the badge away from them. It only changes how others earn it.</span>
        </div>
      )}

      <div className="form-grid">
        <div className="form-side">
          <section className="panel form-card">
            <h3 className="form-card-title">Basics</h3>
            {bm ? (
              <>
                <label className="form-field">
                  <span>Badge name</span>
                  <BmRef text={values.name} />
                  <input value={ms.name} onChange={(e) => setMs('name')(e.target.value)} maxLength={50} placeholder="cth. Pengembara Kampus" />
                </label>
                <label className="form-field">
                  <span>
                    Description
                    <i className="counter">
                      {ms.description.trim().length}/{DESCRIPTION_MAX}
                    </i>
                  </span>
                  <BmRef text={values.description} />
                  <textarea
                    rows={2}
                    maxLength={DESCRIPTION_MAX}
                    value={ms.description}
                    onChange={(e) => setMs('description')(e.target.value)}
                    placeholder="Dipaparkan apabila pemain membuka lencana"
                  />
                </label>
              </>
            ) : (
              <>
            <label className="form-field">
              <span>
                Badge name <em>*</em>
              </span>
              <input value={values.name} onChange={(e) => set('name')(e.target.value)} maxLength={50} placeholder="e.g. Campus Wanderer" />
              {errors.name && <small className="field-error">{errors.name}</small>}
            </label>
            <label className="form-field">
              <span>
                Description <em>*</em>
                <i className="counter">
                  {values.description.trim().length}/{DESCRIPTION_MAX}
                </i>
              </span>
              <textarea
                rows={2}
                value={values.description}
                onChange={(e) => set('description')(e.target.value)}
                placeholder="Shown when players open the badge, e.g. For explorers who have seen every corner of UMS."
              />
              {errors.description && <small className="field-error">{errors.description}</small>}
            </label>
              </>
            )}
            <div className="form-row">
              <label className="form-field">
                <span>Category</span>
                <select className="select full" value={values.category} onChange={(e) => set('category')(e.target.value)}>
                  {BADGE_CATEGORIES.map((c) => (
                    <option key={c.key} value={c.key}>
                      {c.icon} {c.label}
                    </option>
                  ))}
                </select>
                <small className="form-hint inline">The tab it appears under in the app</small>
              </label>
              <div className="form-field">
                <span>Rarity</span>
                <div className="rarity-picker">
                  {RARITIES.map((r) => (
                    <button
                      key={r.key}
                      type="button"
                      className={values.rarity === r.key ? 'on' : ''}
                      style={{ '--rarity': r.color }}
                      onClick={() => set('rarity')(r.key)}
                    >
                      {r.label}
                    </button>
                  ))}
                </div>
              </div>
            </div>
          </section>

          <section className="panel form-card">
            <h3 className="form-card-title">Requirement</h3>
            <div className="criteria-tiles">
              {CRITERIA_TYPES.map((c) => (
                <button
                  key={c.key}
                  type="button"
                  className={`criteria-tile ${values.criteriaType === c.key ? 'on' : ''}`}
                  aria-pressed={values.criteriaType === c.key}
                  onClick={() => set('criteriaType')(c.key)}
                >
                  <span aria-hidden>{c.icon}</span>
                  {c.label}
                </button>
              ))}
            </div>

            <div className="form-row">
              {criteria.mode && (
                <div className="form-field">
                  <span>Quest type</span>
                  <select className="select full" value={values.criteriaMode} onChange={(e) => set('criteriaMode')(e.target.value)}>
                    {Object.entries(QUEST_MODE_LABEL).map(([key, label]) => (
                      <option key={key} value={key}>
                        {label}
                      </option>
                    ))}
                  </select>
                </div>
              )}
              {criteria.category && (
                <div className="form-field">
                  <span>Quest category</span>
                  <select className="select full" value={values.criteriaCategory} onChange={(e) => set('criteriaCategory')(e.target.value)}>
                    {QUEST_CATEGORIES.map((c) => (
                      <option key={c.key} value={c.key}>
                        {c.icon} {c.label}
                      </option>
                    ))}
                  </select>
                </div>
              )}
              {criteria.value && (
                <label className="form-field">
                  <span>
                    {criteria.value} <em>*</em>
                  </span>
                  <input
                    inputMode="numeric"
                    value={values.criteriaThreshold}
                    onChange={(e) => set('criteriaThreshold')(e.target.value.replace(/\D/g, ''))}
                  />
                  {errors.criteriaThreshold && <small className="field-error">{errors.criteriaThreshold}</small>}
                </label>
              )}
            </div>
            {criteria.hint && <p className="form-hint">{criteria.hint}</p>}

            {criteria.quest && (
              <label className="form-field">
                <span>
                  Quest <em>*</em>
                </span>
                <select className="select full" value={values.criteriaQuestId} onChange={(e) => set('criteriaQuestId')(e.target.value)}>
                  <option value="">Choose a quest</option>
                  {values.criteriaQuestId && !questIds.has(values.criteriaQuestId) && (
                    <option value={values.criteriaQuestId}>Removed quest ({values.criteriaQuestId})</option>
                  )}
                  {sortedQuests.map((q) => (
                    <option key={q.id} value={q.id}>
                      {q.name}
                      {q.status !== 'active' ? ` (${q.status === 'draft' ? 'draft' : 'inactive'})` : ''}
                    </option>
                  ))}
                </select>
              </label>
            )}

            {criteria.location && (
              <label className="form-field">
                <span>
                  Location <em>*</em>
                </span>
                <select className="select full" value={values.criteriaLocationId} onChange={(e) => set('criteriaLocationId')(e.target.value)}>
                  <option value="">Choose a location</option>
                  {sortedLocations.map((l) => (
                    <option key={l.id} value={l.id}>
                      {l.name}
                    </option>
                  ))}
                </select>
                <small className="form-hint inline">Earned by completing any quest there (or visiting it as a checkpoint).</small>
              </label>
            )}

            {criteria.hour && (
              <div className="form-row">
                <div className="form-field">
                  <span>When</span>
                  <div className="segmented full">
                    <button type="button" className={values.timeWhen === 'before' ? 'on' : ''} onClick={() => set('timeWhen')('before')}>
                      Before
                    </button>
                    <button type="button" className={values.timeWhen === 'after' ? 'on' : ''} onClick={() => set('timeWhen')('after')}>
                      After
                    </button>
                  </div>
                </div>
                <label className="form-field">
                  <span>Time</span>
                  <select className="select full" value={values.hour} onChange={(e) => set('hour')(e.target.value)}>
                    {Array.from({ length: 24 }, (_, h) => (
                      <option key={h} value={String(h)}>
                        {hourText(h)}
                      </option>
                    ))}
                  </select>
                </label>
              </div>
            )}

            {criteria.award && (
              <small className="form-hint inline">
                Not earned by playing. Given to the top players when a seasonal leaderboard ends: choose this badge as the
                prize in Leaderboard → Seasonal.
              </small>
            )}
            {errors.criteria && <small className="field-error">{errors.criteria}</small>}
            <p className="requirement-preview">
              <span>Players see</span>
              <strong>{requirement || '—'}</strong>
            </p>
          </section>
        </div>

        <div className="form-side">
          <section className="panel form-card">
            <h3 className="form-card-title">Badge image</h3>
            <input ref={fileRef} type="file" accept="image/png,image/webp,image/gif" hidden onChange={(e) => handleFile(e.target.files?.[0])} />
            {imageSrc || (legacyIcon && image === undefined) ? (
              <div className="badge-upload">
                <div className="badge-stage" style={{ '--rarity': RARITIES.find((r) => r.key === values.rarity)?.color }}>
                  <BadgeArt badge={previewBadge} src={imageSrc} size={150} />
                  <BadgeArt badge={previewBadge} src={imageSrc} size={64} />
                  <BadgeArt badge={previewBadge} src={imageSrc} size={64} locked />
                </div>
                {imageInfo ? (
                  <p className="badge-file-info">
                    {imageInfo.animated ? '✨ Animated' : 'Still'} {(imageInfo.mime ?? 'image/png').replace('image/', '').toUpperCase()}
                    {imageInfo.kb ? ` · ${imageInfo.kb} KB` : ''}
                    {imageInfo.width ? ` · ${imageInfo.width}×${imageInfo.height}px` : ''}
                  </p>
                ) : (
                  <p className="badge-file-info">Using the app’s original icon. Upload artwork to replace it.</p>
                )}
                {image && image.square === false && (
                  <p className="field-error">This image isn’t square, so it will be shown with space around it. A square image looks best.</p>
                )}
                <div className="cover-actions">
                  <button type="button" className="btn btn-ghost" onClick={() => fileRef.current?.click()} disabled={imageBusy}>
                    {imageSrc ? 'Replace' : 'Upload artwork'}
                  </button>
                  {imageSrc && (
                    <button type="button" className="btn btn-ghost-danger" onClick={() => { setImage(null); setDirty(true); }} disabled={imageBusy}>
                      Remove
                    </button>
                  )}
                </div>
              </div>
            ) : (
              <button
                type="button"
                className={`dropzone ${imageBusy ? 'busy' : ''}`}
                onClick={() => fileRef.current?.click()}
                onDragOver={(e) => e.preventDefault()}
                onDrop={(e) => {
                  e.preventDefault();
                  handleFile(e.dataTransfer.files?.[0]);
                }}
                disabled={imageBusy}
              >
                <span className="dropzone-icon">🏅</span>
                <strong>{imageBusy ? 'Checking the file…' : 'Upload the badge'}</strong>
                <span>Square PNG, WebP or GIF · animated WebP/GIF up to 600 KB</span>
              </button>
            )}
            {imageError && <small className="field-error">{imageError}</small>}
            {errors.image && <small className="field-error">{errors.image}</small>}
          </section>

          <section className="panel form-card">
            <h3 className="form-card-title">Availability</h3>
            <div className="form-field">
              <span>Eligible users</span>
              <div className="segmented full">
                <button type="button" className={!values.isStudentOnly ? 'on' : ''} onClick={() => set('isStudentOnly')(false)}>
                  All users
                </button>
                <button type="button" className={values.isStudentOnly ? 'on' : ''} onClick={() => set('isStudentOnly')(true)}>
                  Students only
                </button>
              </div>
            </div>
            <label className="toggle-field">
              <input type="checkbox" checked={values.isSecret} onChange={(e) => set('isSecret')(e.target.checked)} />
              <span>
                <strong>Secret badge</strong>
                <small>Shown as “???” with no hint until a player earns it</small>
              </span>
            </label>
            <label className="form-field narrow">
              <span>Display order</span>
              <input inputMode="numeric" value={values.displayOrder} onChange={(e) => set('displayOrder')(e.target.value.replace(/\D/g, ''))} />
              {errors.displayOrder ? (
                <small className="field-error">{errors.displayOrder}</small>
              ) : (
                <small className="form-hint inline">Lower numbers come first</small>
              )}
            </label>
          </section>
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
            <button type="button" className="btn btn-ghost" onClick={() => handleSave('draft')} disabled={!!saving || imageBusy}>
              {saving === 'draft' ? 'Saving…' : 'Save as draft'}
            </button>
            <button type="button" className="btn btn-primary" onClick={() => handleSave('active')} disabled={!!saving || imageBusy}>
              {saving === 'active' ? 'Publishing…' : 'Publish'}
            </button>
          </>
        ) : (
          <button type="button" className="btn btn-primary" onClick={() => handleSave('save')} disabled={!!saving || imageBusy}>
            {saving ? 'Saving…' : 'Save changes'}
          </button>
        )}
      </div>

      {previewOpen && (
        <BadgePreview badge={previewBadge} src={imageSrc} requirement={requirement} onClose={() => setPreviewOpen(false)} />
      )}
      {toast && <div className="toast page-toast" role="status">{toast}</div>}
    </div>
  );
}
