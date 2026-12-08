import { lazy, Suspense, useEffect, useMemo, useRef, useState } from 'react';
import { Link, useLocation, useNavigate, useParams, useSearchParams } from 'react-router-dom';
import { useAuth } from '../auth/AuthContext';
import CheckpointEditor, { newCheckpoint } from '../components/CheckpointEditor';
import QuestPreview from '../components/QuestPreview';
import { BmRef, LangSwitch } from '../components/LangBits';
import QuizBuilder, { newQuestion } from '../components/QuizBuilder';
import { QuestStatusChip } from '../components/QuestBits';
import { imageSrc, useLocations } from '../data/locationsData';
import { questFieldsFrom, questMsFrom, saveQuest } from '../data/questActions';
import { text } from '../data/translations';
import {
  DEFAULT_GPS_RADIUS,
  DIFFICULTIES,
  EMPTY_STATS,
  QUEST_CATEGORIES,
  QUEST_TYPES,
  REPEAT_RULES,
  suggestLocationFor,
  useQuestImage,
  useQuestProgress,
  useQuestsLive,
} from '../data/questsData';
import { compressCoverImage } from '../utils/image';

const MapPicker = lazy(() => import('../components/MapPicker'));

const SHORT_MAX = 160;
const EMPTY_MS = { name: '', description: '', instructions: '', photoRequirements: '', locationName: '' };

const EMPTY = {
  name: '',
  mode: 'gps',
  category: '',
  description: '',
  instructions: '',
  frequency: 'special',
  difficulty: 'easy',
  points: 100,
  xpReward: 50,
  estimatedMinutes: 10,
  isStudentOnly: false,
  locationMode: 'location', // 'location' | 'custom'
  locationId: '',
  latitude: '',
  longitude: '',
  locationName: '',
  checkpoints: [],
  startAt: '',
  endAt: '',
  maxAttempts: '',
  timeLimitMinutes: '',
  gpsRadiusMeters: DEFAULT_GPS_RADIUS,
  photoRequirements: '',
  requireLocation: false,
  requiredCheckpoints: '',
  orderedCheckpoints: false,
  quiz: { questions: [], passingScore: 70, shuffleQuestions: false },
  // Bahasa Melayu text fields. Checkpoints and quiz questions carry their own
  // Malay (nameMs, questionMs, optionsMs, explanationMs).
  ms: EMPTY_MS,
};

// Keep only the location fields that apply to this quest type.
function forSave(values) {
  if (values.mode === 'explore') return { ...values, locationId: '', latitude: '', longitude: '', locationName: '' };
  if (values.mode === 'quiz' && !values.requireLocation) return { ...values, latitude: '', longitude: '', locationName: '' };
  if (values.locationMode === 'custom') return { ...values, locationId: '' };
  return { ...values, latitude: '', longitude: '' };
}

// <input type="datetime-local"> works in local time without a timezone.
const toLocalInput = (d) => {
  if (!d) return '';
  const pad = (n) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
};

const isInt = (v, min, max) => v !== '' && Number.isInteger(Number(v)) && Number(v) >= min && (max == null || Number(v) <= max);
const hasPoint = (v) => v.latitude !== '' && v.longitude !== '' && Number.isFinite(Number(v.latitude)) && Number.isFinite(Number(v.longitude));

