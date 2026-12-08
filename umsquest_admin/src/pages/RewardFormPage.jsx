import { useEffect, useMemo, useRef, useState } from 'react';
import { Link, useLocation, useNavigate, useParams } from 'react-router-dom';
import { useAuth } from '../auth/AuthContext';
import RewardPreview from '../components/RewardPreview';
import { BmRef, LangSwitch } from '../components/LangBits';
import { cleanMs, text } from '../data/translations';
import { CertificateCanvas, FramedAvatar, RewardStatusChip, ThemeMock, certificateDate } from '../components/RewardBits';
import { QuestStatusChip, QuestThumb } from '../components/QuestBits';
import { useQuestsLive } from '../data/questsData';
import { nextDisplayOrder, saveReward } from '../data/rewardActions';
import {
  ALBUM_CAPACITY,
  CERT_FONTS,
  DEFAULT_CONFIG,
  EMPTY_CLAIM_STATS,
  REWARD_TYPES,
  THEME_PRESETS,
  assetSrc,
  configFor,
  contrastWithWhite,
  isHex,
  rewardTypeOf,
  setupIssue,
  useRewardAsset,
  useRewardClaims,
  useRewardImage,
  useRewardsLive,
} from '../data/rewardsData';
import { compressCoverImage, compressFrameImage, compressTemplateImage } from '../utils/image';

const DESCRIPTION_MAX = 200;
const isInt = (v, min, max) => /^\d+$/.test(String(v)) && Number(v) >= min && Number(v) <= max;

const freshConfigs = () => Object.fromEntries(REWARD_TYPES.map((t) => [t.key, { ...DEFAULT_CONFIG[t.key] }]));

const EMPTY = {
  name: '',
  rewardType: 'certificate',
  description: '',
  pointsCost: '',
  isStudentOnly: false,
  displayOrder: '',
  configs: freshConfigs(),
};

function validate(v, { publishing, hasAsset, questIdsAvailable }) {
  const e = {};
  if (!v.name.trim()) e.name = 'Give the reward a name.';
  if (!v.description.trim()) e.description = 'Explain what the player receives.';
  else if (v.description.trim().length > DESCRIPTION_MAX) e.description = `Keep it under ${DESCRIPTION_MAX} characters.`;
  if (!isInt(v.pointsCost, 1, 100000)) e.pointsCost = 'Between 1 and 100,000 points.';
  if (!isInt(v.displayOrder, 1, 999)) e.displayOrder = 'A number from 1 to 999.';

  const c = v.configs[v.rewardType];
  if (v.rewardType === 'memory_album' && !isInt(c.capacity, ALBUM_CAPACITY.min, ALBUM_CAPACITY.max)) {
    e.setup = `The album can hold ${ALBUM_CAPACITY.min} to ${ALBUM_CAPACITY.max} photos.`;
  }
  if (v.rewardType === 'app_theme' && ![c.primary, c.headerStart, c.headerEnd].every(isHex)) {
    e.setup = 'Use colours like #127c58.';
  }
  if (publishing && !e.setup) {
    const issue = setupIssue({
      rewardType: v.rewardType,
      hasAsset,
      config: { ...c, capacity: Number(c.capacity), questIds: (c.questIds ?? []).filter((id) => questIdsAvailable.has(id)) },
    });
    if (issue) e.setup = `${issue} It’s needed before players can claim this reward.`;
  }
  return e;
}

function Dropzone({ busy, icon, title, hint, onFile }) {
  return (
    <button
      type="button"
      className={`dropzone ${busy ? 'busy' : ''}`}
      onClick={(e) => e.currentTarget.nextElementSibling?.click()}
      onDragOver={(e) => e.preventDefault()}
      onDrop={(e) => {
        e.preventDefault();
        onFile(e.dataTransfer.files?.[0]);
      }}
      disabled={busy}
    >
      <span className="dropzone-icon">{icon}</span>
      <strong>{busy ? 'Processing…' : title}</strong>
      <span>{hint}</span>
    </button>
  );
}

