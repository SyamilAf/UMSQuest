import { useEffect, useState } from 'react';
import { imageSrc } from '../data/locationsData';
import { DIFFICULTIES, questCategoryOf, repeatLabel, typeOf } from '../data/questsData';
import { localizeQuest, text } from '../data/translations';
import { PREVIEW_MS_NOTE, PreviewLang } from './LangBits';

const dateLabel = (d) =>
  d ? d.toLocaleDateString('en-MY', { day: 'numeric', month: 'short', year: 'numeric' }) : null;

/**
 * How a quest will look in the mobile app: its card in the Quests tab and
 * its details screen. quest: normalized quest (or form values in the same shape),
 * with its Bahasa Melayu in quest.ms (translations.ms shape) for the BM view.
 */
export default function QuestPreview({ quest: base, coverSrc, locationName, onClose }) {
  const [view, setView] = useState('details');
  const [lang, setLang] = useState('en');
  const bm = lang === 'ms';
  const quest = bm ? localizeQuest(base) : base;

  useEffect(() => {
    const onKey = (e) => {
      if (e.key === 'Escape') {
        e.stopPropagation();
        onClose();
      }
    };
    window.addEventListener('keydown', onKey, true);
    return () => window.removeEventListener('keydown', onKey, true);
  }, [onClose]);

  const type = typeOf(quest.mode);
  const category = quest.category ? questCategoryOf(quest.category) : null;
  const cover = coverSrc ?? imageSrc(quest.coverThumb);
  const difficulty = DIFFICULTIES.find((d) => d.key === quest.difficulty)?.label ?? 'Easy';
  const where = (bm && text(base.ms?.locationName)) || locationName || quest.locationName || '';
  const until = dateLabel(quest.endAt);
  const from = dateLabel(quest.startAt);

  return (
    <div className="modal-layer" role="dialog" aria-modal="true" aria-label="App preview">
      <button type="button" className="modal-backdrop" aria-label="Close preview" onClick={onClose} />
      <div className="preview-wrap">
        <div className="preview-head">
          <span>App preview</span>
          <div className="segmented dark">
            <button type="button" className={view === 'card' ? 'on' : ''} onClick={() => setView('card')}>
              Quest card
            </button>
            <button type="button" className={view === 'details' ? 'on' : ''} onClick={() => setView('details')}>
              Details
            </button>
          </div>
          <button type="button" className="drawer-close static" aria-label="Close" onClick={onClose}>
            ✕
          </button>
        </div>
        {quest.status && quest.status !== 'active' && (
          <span className="chip chip-warn">
            {quest.status === 'draft' ? 'Draft: players won’t see this yet' : 'Inactive: hidden from players'}
          </span>
        )}

        <PreviewLang lang={lang} onChange={setLang} />

        <div className="phone">
          <div className="phone-notch" />
          {view === 'card' ? (
            <div className="qp-list">
              <div className="qp-tabs">
                {['daily', 'weekly', 'special'].map((f) => (
                  <span key={f} className={quest.frequency === f ? 'on' : ''}>
                    {f === 'special' ? 'Special' : f === 'daily' ? 'Daily' : 'Weekly'}
                  </span>
                ))}
              </div>
              <div className="qp-card">
                <div className="qp-card-img">
                  {cover ? <img src={cover} alt="" /> : <span>{category?.icon ?? type.icon}</span>}
                </div>
                <div className="qp-card-body">
                  <strong>{quest.name?.trim() || 'Quest name'}</strong>
                  <span>
                    {type.icon} {type.label}
                    {where ? ` · ${where}` : ''}
                  </span>
                  <span className="qp-card-meta">
                    <em>+{quest.points || 0} pts</em> · {quest.xpReward || 0} XP · {quest.estimatedMinutes || 10} min
                  </span>
                </div>
              </div>
              <div className="qp-card ghost" />
              <div className="qp-card ghost" />
            </div>
          ) : (
            <div className="qp-detail">
              <div className="qp-hero">
                {cover ? <img src={cover} alt="" /> : <span>{category?.icon ?? type.icon}</span>}
                <span className="qp-back">‹</span>
                <span className="qp-type">
                  {type.icon} {type.label}
                </span>
              </div>
              <div className="qp-body">
                <div className="qp-badges">
                  <span>{repeatLabel(quest.frequency)}</span>
                  <span>{difficulty}</span>
                  {quest.isStudentOnly && <span className="student">Student only</span>}
                </div>
                <h4>{quest.name?.trim() || 'Quest name'}</h4>
                {where && <p className="qp-where">📍 {where}</p>}
                <div className="qp-stats">
                  <div>
                    <strong>+{quest.points || 0}</strong>
                    <span>Points</span>
                  </div>
                  <div>
                    <strong>{quest.xpReward || 0}</strong>
                    <span>XP</span>
                  </div>
                  <div>
                    <strong>{quest.estimatedMinutes || 10}m</strong>
                    <span>Time</span>
                  </div>
                </div>
                <p>{quest.description?.trim() || 'Short description appears here.'}</p>

                {quest.instructions?.trim() && (
                  <div className="qp-section">
                    <strong>How to complete</strong>
                    <p>{quest.instructions.trim()}</p>
                  </div>
                )}

                <div className="qp-section">
                  <strong>
                    {quest.mode === 'gps'
                      ? 'Check-in'
                      : quest.mode === 'photo'
                        ? 'Photo'
                        : quest.mode === 'explore'
                          ? 'Checkpoints'
                          : 'Quiz'}
                  </strong>
                  {quest.mode === 'gps' && <p>Be within {quest.gpsRadiusMeters || 100} m of the spot to check in.</p>}
                  {quest.mode === 'photo' && (
                    <p>
                      {quest.photoRequirements?.trim() || 'Photo requirements appear here.'}
                      {' '}
                      <span className="qp-muted">(within {quest.gpsRadiusMeters || 100} m)</span>
                    </p>
                  )}
                  {quest.mode === 'explore' && (
                    <>
                      <p className="qp-muted">
                        {quest.requiredCheckpoints
                          ? `Visit any ${quest.requiredCheckpoints} of ${quest.checkpoints.length}`
                          : `Visit all ${quest.checkpoints.length}`}
                        {quest.orderedCheckpoints ? ', in order' : ''}
                      </p>
                      <ol className="qp-checkpoints">
                        {quest.checkpoints.map((c, i) => (
                          <li key={c.id ?? i}>{c.name || `Checkpoint ${i + 1}`}</li>
                        ))}
                      </ol>
                    </>
                  )}
                  {quest.mode === 'quiz' && (
                    <p>
                      {quest.quiz.questions.length} {quest.quiz.questions.length === 1 ? 'question' : 'questions'} · pass with{' '}
                      {quest.quiz.passingScore}%{quest.requireLocation ? ' · answer on location' : ''}
                    </p>
                  )}
                  {(quest.maxAttempts || quest.timeLimitMinutes) && (
                    <p className="qp-muted">
                      {quest.maxAttempts ? `${quest.maxAttempts} ${quest.maxAttempts === 1 ? 'attempt' : 'attempts'}` : ''}
                      {quest.maxAttempts && quest.timeLimitMinutes ? ' · ' : ''}
                      {quest.timeLimitMinutes ? `${quest.timeLimitMinutes} min to finish` : ''}
                    </p>
                  )}
                </div>

                {(from || until) && (
                  <p className="qp-muted">
                    🗓️ {from ? `From ${from}` : ''}
                    {from && until ? ' · ' : ''}
                    {until ? `Until ${until}` : ''}
                  </p>
                )}
                <span className="sheet-explore">Start Quest</span>
              </div>
            </div>
          )}
        </div>
        <p className="preview-note">{bm ? PREVIEW_MS_NOTE : 'Layout preview. Matches the app after the Quest update.'}</p>
      </div>
    </div>
  );
}