function validate(v) {
  const e = {};
  if (!v.name.trim()) e.name = 'Enter a quest name.';
  if (!v.category) e.category = 'Choose a category.';
  if (!v.description.trim()) e.description = 'Write a short description.';
  else if (v.description.trim().length > SHORT_MAX) e.description = `Keep it under ${SHORT_MAX} characters.`;
  if (!v.instructions.trim()) e.instructions = 'Tell players how to complete the quest.';
  if (!isInt(v.points, 0, 100000)) e.points = 'Enter whole points (0 or more).';
  if (!isInt(v.xpReward, 0, 100000)) e.xpReward = 'Enter whole XP (0 or more).';
  if (!isInt(v.estimatedMinutes, 1, 600)) e.estimatedMinutes = 'Between 1 and 600 minutes.';
  if (v.maxAttempts !== '' && !isInt(v.maxAttempts, 1, 100)) e.maxAttempts = 'Between 1 and 100, or leave empty.';
  if (v.timeLimitMinutes !== '' && !isInt(v.timeLimitMinutes, 1, 1440)) e.timeLimitMinutes = 'Between 1 and 1440 minutes, or leave empty.';
  if (v.startAt && v.endAt && new Date(v.endAt) <= new Date(v.startAt)) e.endAt = 'The end must be after the start.';

  const needsPlace = v.mode === 'gps' || v.mode === 'photo' || (v.mode === 'quiz' && v.requireLocation);
  if (needsPlace) {
    if (v.locationMode === 'location' && !v.locationId) e.location = 'Choose the location for this quest.';
    if (v.locationMode === 'custom' && !hasPoint(v)) e.location = 'Click the map to place the quest.';
  }
  if (needsPlace || v.mode === 'explore') {
    if (!isInt(v.gpsRadiusMeters, 10, 1000)) e.gpsRadiusMeters = 'Between 10 and 1000 metres.';
  }
  if (v.mode === 'photo' && !v.photoRequirements.trim()) e.photoRequirements = 'Describe what the photo should show.';
  if (v.mode === 'explore') {
    if (v.checkpoints.length < 2) e.checkpoints = 'Add at least 2 checkpoints.';
    else if (v.checkpoints.some((c) => !c.locationId && (!c.name.trim() || !hasPoint(c))))
      e.checkpoints = 'Every custom checkpoint needs a name and a point on the map.';
    if (v.requiredCheckpoints !== '' && !isInt(v.requiredCheckpoints, 1, v.checkpoints.length))
      e.requiredCheckpoints = `Between 1 and ${v.checkpoints.length}.`;
  }
  if (v.mode === 'quiz') {
    if (v.quiz.questions.length === 0) e.quiz = 'Add at least one question.';
    const qErrors = {};
    v.quiz.questions.forEach((q, i) => {
      if (!q.question.trim()) qErrors[i] = 'Write the question.';
      else if (q.options.filter((o) => o.trim()).length < q.options.length) qErrors[i] = 'Fill in every answer, or remove the empty ones.';
      else if (new Set(q.options.map((o) => o.trim().toLowerCase())).size < q.options.length) qErrors[i] = 'Two answers are the same.';
    });
    if (Object.keys(qErrors).length) e.quizQuestions = qErrors;
    if (!isInt(v.quiz.passingScore, 1, 100)) e.passingScore = 'Between 1 and 100%.';
  }
  return e;
}