function ColorField({ label, value, onChange }) {
  const [text, setText] = useState(value);
  useEffect(() => setText(value), [value]);
  return (
    <label className="form-field color-field">
      <span>{label}</span>
      <span className="color-input">
        <input type="color" value={isHex(value) ? value : '#000000'} onChange={(e) => onChange(e.target.value)} />
        <input
          value={text}
          maxLength={7}
          onChange={(e) => {
            const t = e.target.value.trim();
            setText(t);
            if (isHex(t)) onChange(t.toLowerCase());
          }}
          onBlur={() => setText(value)}
        />
      </span>
    </label>
  );
}

function QuestPicker({ quests, rewards, rewardId, value, onChange }) {
  const [term, setTerm] = useState('');
  const rewardName = useMemo(() => Object.fromEntries(rewards.map((r) => [r.id, r.name])), [rewards]);
  const list = useMemo(() => {
    const t = term.trim().toLowerCase();
    return [...quests]
      .filter((q) => !t || q.name.toLowerCase().includes(t))
      .sort((a, b) => Number(value.includes(b.id)) - Number(value.includes(a.id)) || a.name.localeCompare(b.name));
  }, [quests, term, value]);

  const toggle = (id) => onChange(value.includes(id) ? value.filter((x) => x !== id) : [...value, id]);

  return (
    <div className="quest-picker">
      <label className="search-box">
        <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" aria-hidden>
          <circle cx="11" cy="11" r="7" />
          <path d="m20 20-3.5-3.5" />
        </svg>
        <input type="search" placeholder="Search quests" value={term} onChange={(e) => setTerm(e.target.value)} />
      </label>
      {quests.length === 0 ? (
        <p className="empty small">
          No quests yet. <Link to="/quests/new">Create one in Quest Management</Link>.
        </p>
      ) : (
        <ul className="quest-pick-list">
          {list.map((q) => {
            const lockedBy = q.requiresRewardId && q.requiresRewardId !== rewardId ? q.requiresRewardId : null;
            const checked = value.includes(q.id);
            return (
              <li key={q.id}>
                <label className={`quest-pick ${checked ? 'on' : ''} ${lockedBy ? 'disabled' : ''}`}>
                  <input type="checkbox" checked={checked} disabled={!!lockedBy} onChange={() => toggle(q.id)} />
                  <QuestThumb quest={q} size={40} />
                  <span className="quest-pick-body">
                    <strong>{q.name}</strong>
                    <small>{lockedBy ? `Already unlocked by ${rewardName[lockedBy] ?? 'another reward'}` : `${q.points} points`}</small>
                  </span>
                  <QuestStatusChip status={q.status} />
                </label>
              </li>
            );
          })}
        </ul>
      )}
    </div>
  );
}

export default function RewardFormPage() {
  const { rewardId } = useParams();
  const isNew = !rewardId;
  const navigate = useNavigate();
  const routerLocation = useLocation();
  const { user: admin } = useAuth();
  const { rewards, loading } = useRewardsLive();
  const claims = useRewardClaims(rewards);
  const { quests, loading: questsLoading } = useQuestsLive();

  const existing = isNew ? null : rewards.find((r) => r.id === rewardId);
  const existingImage = useRewardImage(existing?.id, existing?.hasImage);
  const existingAsset = useRewardAsset(existing?.id, existing?.hasAsset);
  const stats = (rewardId && claims.byReward[rewardId]) || EMPTY_CLAIM_STATS;

  const [values, setValues] = useState(EMPTY);
  const [initialised, setInitialised] = useState(false);
  const [image, setImage] = useState(undefined); // undefined unchanged · null removed · new
  const [asset, setAsset] = useState(undefined);
  const [busy, setBusy] = useState(null); // 'image' | 'asset'
  const [fileError, setFileError] = useState({});
  const [errors, setErrors] = useState({});
  const [saving, setSaving] = useState(null);
  const [saveError, setSaveError] = useState('');
  const [previewOpen, setPreviewOpen] = useState(false);
  const [dirty, setDirty] = useState(false);
  const [certField, setCertField] = useState('name');
  const [lang, setLang] = useState('en');
  const [ms, setMsValues] = useState({ name: '', description: '' }); // Bahasa Melayu
  const bm = lang === 'ms';
  const [toast, setToast] = useState(routerLocation.state?.toast ?? '');
  const imageRef = useRef(null);
  const assetRef = useRef(null);

  useEffect(() => {
    if (!toast) return undefined;
    const t = setTimeout(() => setToast(''), 2600);
    return () => clearTimeout(t);
  }, [toast]);

  useEffect(() => {
    if (!isNew || initialised || loading) return;
    setValues((v) => ({ ...v, displayOrder: String(nextDisplayOrder(rewards)) }));
    setInitialised(true);
  }, [isNew, initialised, loading, rewards]);

  useEffect(() => {
    if (isNew || initialised || !existing) return;
    const configs = freshConfigs();
    configs[existing.rewardType] = { ...configFor(existing.rewardType, existing.config) };
    if (existing.rewardType === 'challenge_access') configs.challenge_access.questIds = [...(existing.config.questIds ?? [])];
    setValues({
      name: existing.name,
      rewardType: existing.rewardType,
      description: existing.description,
      pointsCost: String(existing.pointsCost || ''),
      isStudentOnly: existing.isStudentOnly,
      displayOrder: String(existing.displayOrder ?? rewards.findIndex((r) => r.id === existing.id) + 1),
      configs,
    });
    setMsValues({ name: text(existing.ms.name), description: text(existing.ms.description) });
    setInitialised(true);
  }, [isNew, initialised, existing, rewards]);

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
    setErrors((e) => (e[field] ? { ...e, [field]: undefined } : e));
  };
  const setMs = (field) => (value) => {
    setMsValues((m) => ({ ...m, [field]: value }));
    setDirty(true);
  };
  const bmToDo = ['name', 'description'].filter((f) => text(values[f]) && !text(ms[f])).length;
  const setConfig = (patch) => {
    setValues((v) => ({ ...v, configs: { ...v.configs, [v.rewardType]: { ...v.configs[v.rewardType], ...patch } } }));
    setDirty(true);
    setErrors((e) => (e.setup ? { ...e, setup: undefined } : e));
  };

  const typeLocked = !isNew && stats.claims > 0;

  function chooseType(key) {
    if (typeLocked || key === values.rewardType) return;
    setValues((v) => ({ ...v, rewardType: key }));
    // A certificate design isn't a frame (and the other way round).
    setAsset(key === existing?.rewardType ? undefined : existing?.hasAsset ? null : undefined);
    setFileError({});
    setDirty(true);
    setErrors({});
  }

  async function handleFile(kind, file) {
    if (!file) return;
    setFileError((f) => ({ ...f, [kind]: '' }));
    setBusy(kind);
    try {
      if (kind === 'image') {
        setImage(await compressCoverImage(file));
      } else {
        const result =
          values.rewardType === 'profile_frame' ? await compressFrameImage(file) : await compressTemplateImage(file);
        setAsset(result);
        setErrors((e) => ({ ...e, setup: undefined }));
      }
      setDirty(true);
    } catch (err) {
      setFileError((f) => ({ ...f, [kind]: err.message }));
    } finally {
      setBusy(null);
      if (imageRef.current) imageRef.current.value = '';
      if (assetRef.current) assetRef.current.value = '';
    }
  }

  const questIdsAvailable = useMemo(() => new Set(quests.map((q) => q.id)), [quests]);
  const config = values.configs[values.rewardType];
  const type = rewardTypeOf(values.rewardType);
  const usesAsset = values.rewardType === 'certificate' || values.rewardType === 'profile_frame';
  const hasAsset = asset ? true : asset === null ? false : !!existing?.hasAsset && existing.rewardType === values.rewardType;
  const assetInfo = asset ?? (asset === null ? null : existingAsset.asset);
  const assetUrl = assetInfo ? assetSrc(assetInfo.image, assetInfo.mime) : null;
  const imageUrl =
    image === null ? null : image ? assetSrc(image.full, 'image/jpeg') : existingImage.image ? assetSrc(existingImage.image, 'image/jpeg') : existing?.imageThumb ? assetSrc(existing.imageThumb, 'image/jpeg') : null;
  const thumbUrl = imageUrl ?? (usesAsset && hasAsset ? assetUrl ?? (existing ? assetSrc(existing.assetThumb, existing.assetMime) : null) : null);

  async function handleSave(mode) {
    const status = mode === 'save' ? existing?.status : mode;
    // Publishing needs the setup finished. A reward that was already
    // available before it had a setup (from the old app) can still be saved.
    const publishing = mode === 'active' || (status === 'active' && !!existing && !setupIssue(existing));
    const e = validate(values, { publishing, hasAsset, questIdsAvailable });
    setErrors(e);
    if (Object.values(e).some(Boolean)) {
      setLang('en'); // the errors are on the English fields
      setSaveError('Please fix the highlighted fields.');
      return;
    }
    setSaving(mode);
    setSaveError('');

    const c = { ...config };
    if (values.rewardType === 'memory_album') c.capacity = Number(c.capacity);
    if (values.rewardType === 'challenge_access') c.questIds = c.questIds.filter((id) => questIdsAvailable.has(id));
    const fields = {
      name: values.name.trim(),
      description: values.description.trim(),
      rewardType: values.rewardType,
      pointsCost: Number(values.pointsCost),
      isStudentOnly: values.isStudentOnly,
      displayOrder: Number(values.displayOrder),
      config: c,
    };
    const previousQuestIds =
      existing?.rewardType === 'challenge_access' ? (existing.config.questIds ?? []).filter((id) => questIdsAvailable.has(id)) : [];

    try {
      const id = await saveReward({
        id: isNew ? undefined : rewardId,
        fields,
        ms: cleanMs(ms),
        status: isNew && !status ? 'draft' : status,
        image,
        asset: usesAsset ? asset : existing?.hasAsset ? null : undefined,
        previousQuestIds,
        adminId: admin?.uid ?? null,
      });
      setDirty(false);
      const message = mode === 'active' ? 'Reward published' : mode === 'draft' ? 'Saved as draft' : 'Changes saved';
      navigate(`/rewards/${id}`, { state: { toast: message } });
    } catch (err) {
      console.warn('[save reward]', err);
      setSaveError(
        err?.code === 'permission-denied'
          ? 'Firestore blocked this save. Check that the latest rules are published.'
          : 'The reward could not be saved. Please try again.',
      );
      setSaving(null);
    }
  }

  function handleCancel() {
    if (dirty && !window.confirm('Discard your unsaved changes?')) return;
    navigate(isNew ? '/rewards' : `/rewards/${rewardId}`);
  }

  if (!isNew && !existing) {
    return (
      <div className="panel module-placeholder">
        <h2>{loading ? 'Loading reward…' : 'Reward not found'}</h2>
        {!loading && (
          <Link to="/rewards" className="panel-link">
            ← Back to rewards
          </Link>
        )}
      </div>
    );
  }

  const status = existing?.status ?? 'draft';
  const showDraftPublish = isNew || status === 'draft';
  const contrast = values.rewardType === 'app_theme' ? contrastWithWhite(config.primary) : 0;
  const previewReward = {
    ...values,
    pointsCost: Number(values.pointsCost) || 0,
    config: { ...config, capacity: Number(config.capacity) || 0 },
    status: isNew ? 'draft' : status,
    ms,
  };
  const unlockedForPreview =
    values.rewardType === 'challenge_access' ? quests.filter((q) => config.questIds.includes(q.id)) : [];

  return (
    <div className="form-page">
      <div className="form-page-head">
        <button type="button" className="back-link" onClick={handleCancel}>
          ← Rewards
        </button>
        <div className="form-page-title">
          <h2>{isNew ? 'Add Reward' : `Edit ${existing.name}`}</h2>
          {!isNew && <RewardStatusChip status={status} />}
        </div>
        <LangSwitch lang={lang} onChange={setLang} missing={bmToDo} />
      </div>

      {!isNew && stats.claims > 0 && (
        <div className="history-note">
          <strong>
            {stats.claims.toLocaleString('en-MY')} {stats.claims === 1 ? 'player has' : 'players have'} claimed this reward.
          </strong>
          <span>A new cost applies to new claims only. Players who claimed it keep it, and their points stay the same.</span>
        </div>
      )}

      <div className="form-grid">
        <div className="form-side">
          <section className="panel form-card">
            <h3 className="form-card-title">Basics</h3>
            {bm ? (
              <label className="form-field">
                <span>Reward name</span>
                <BmRef text={values.name} />
                <input value={ms.name} onChange={(e) => setMs('name')(e.target.value)} maxLength={60} placeholder="cth. Bingkai Peneroka Eko" />
              </label>
            ) : (
              <label className="form-field">
                <span>
                  Reward name <em>*</em>
                </span>
                <input value={values.name} onChange={(e) => set('name')(e.target.value)} maxLength={60} placeholder="e.g. Eco Explorer Frame" />
                {errors.name && <small className="field-error">{errors.name}</small>}
              </label>
            )}

            <div className="form-field">
              <span>
                Reward type <em>*</em>
              </span>
              <div className="type-tiles five">
                {REWARD_TYPES.map((t) => (
                  <button
                    key={t.key}
                    type="button"
                    className={`type-tile ${values.rewardType === t.key ? 'on' : ''}`}
                    aria-pressed={values.rewardType === t.key}
                    onClick={() => chooseType(t.key)}
                    disabled={typeLocked && values.rewardType !== t.key}
                  >
                    <span className="type-icon">{t.icon}</span>
                    <strong>{t.label}</strong>
                    <small>{t.blurb}</small>
                  </button>
                ))}
              </div>
              {typeLocked ? (
                <small className="form-hint inline">The type can’t change once players have claimed it.</small>
              ) : (
                <small className="form-hint inline">Players: {type.action}</small>
              )}
            </div>

            {bm ? (
              <label className="form-field">
                <span>
                  Description
                  <i className="counter">
                    {ms.description.trim().length}/{DESCRIPTION_MAX}
                  </i>
                </span>
                <BmRef text={values.description} />
                <textarea
                  rows={3}
                  maxLength={DESCRIPTION_MAX}
                  value={ms.description}
                  onChange={(e) => setMs('description')(e.target.value)}
                  placeholder="Apa yang pemain terima, dipaparkan dalam katalog ganjaran"
                />
              </label>
            ) : (
            <label className="form-field">
              <span>
                Description <em>*</em>
                <i className="counter">
                  {values.description.trim().length}/{DESCRIPTION_MAX}
                </i>
              </span>
              <textarea
                rows={3}
                value={values.description}
                onChange={(e) => set('description')(e.target.value)}
                placeholder="What the player receives, shown in the reward catalogue"
              />
              {errors.description && <small className="field-error">{errors.description}</small>}
            </label>
            )}
          </section>

          <section className="panel form-card">
            <h3 className="form-card-title">
              {values.rewardType === 'certificate'
                ? 'Certificate design'
                : values.rewardType === 'profile_frame'
                  ? 'Frame'
                  : values.rewardType === 'challenge_access'
                    ? 'Unlocked quests'
                    : values.rewardType === 'memory_album'
                      ? 'Album'
                      : 'Theme colours'}
            </h3>

            {usesAsset && (
              <input
                ref={assetRef}
                type="file"
                accept={values.rewardType === 'profile_frame' ? 'image/png,image/webp' : 'image/jpeg,image/png,image/webp'}
                hidden
                onChange={(e) => handleFile('asset', e.target.files?.[0])}
              />
            )}

            {values.rewardType === 'certificate' &&
              (hasAsset ? (
                <>
                  <CertificateCanvas
                    src={assetUrl ?? (existing ? assetSrc(existing.assetThumb, existing.assetMime) : null)}
                    width={assetInfo?.width}
                    height={assetInfo?.height}
                    config={config}
                    name="Nur Aisyah binti Ahmad"
                    date={certificateDate()}
                    selected={certField}
                    onSelect={setCertField}
                    onMove={(field, x, y) => setConfig({ [`${field}X`]: x, [`${field}Y`]: y })}
                  />
                  <p className="form-hint inline">
                    Drag the sample name{config.showDate ? ' and date' : ''} to where they belong. Each player sees their own name.
                  </p>
                  <div className="cert-controls">
                    <div className="segmented">
                      <button type="button" className={certField === 'name' ? 'on' : ''} onClick={() => setCertField('name')}>
                        Name
                      </button>
                      {config.showDate && (
                        <button type="button" className={certField === 'date' ? 'on' : ''} onClick={() => setCertField('date')}>
                          Date
                        </button>
                      )}
                    </div>
                    <label className="range-field">
                      <span>Size</span>
                      <input
                        type="range"
                        min={certField === 'name' ? 0.02 : 0.01}
                        max={certField === 'name' ? 0.1 : 0.05}
                        step={0.001}
                        value={certField === 'name' ? config.nameSize : config.dateSize}
                        onChange={(e) => setConfig({ [`${certField}Size`]: Number(e.target.value) })}
                      />
                    </label>
                    <label className="color-chip">
                      <span>Colour</span>
                      <input
                        type="color"
                        value={certField === 'name' ? config.nameColor : config.dateColor}
                        onChange={(e) => setConfig({ [`${certField}Color`]: e.target.value })}
                      />
                    </label>
                  </div>
                  <div className="cert-controls">
                    <div className="segmented">
                      {CERT_FONTS.map((f) => (
                        <button key={f.key} type="button" className={config.nameFont === f.key ? 'on' : ''} onClick={() => setConfig({ nameFont: f.key })}>
                          <span style={{ fontFamily: f.css }}>{f.label}</span>
                        </button>
                      ))}
                    </div>
                    <label className="check-inline">
                      <input type="checkbox" checked={config.nameBold} onChange={(e) => setConfig({ nameBold: e.target.checked })} />
                      Bold name
                    </label>
                    <label className="check-inline">
                      <input
                        type="checkbox"
                        checked={config.showDate}
                        onChange={(e) => {
                          setConfig({ showDate: e.target.checked });
                          if (!e.target.checked) setCertField('name');
                        }}
                      />
                      Show claim date
                    </label>
                  </div>
                  <div className="cover-actions">
                    <button type="button" className="btn btn-ghost" onClick={() => assetRef.current?.click()} disabled={!!busy}>
                      Replace design
                    </button>
                    <button type="button" className="btn btn-ghost-danger" onClick={() => { setAsset(null); setDirty(true); }} disabled={!!busy}>
                      Remove
                    </button>
                  </div>
                </>
              ) : (
                <>
                  <Dropzone
                    busy={busy === 'asset'}
                    icon="📜"
                    title="Upload the certificate design"
                    hint="JPG or PNG, landscape, at least 1200px wide · leave the name area blank"
                    onFile={(f) => handleFile('asset', f)}
                  />
                  <input type="file" hidden accept="image/jpeg,image/png,image/webp" onChange={(e) => handleFile('asset', e.target.files?.[0])} />
                </>
              ))}

            {values.rewardType === 'profile_frame' &&
              (hasAsset ? (
                <>
                  <div className="frame-preview">
                    <FramedAvatar frameSrc={assetUrl ?? (existing ? assetSrc(existing.assetThumb, existing.assetMime) : null)} photoScale={config.photoScale} size={180} />
                    <div className="frame-small">
                      <FramedAvatar frameSrc={assetUrl ?? (existing ? assetSrc(existing.assetThumb, existing.assetMime) : null)} photoScale={config.photoScale} size={56} />
                      <small>Leaderboard size</small>
                    </div>
                  </div>
                  {asset && asset.transparentCentre === false && (
                    <p className="field-error">The middle of this image isn’t transparent, so it would cover the player’s photo.</p>
                  )}
                  <label className="range-field wide">
                    <span>Photo size inside the frame · {Math.round(config.photoScale * 100)}%</span>
                    <input
                      type="range"
                      min={0.5}
                      max={1}
                      step={0.01}
                      value={config.photoScale}
                      onChange={(e) => setConfig({ photoScale: Number(e.target.value) })}
                    />
                  </label>
                  <div className="cover-actions">
                    <button type="button" className="btn btn-ghost" onClick={() => assetRef.current?.click()} disabled={!!busy}>
                      Replace frame
                    </button>
                    <button type="button" className="btn btn-ghost-danger" onClick={() => { setAsset(null); setDirty(true); }} disabled={!!busy}>
                      Remove
                    </button>
                  </div>
                </>
              ) : (
                <>
                  <Dropzone
                    busy={busy === 'asset'}
                    icon="🖼️"
                    title="Upload the frame"
                    hint="Square PNG with a transparent middle · 512 × 512px or larger"
                    onFile={(f) => handleFile('asset', f)}
                  />
                  <input type="file" hidden accept="image/png,image/webp" onChange={(e) => handleFile('asset', e.target.files?.[0])} />
                </>
              ))}

            {values.rewardType === 'challenge_access' && (
              <>
                <p className="form-hint inline">
                  Players see these quests as locked until they claim this reward. {config.questIds.length} selected.
                </p>
                {questsLoading ? (
                  <p className="empty small">Loading quests…</p>
                ) : (
                  <QuestPicker
                    quests={quests}
                    rewards={rewards}
                    rewardId={rewardId}
                    value={config.questIds}
                    onChange={(questIds) => setConfig({ questIds })}
                  />
                )}
              </>
            )}

            {values.rewardType === 'memory_album' && (
              <>
                <label className="form-field narrow">
                  <span>Photos the album holds</span>
                  <span className="input-suffix">
                    <input
                      inputMode="numeric"
                      value={config.capacity}
                      onChange={(e) => setConfig({ capacity: e.target.value.replace(/\D/g, '') })}
                    />
                    <i>photos</i>
                  </span>
                </label>
                <p className="form-hint inline">
                  Players can save the photos they take in photo challenges, with the quest and date, and look back at them later.
                </p>
              </>
            )}

            {values.rewardType === 'app_theme' && (
              <div className="theme-editor">
                <div className="theme-controls">
                  <div className="form-field">
                    <span>Start from</span>
                    <div className="preset-row">
                      {THEME_PRESETS.map((p) => (
                        <button
                          key={p.name}
                          type="button"
                          className="preset"
                          title={p.name}
                          onClick={() => setConfig({ primary: p.primary, headerStart: p.headerStart, headerEnd: p.headerEnd })}
                        >
                          <i style={{ background: `linear-gradient(135deg, ${p.headerStart}, ${p.headerEnd})` }} />
                          {p.name}
                        </button>
                      ))}
                    </div>
                  </div>
                  <ColorField label="Buttons & highlights" value={config.primary} onChange={(primary) => setConfig({ primary })} />
                  <ColorField label="Header (top)" value={config.headerStart} onChange={(headerStart) => setConfig({ headerStart })} />
                  <ColorField label="Header (bottom)" value={config.headerEnd} onChange={(headerEnd) => setConfig({ headerEnd })} />
                  {contrast > 0 && contrast < 3 && (
                    <p className="field-error">White text is hard to read on this button colour. Try a darker shade.</p>
                  )}
                </div>
                <ThemeMock theme={config} />
              </div>
            )}

            {fileError.asset && <small className="field-error">{fileError.asset}</small>}
            {errors.setup && <small className="field-error">{errors.setup}</small>}
          </section>
        </div>

        <div className="form-side">
          <section className="panel form-card">
            <h3 className="form-card-title">Cost & availability</h3>
            <div className="form-row">
              <label className="form-field">
                <span>
                  Point cost <em>*</em>
                </span>
                <span className="input-suffix">
                  <input
                    inputMode="numeric"
                    value={values.pointsCost}
                    onChange={(e) => set('pointsCost')(e.target.value.replace(/\D/g, ''))}
                    placeholder="500"
                  />
                  <i>pts</i>
                </span>
                {errors.pointsCost && <small className="field-error">{errors.pointsCost}</small>}
              </label>
              <label className="form-field">
                <span>Display order</span>
                <input
                  inputMode="numeric"
                  value={values.displayOrder}
                  onChange={(e) => set('displayOrder')(e.target.value.replace(/\D/g, ''))}
                />
                {errors.displayOrder ? (
                  <small className="field-error">{errors.displayOrder}</small>
                ) : (
                  <small className="form-hint inline">Lower numbers come first</small>
                )}
              </label>
            </div>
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
              <small className="form-hint inline">
                {values.isStudentOnly
                  ? 'Only student accounts see and claim it. They pay from the same points balance.'
                  : 'Every player can see and claim it.'}
              </small>
            </div>
          </section>

          <section className="panel form-card">
            <h3 className="form-card-title">Reward image</h3>
            <input ref={imageRef} type="file" accept="image/jpeg,image/png,image/webp" hidden onChange={(e) => handleFile('image', e.target.files?.[0])} />
            {imageUrl ? (
              <div className="cover-preview square">
                <img src={imageUrl} alt="" />
                <div className="cover-actions">
                  <button type="button" className="btn btn-ghost" onClick={() => imageRef.current?.click()} disabled={!!busy}>
                    Replace
                  </button>
                  <button type="button" className="btn btn-ghost-danger" onClick={() => { setImage(null); setDirty(true); }} disabled={!!busy}>
                    Remove
                  </button>
                </div>
              </div>
            ) : (
              <>
                <Dropzone
                  busy={busy === 'image'}
                  icon="🎁"
                  title="Upload a thumbnail"
                  hint={
                    usesAsset
                      ? `Optional · without one, the ${values.rewardType === 'certificate' ? 'certificate design' : 'frame'} is shown`
                      : 'JPG, PNG or WebP · square works best'
                  }
                  onFile={(f) => handleFile('image', f)}
                />
                <input type="file" hidden accept="image/jpeg,image/png,image/webp" onChange={(e) => handleFile('image', e.target.files?.[0])} />
              </>
            )}
            {fileError.image && <small className="field-error">{fileError.image}</small>}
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
            <button type="button" className="btn btn-ghost" onClick={() => handleSave('draft')} disabled={!!saving || !!busy}>
              {saving === 'draft' ? 'Saving…' : 'Save as draft'}
            </button>
            <button type="button" className="btn btn-primary" onClick={() => handleSave('active')} disabled={!!saving || !!busy}>
              {saving === 'active' ? 'Publishing…' : 'Publish'}
            </button>
          </>
        ) : (
          <button type="button" className="btn btn-primary" onClick={() => handleSave('save')} disabled={!!saving || !!busy}>
            {saving ? 'Saving…' : 'Save changes'}
          </button>
        )}
      </div>

      {previewOpen && (
        <RewardPreview
          reward={previewReward}
          thumbSrc={thumbUrl}
          assetSrc={usesAsset && hasAsset ? assetUrl ?? (existing ? assetSrc(existing.assetThumb, existing.assetMime) : null) : null}
          asset={assetInfo}
          unlockedQuests={unlockedForPreview}
          onClose={() => setPreviewOpen(false)}
        />
      )}
      {toast && <div className="toast page-toast" role="status">{toast}</div>}
    </div>
  );
}