export default function QuestFormPage() {
  const { questId } = useParams();
  const isNew = !questId;
  const [searchParams] = useSearchParams();
  const navigate = useNavigate();
  const routerLocation = useLocation();
  const { user: admin } = useAuth();
  const { quests, loading } = useQuestsLive();
  const { locations, loading: locationsLoading } = useLocations();
  const progress = useQuestProgress();

  const existing = isNew ? null : quests.find((q) => q.id === questId);
  const existingImage = useQuestImage(existing?.id, existing?.hasCoverImage);
  const stats = (questId && progress.byQuest[questId]) || EMPTY_STATS;

  const [values, setValues] = useState(EMPTY);
  const [initialised, setInitialised] = useState(false);
  const [cover, setCover] = useState(undefined);
  const [coverBusy, setCoverBusy] = useState(false);
  const [coverError, setCoverError] = useState('');
  const [errors, setErrors] = useState({});
  const [saving, setSaving] = useState(null);
  const [saveError, setSaveError] = useState('');
  const [previewOpen, setPreviewOpen] = useState(false);
  const [dirty, setDirty] = useState(false);
  const [toast, setToast] = useState(routerLocation.state?.toast ?? '');
  const [lang, setLang] = useState('en');
  const bm = lang === 'ms';
  const fileRef = useRef(null);

  useEffect(() => {
    if (!toast) return undefined;
    const t = setTimeout(() => setToast(''), 2600);
    return () => clearTimeout(t);
  }, [toast]);

  // New quest: optionally start at a location (from Location Management).
  useEffect(() => {
    if (!isNew || initialised) return;
    const fromLocation = searchParams.get('location');
    setValues((v) => ({ ...v, locationId: fromLocation ?? '' }));
    setInitialised(true);
  }, [isNew, initialised, searchParams]);

  // Edit: fill the form once the quest has loaded.
  useEffect(() => {
    if (isNew || initialised || !existing || locationsLoading) return;
    const suggestion = suggestLocationFor(existing, locations);
    const locationId = existing.locationId ?? suggestion?.id ?? '';
    const ms = existing.ms;
    const cpMs = new Map((Array.isArray(ms.checkpoints) ? ms.checkpoints : []).map((c) => [c.id, c]));
    const qMs = new Map((Array.isArray(ms.quiz?.questions) ? ms.quiz.questions : []).map((q) => [q.id, q]));
    setValues({
      name: existing.name,
      mode: existing.mode,
      category: existing.category ?? '',
      description: existing.description,
      instructions: existing.instructions,
      frequency: existing.frequency,
      difficulty: existing.difficulty,
      points: existing.points,
      xpReward: existing.xpReward,
      estimatedMinutes: existing.estimatedMinutes,
      isStudentOnly: existing.isStudentOnly,
      locationMode: locationId || existing.latitude == null ? 'location' : 'custom',
      locationId,
      latitude: existing.latitude ?? '',
      longitude: existing.longitude ?? '',
      locationName: existing.locationName,
      checkpoints: existing.checkpoints.map((c) => ({
        ...c,
        nameMs: text(cpMs.get(c.id)?.name),
        locationId: c.locationId ?? '',
        latitude: c.latitude ?? '',
        longitude: c.longitude ?? '',
      })),
      startAt: toLocalInput(existing.startAt),
      endAt: toLocalInput(existing.endAt),
      maxAttempts: existing.maxAttempts ?? '',
      timeLimitMinutes: existing.timeLimitMinutes ?? '',
      gpsRadiusMeters: existing.gpsRadiusMeters,
      photoRequirements: existing.photoRequirements,
      requireLocation: existing.mode === 'quiz' ? existing.requireLocation : false,
      requiredCheckpoints: existing.requiredCheckpoints ?? '',
      orderedCheckpoints: existing.orderedCheckpoints,
      quiz: {
        questions: existing.quiz.questions.map((q, i) => {
          const id = q.id ?? `q${i + 1}`;
          const options = Array.isArray(q.options) && q.options.length >= 2 ? q.options : ['', ''];
          const m = qMs.get(id);
          return {
            id,
            question: q.question ?? '',
            options,
            correctIndex: typeof q.correctIndex === 'number' ? q.correctIndex : 0,
            explanation: q.explanation ?? '',
            questionMs: text(m?.question),
            optionsMs: options.map((_, k) => (Array.isArray(m?.options) ? text(m.options[k]) : '')),
            explanationMs: text(m?.explanation),
          };
        }),
        passingScore: existing.quiz.passingScore,
        shuffleQuestions: existing.quiz.shuffleQuestions,
      },
      ms: { ...EMPTY_MS, ...Object.fromEntries(Object.keys(EMPTY_MS).map((k) => [k, text(ms[k])])) },
    });
    if (suggestion && !existing.locationId) setDirty(true); // the suggested link still needs saving
    setInitialised(true);
  }, [isNew, initialised, existing, locations, locationsLoading]);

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
    setValues((v) => ({ ...v, ms: { ...v.ms, [field]: value } }));
    setDirty(true);
  };
  const bmToDo = ['name', 'description'].filter((f) => text(values[f]) && !text(values.ms[f])).length;
  const setQuiz = (patch) => {
    setValues((v) => ({ ...v, quiz: { ...v.quiz, ...patch } }));
    setDirty(true);
  };

  function chooseType(mode) {
    setValues((v) => ({
      ...v,
      mode,
      checkpoints: mode === 'explore' && v.checkpoints.length === 0 ? [newCheckpoint(), newCheckpoint()] : v.checkpoints,
      quiz: mode === 'quiz' && v.quiz.questions.length === 0 ? { ...v.quiz, questions: [newQuestion()] } : v.quiz,
    }));
    setDirty(true);
    setErrors({});
  }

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

  const point = useMemo(() => {
    if (values.locationMode === 'location') {
      const l = locations.find((x) => x.id === values.locationId);
      return l && l.latitude != null ? { latitude: l.latitude, longitude: l.longitude } : null;
    }
    return hasPoint(values) ? { latitude: Number(values.latitude), longitude: Number(values.longitude) } : null;
  }, [values, locations]);

  const mapDots = useMemo(() => {
    if (values.mode === 'explore') {
      return values.checkpoints
        .map((c) => {
          const l = c.locationId ? locations.find((x) => x.id === c.locationId) : null;
          return l ? { name: l.name, latitude: l.latitude, longitude: l.longitude } : hasPoint(c) ? { name: c.name, latitude: Number(c.latitude), longitude: Number(c.longitude) } : null;
        })
        .filter(Boolean);
    }
    return locations.filter((l) => l.latitude != null && l.id !== values.locationId);
  }, [values.mode, values.checkpoints, values.locationId, locations]);

  const selectableLocations = locations.filter((l) => l.status === 'active' || l.id === values.locationId);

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
      const toSave = forSave(values);
      const fields = questFieldsFrom(toSave, locations);
      const status = mode === 'save' ? undefined : mode;
      const id = await saveQuest({
        id: isNew ? undefined : questId,
        fields,
        ms: questMsFrom(toSave, locations),
        status: isNew && !status ? 'draft' : status,
        cover,
        adminId: admin?.uid ?? null,
      });
      setDirty(false);
      const message = mode === 'active' ? 'Quest published' : mode === 'draft' ? 'Saved as draft' : 'Changes saved';
      navigate(`/quests/${id}`, { state: { toast: message } });
    } catch (err) {
      console.warn('[save quest]', err);
      setSaveError(
        err?.code === 'permission-denied'
          ? 'Firestore blocked this save. Check that the latest rules are published.'
          : 'The quest could not be saved. Please try again.',
      );
      setSaving(null);
    }
  }

  function handleCancel() {
    if (dirty && !window.confirm('Discard your unsaved changes?')) return;
    navigate(isNew ? '/quests' : `/quests/${questId}`);
  }

  if (!isNew && !existing) {
    return (
      <div className="panel module-placeholder">
        <h2>{loading ? 'Loading quest…' : 'Quest not found'}</h2>
        {!loading && (
          <Link to="/quests" className="panel-link">
            ← Back to quests
          </Link>
        )}
      </div>
    );
  }

  const coverSrc =
    cover === null ? null : cover ? imageSrc(cover.full) : imageSrc(existingImage.image) ?? imageSrc(existing?.coverThumb);
  const status = existing?.status ?? 'draft';
  const showDraftPublish = isNew || status === 'draft';
  const needsPlace = values.mode === 'gps' || values.mode === 'photo' || (values.mode === 'quiz' && values.requireLocation);
  const linkedLocation = locations.find((l) => l.id === values.locationId);

  const previewQuest = {
    ...values,
    points: Number(values.points) || 0,
    xpReward: Number(values.xpReward) || 0,
    estimatedMinutes: Number(values.estimatedMinutes) || 10,
    gpsRadiusMeters: Number(values.gpsRadiusMeters) || 100,
    maxAttempts: values.maxAttempts === '' ? null : Number(values.maxAttempts),
    timeLimitMinutes: values.timeLimitMinutes === '' ? null : Number(values.timeLimitMinutes),
    requiredCheckpoints: values.requiredCheckpoints === '' ? null : Number(values.requiredCheckpoints),
    startAt: values.startAt ? new Date(values.startAt) : null,
    endAt: values.endAt ? new Date(values.endAt) : null,
    checkpoints: values.checkpoints.map((c) => ({ ...c, name: c.name || locations.find((l) => l.id === c.locationId)?.name || '' })),
    category: values.category || null,
    status: isNew ? 'draft' : status,
    ms: questMsFrom(forSave(values), locations) ?? {},
  };

  return (
    <div className="form-page">
      <div className="form-page-head">
        <button type="button" className="back-link" onClick={handleCancel}>
          ← Quests
        </button>
        <div className="form-page-title">
          <h2>{isNew ? 'Create Quest' : `Edit ${existing.name}`}</h2>
          {!isNew && <QuestStatusChip status={status} />}
        </div>
        <LangSwitch lang={lang} onChange={setLang} missing={bmToDo} />
      </div>

      {!isNew && stats.completers > 0 && (
        <div className="history-note">
          <strong>
            {stats.completers.toLocaleString('en-MY')} {stats.completers === 1 ? 'player has' : 'players have'} completed this quest.
          </strong>
          <span>Changes to points or rules apply to new completions. Points players already earned stay the same.</span>
        </div>
      )}

      <div className="form-grid">
        <div className="form-side">
          <section className="panel form-card">
            <h3 className="form-card-title">Basics</h3>
            {bm ? (
              <label className="form-field">
                <span>Quest name</span>
                <BmRef text={values.name} />
                <input value={values.ms.name} onChange={(e) => setMs('name')(e.target.value)} maxLength={80} placeholder="cth. Terokai Masjid UMS" />
              </label>
            ) : (
              <label className="form-field">
                <span>
                  Quest name <em>*</em>
                </span>
                <input value={values.name} onChange={(e) => set('name')(e.target.value)} maxLength={80} placeholder="e.g. Discover the UMS Mosque" />
                {errors.name && <small className="field-error">{errors.name}</small>}
              </label>
            )}

            <div className="form-field">
              <span>
                Quest type <em>*</em>
              </span>
              <div className="type-tiles">
                {QUEST_TYPES.map((t) => (
                  <button
                    key={t.key}
                    type="button"
                    className={`type-tile ${values.mode === t.key ? 'on' : ''}`}
                    aria-pressed={values.mode === t.key}
                    onClick={() => chooseType(t.key)}
                  >
                    <span className="type-icon">{t.icon}</span>
                    <strong>{t.label}</strong>
                    <small>{t.blurb}</small>
                  </button>
                ))}
              </div>
            </div>

            <label className="form-field">
              <span>
                Category <em>*</em>
              </span>
              <select className="select full" value={values.category} onChange={(e) => set('category')(e.target.value)}>
                <option value="" disabled>
                  Choose a category
                </option>
                {QUEST_CATEGORIES.map((c) => (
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
                    placeholder="Satu atau dua ayat untuk kad misi"
                  />
                </label>
                <label className="form-field">
                  <span>Instructions</span>
                  <BmRef text={values.instructions} />
                  <textarea
                    rows={4}
                    value={values.ms.instructions}
                    onChange={(e) => setMs('instructions')(e.target.value)}
                    placeholder="Langkah demi langkah: ke mana hendak pergi dan apa yang perlu dibuat"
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
                placeholder="One or two sentences shown on the quest card"
              />
              {errors.description && <small className="field-error">{errors.description}</small>}
            </label>

            <label className="form-field">
              <span>
                Instructions <em>*</em>
              </span>
              <textarea
                rows={4}
                value={values.instructions}
                onChange={(e) => set('instructions')(e.target.value)}
                placeholder="Step by step: where to go and what to do"
              />
              {errors.instructions && <small className="field-error">{errors.instructions}</small>}
            </label>
              </>
            )}
          </section>

          <section className="panel form-card">
            <h3 className="form-card-title">
              {values.mode === 'gps'
                ? 'GPS check-in'
                : values.mode === 'photo'
                  ? 'Photo challenge'
                  : values.mode === 'explore'
                    ? 'Checkpoints'
                    : 'Quiz questions'}
            </h3>

            {values.mode === 'photo' && bm && (
              <label className="form-field">
                <span>Photo requirements</span>
                <BmRef text={values.photoRequirements} />
                <textarea
                  rows={2}
                  value={values.ms.photoRequirements}
                  onChange={(e) => setMs('photoRequirements')(e.target.value)}
                  placeholder="cth. Gambar kubah merah jambu masjid, diambil dari tasik"
                />
              </label>
            )}

            {values.mode === 'photo' && !bm && (
              <label className="form-field">
                <span>
                  Photo requirements <em>*</em>
                </span>
                <textarea
                  rows={2}
                  value={values.photoRequirements}
                  onChange={(e) => set('photoRequirements')(e.target.value)}
                  placeholder="e.g. A photo of the mosque's pink dome, taken from the lake"
                />
                {errors.photoRequirements && <small className="field-error">{errors.photoRequirements}</small>}
              </label>
            )}

            {values.mode === 'explore' && (
              <>
                <CheckpointEditor
                  lang={lang}
                  checkpoints={values.checkpoints}
                  onChange={(cps) => set('checkpoints')(cps)}
                  locations={locations.filter(
                    (l) => l.status === 'active' || values.checkpoints.some((c) => c.locationId === l.id),
                  )}
                  error={errors.checkpoints}
                />
                <div className="form-row">
                  <label className="form-field">
                    <span>Complete after</span>
                    <select
                      className="select full"
                      value={values.requiredCheckpoints}
                      onChange={(e) => set('requiredCheckpoints')(e.target.value)}
                    >
                      <option value="">All checkpoints</option>
                      {values.checkpoints.slice(0, -1).map((_, i) => (
                        <option key={i + 1} value={i + 1}>
                          Any {i + 1} of {values.checkpoints.length}
                        </option>
                      ))}
                    </select>
                    {errors.requiredCheckpoints && <small className="field-error">{errors.requiredCheckpoints}</small>}
                  </label>
                  <label className="toggle-field">
                    <input
                      type="checkbox"
                      checked={values.orderedCheckpoints}
                      onChange={(e) => set('orderedCheckpoints')(e.target.checked)}
                    />
                    <span>
                      <strong>Visit in order</strong>
                      <small>Checkpoints unlock one after another</small>
                    </span>
                  </label>
                </div>
              </>
            )}

            {values.mode === 'quiz' && (
              <>
                <QuizBuilder
                  lang={lang}
                  questions={values.quiz.questions}
                  onChange={(questions) => setQuiz({ questions })}
                  errors={errors.quizQuestions}
                />
                {errors.quiz && <small className="field-error">{errors.quiz}</small>}
                <div className="form-row">
                  <label className="form-field">
                    <span>Passing score</span>
                    <span className="input-suffix">
                      <input
                        inputMode="numeric"
                        value={values.quiz.passingScore}
                        onChange={(e) => setQuiz({ passingScore: e.target.value.replace(/\D/g, '') })}
                      />
                      <i>%</i>
                    </span>
                    {errors.passingScore && <small className="field-error">{errors.passingScore}</small>}
                  </label>
                  <label className="toggle-field">
                    <input
                      type="checkbox"
                      checked={values.quiz.shuffleQuestions}
                      onChange={(e) => setQuiz({ shuffleQuestions: e.target.checked })}
                    />
                    <span>
                      <strong>Shuffle questions</strong>
                      <small>Different order for each attempt</small>
                    </span>
                  </label>
                </div>
                <label className="toggle-field">
                  <input type="checkbox" checked={values.requireLocation} onChange={(e) => set('requireLocation')(e.target.checked)} />
                  <span>
                    <strong>Answer on location</strong>
                    <small>Players must be at the quest's location to start the quiz</small>
                  </span>
                </label>
              </>
            )}

            {(needsPlace || values.mode === 'explore') && (
              <label className="form-field narrow">
                <span>{values.mode === 'explore' ? 'Check-in radius per checkpoint' : 'Check-in radius'}</span>
                <span className="input-suffix">
                  <input
                    inputMode="numeric"
                    value={values.gpsRadiusMeters}
                    onChange={(e) => set('gpsRadiusMeters')(e.target.value.replace(/\D/g, ''))}
                  />
                  <i>m</i>
                </span>
                {errors.gpsRadiusMeters && <small className="field-error">{errors.gpsRadiusMeters}</small>}
              </label>
            )}
          </section>

          <section className="panel form-card">
            <h3 className="form-card-title">Rewards & rules</h3>
            <div className="form-row three">
              <label className="form-field">
                <span>
                  Points <em>*</em>
                </span>
                <input inputMode="numeric" value={values.points} onChange={(e) => set('points')(e.target.value.replace(/\D/g, ''))} />
                {errors.points && <small className="field-error">{errors.points}</small>}
              </label>
              <label className="form-field">
                <span>
                  XP <em>*</em>
                </span>
                <input inputMode="numeric" value={values.xpReward} onChange={(e) => set('xpReward')(e.target.value.replace(/\D/g, ''))} />
                {errors.xpReward && <small className="field-error">{errors.xpReward}</small>}
              </label>
              <label className="form-field">
                <span>Estimated time</span>
                <span className="input-suffix">
                  <input
                    inputMode="numeric"
                    value={values.estimatedMinutes}
                    onChange={(e) => set('estimatedMinutes')(e.target.value.replace(/\D/g, ''))}
                  />
                  <i>min</i>
                </span>
                {errors.estimatedMinutes && <small className="field-error">{errors.estimatedMinutes}</small>}
              </label>
            </div>

            <div className="form-row">
              <div className="form-field">
                <span>Who can play</span>
                <div className="segmented full">
                  <button type="button" className={!values.isStudentOnly ? 'on' : ''} onClick={() => set('isStudentOnly')(false)}>
                    All users
                  </button>
                  <button type="button" className={values.isStudentOnly ? 'on' : ''} onClick={() => set('isStudentOnly')(true)}>
                    Students only
                  </button>
                </div>
              </div>
              <label className="form-field">
                <span>Difficulty</span>
                <select className="select full" value={values.difficulty} onChange={(e) => set('difficulty')(e.target.value)}>
                  {DIFFICULTIES.map((d) => (
                    <option key={d.key} value={d.key}>
                      {d.label}
                    </option>
                  ))}
                </select>
              </label>
            </div>

            <div className="form-field">
              <span>Repeat</span>
              <div className="segmented full">
                {REPEAT_RULES.map((r) => (
                  <button key={r.key} type="button" className={values.frequency === r.key ? 'on' : ''} onClick={() => set('frequency')(r.key)}>
                    {r.label}
                  </button>
                ))}
              </div>
              <small className="form-hint inline">Shown in the app's {REPEAT_RULES.find((r) => r.key === values.frequency)?.hint}.</small>
            </div>

            <div className="form-row">
              <label className="form-field">
                <span>Available from</span>
                <input type="datetime-local" value={values.startAt} onChange={(e) => set('startAt')(e.target.value)} />
              </label>
              <label className="form-field">
                <span>Available until</span>
                <input type="datetime-local" value={values.endAt} onChange={(e) => set('endAt')(e.target.value)} />
                {errors.endAt && <small className="field-error">{errors.endAt}</small>}
              </label>
            </div>

            <div className="form-row">
              <label className="form-field">
                <span>Max attempts</span>
                <input
                  inputMode="numeric"
                  value={values.maxAttempts}
                  onChange={(e) => set('maxAttempts')(e.target.value.replace(/\D/g, ''))}
                  placeholder="Unlimited"
                />
                {errors.maxAttempts ? (
                  <small className="field-error">{errors.maxAttempts}</small>
                ) : (
                  <small className="form-hint inline">
                    {values.mode === 'quiz'
                      ? values.frequency === 'daily'
                        ? 'Tries per day'
                        : values.frequency === 'weekly'
                          ? 'Tries per week'
                          : 'Tries in total'
                      : 'Times a player can complete it'}
                  </small>
                )}
              </label>
              <label className="form-field">
                <span>Time limit</span>
                <span className="input-suffix">
                  <input
                    inputMode="numeric"
                    value={values.timeLimitMinutes}
                    onChange={(e) => set('timeLimitMinutes')(e.target.value.replace(/\D/g, ''))}
                    placeholder="None"
                  />
                  <i>min</i>
                </span>
                {errors.timeLimitMinutes ? (
                  <small className="field-error">{errors.timeLimitMinutes}</small>
                ) : (
                  (values.mode === 'quiz' || values.mode === 'explore') && (
                    <small className="form-hint inline">
                      {values.mode === 'quiz' ? 'To answer all the questions' : 'From the first checkpoint to the last'}
                    </small>
                  )
                )}
              </label>
            </div>
          </section>
        </div>

        <div className="form-side">
          <section className="panel form-card">
            <h3 className="form-card-title">
              Location {needsPlace && <em>*</em>}
            </h3>
            {values.mode === 'explore' ? (
              <>
                <Suspense fallback={<div className="map-frame" />}>
                  <MapPicker value={null} others={mapDots} readOnly />
                </Suspense>
                <p className="form-hint">The quest's checkpoints. The first one is where its marker appears on the map.</p>
              </>
            ) : values.mode === 'quiz' && !values.requireLocation ? (
              <>
                <label className="form-field">
                  <span>Related location (optional)</span>
                  <select className="select full" value={values.locationId} onChange={(e) => set('locationId')(e.target.value)}>
                    <option value="">None: play from anywhere</option>
                    {selectableLocations.map((l) => (
                      <option key={l.id} value={l.id}>
                        {l.name}
                      </option>
                    ))}
                  </select>
                </label>
                <p className="form-hint">Players can answer this quiz from anywhere on campus.</p>
              </>
            ) : (
              <>
                <div className="segmented full">
                  <button
                    type="button"
                    className={values.locationMode === 'location' ? 'on' : ''}
                    onClick={() => set('locationMode')('location')}
                  >
                    From Locations
                  </button>
                  <button
                    type="button"
                    className={values.locationMode === 'custom' ? 'on' : ''}
                    onClick={() => set('locationMode')('custom')}
                  >
                    Custom point
                  </button>
                </div>
                {values.locationMode === 'location' ? (
                  <label className="form-field">
                    <select className="select full" value={values.locationId} onChange={(e) => set('locationId')(e.target.value)}>
                      <option value="">Choose a location</option>
                      {selectableLocations.map((l) => (
                        <option key={l.id} value={l.id}>
                          {l.name}
                          {l.status !== 'active' ? ` (${l.status})` : ''}
                        </option>
                      ))}
                    </select>
                    {linkedLocation && linkedLocation.status !== 'active' && (
                      <small className="field-warn">This location is {linkedLocation.status}, so players can't see it on the map.</small>
                    )}
                    {bm && linkedLocation && (
                      <small className="form-hint inline">
                        {text(linkedLocation.ms?.name)
                          ? `In Bahasa Melayu the place shows as “${text(linkedLocation.ms.name)}”.`
                          : 'This location has no Malay name yet, so its English name shows. Add one in Location Management.'}
                      </small>
                    )}
                  </label>
                ) : (
                  bm ? (
                    <label className="form-field">
                      <BmRef text={values.locationName} empty="No place name in English" />
                      <input
                        value={values.ms.locationName}
                        onChange={(e) => setMs('locationName')(e.target.value)}
                        placeholder="Nama tempat, cth. Laman Fakulti Sains"
                        maxLength={60}
                        aria-label="Malay place name"
                      />
                    </label>
                  ) : (
                    <label className="form-field">
                      <input
                        value={values.locationName}
                        onChange={(e) => set('locationName')(e.target.value)}
                        placeholder="Place name, e.g. Faculty of Science courtyard"
                        maxLength={60}
                      />
                    </label>
                  )
                )}
                <Suspense fallback={<div className="map-frame" />}>
                  {values.locationMode === 'custom' ? (
                    <MapPicker
                      value={point}
                      onChange={(p) => {
                        setValues((v) => ({ ...v, latitude: Number(p.latitude.toFixed(7)), longitude: Number(p.longitude.toFixed(7)) }));
                        setDirty(true);
                        setErrors((e) => ({ ...e, location: undefined }));
                      }}
                      others={mapDots}
                    />
                  ) : (
                    <MapPicker key={values.locationId || 'none'} value={point} others={mapDots} readOnly />
                  )}
                </Suspense>
              </>
            )}
            {errors.location && <small className="field-error">{errors.location}</small>}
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
            {coverError && <small className="field-error">{coverError}</small>}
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
            <button type="button" className="btn btn-ghost" onClick={() => handleSave('draft')} disabled={!!saving}>
              {saving === 'draft' ? 'Saving…' : 'Save as draft'}
            </button>
            <button type="button" className="btn btn-primary" onClick={() => handleSave('active')} disabled={!!saving}>
              {saving === 'active' ? 'Publishing…' : 'Publish'}
            </button>
          </>
        ) : (
          <button type="button" className="btn btn-primary" onClick={() => handleSave('save')} disabled={!!saving}>
            {saving ? 'Saving…' : 'Save changes'}
          </button>
        )}
      </div>

      {previewOpen && (
        <QuestPreview
          quest={previewQuest}
          coverSrc={coverSrc}
          locationName={values.mode !== 'explore' ? linkedLocation?.name ?? values.locationName : 'Multiple locations'}
          onClose={() => setPreviewOpen(false)}
        />
      )}
      {toast && <div className="toast page-toast" role="status">{toast}</div>}
    </div>
  );
}
