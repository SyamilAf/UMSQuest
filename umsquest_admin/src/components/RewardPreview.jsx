import { useEffect, useState } from 'react';
import { localize, msOf, text } from '../data/translations';
import { PREVIEW_MS_NOTE, PreviewLang } from './LangBits';
import { CertificateCanvas, FramedAvatar, ThemeMock, certificateDate } from './RewardBits';
import { rewardTypeOf } from '../data/rewardsData';

const fmt = (n) => (n ?? 0).toLocaleString('en-MY');
const SAMPLE_NAME = 'Nur Aisyah binti Ahmad';

/**
 * How a reward will look in the app: its card in the reward catalogue, and
 * the reward itself once claimed.
 *   reward: normalized reward (or form values in the same shape)
 *   thumbSrc, assetSrc, asset { width, height }: images to show
 *   unlockedQuests: [{ id, name }] for Challenge Access
 */
export default function RewardPreview({ reward: base, thumbSrc, assetSrc, asset, unlockedQuests = [], onClose }) {
  const [view, setView] = useState('catalogue');
  const [lang, setLang] = useState('en');
  const bm = lang === 'ms';
  const reward = bm ? localize(base) : base;
  const type = rewardTypeOf(reward.rewardType);
  const c = reward.config;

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

  return (
    <div className="modal-layer" role="dialog" aria-modal="true" aria-label="App preview">
      <button type="button" className="modal-backdrop" aria-label="Close preview" onClick={onClose} />
      <div className="preview-wrap">
        <div className="preview-head">
          <span>App preview</span>
          <div className="segmented dark">
            <button type="button" className={view === 'catalogue' ? 'on' : ''} onClick={() => setView('catalogue')}>
              Catalogue
            </button>
            <button type="button" className={view === 'claimed' ? 'on' : ''} onClick={() => setView('claimed')}>
              After claiming
            </button>
          </div>
          <button type="button" className="drawer-close static" aria-label="Close" onClick={onClose}>
            ✕
          </button>
        </div>
        {reward.status && reward.status !== 'active' && (
          <span className="chip chip-warn">
            {reward.status === 'draft' ? 'Draft: players won’t see this yet' : 'Inactive: hidden from the catalogue'}
          </span>
        )}

        <PreviewLang lang={lang} onChange={setLang} />

        <div className="phone">
          <div className="phone-notch" />
          {view === 'catalogue' ? (
            <div className="qp-list rp-list">
              <div className="rp-balance">
                <span>Available</span>
                <strong>1,240 pts</strong>
              </div>
              <div className="rp-card">
                <div className={`rp-card-img ${reward.rewardType === 'profile_frame' ? 'checker' : ''}`}>
                  {thumbSrc ? <img src={thumbSrc} alt="" /> : <span>{type.icon}</span>}
                </div>
                <div className="rp-card-body">
                  <strong>{reward.name?.trim() || 'Reward name'}</strong>
                  <span className="rp-type">
                    {type.label}
                    {reward.isStudentOnly ? ' · Students' : ''}
                  </span>
                  <p>{reward.description?.trim() || 'What the player receives.'}</p>
                  <div className="rp-card-foot">
                    <em>{fmt(reward.pointsCost)} pts</em>
                    <span className={`rp-claim ${reward.pointsCost > 1240 ? 'locked' : ''}`}>
                      {reward.pointsCost > 1240 ? `${fmt(reward.pointsCost - 1240)} more` : 'Claim'}
                    </span>
                  </div>
                </div>
              </div>
              <div className="qp-card ghost" />
            </div>
          ) : (
            <div className="rp-claimed">
              <div className="rp-claimed-head">
                <span>‹</span>
                <strong>{reward.name?.trim() || 'Reward name'}</strong>
              </div>

              {reward.rewardType === 'certificate' && (
                <div className="rp-section">
                  <div className="rp-cert">
                    <CertificateCanvas
                      src={assetSrc}
                      width={asset?.width}
                      height={asset?.height}
                      config={c}
                      name={SAMPLE_NAME}
                      date={certificateDate()}
                    />
                  </div>
                  <div className="rp-actions">
                    <span className="rp-btn ghost">View</span>
                    <span className="rp-btn">Download</span>
                  </div>
                  <small>Each player sees their own name.</small>
                </div>
              )}

              {reward.rewardType === 'profile_frame' && (
                <div className="rp-section center">
                  <FramedAvatar frameSrc={assetSrc} photoScale={c.photoScale} size={170} />
                  <strong className="rp-name">Nur Aisyah</strong>
                  <div className="rp-actions">
                    <span className="rp-btn">Equip frame</span>
                  </div>
                  <small>Shown around the profile photo on the profile and leaderboard.</small>
                </div>
              )}

              {reward.rewardType === 'challenge_access' && (
                <div className="rp-section">
                  <span className="rp-label">Unlocked challenges</span>
                  {unlockedQuests.length === 0 ? (
                    <small>No quests chosen yet.</small>
                  ) : (
                    unlockedQuests.map((q) => (
                      <div key={q.id} className="rp-quest">
                        <span>🔓</span>
                        <strong>{(bm && text(q.ms?.name ?? msOf(q).name)) || q.name}</strong>
                        <em>Open</em>
                      </div>
                    ))
                  )}
                </div>
              )}

              {reward.rewardType === 'memory_album' && (
                <div className="rp-section">
                  <div className="rp-album-head">
                    <span className="rp-label">My Memory Album</span>
                    <small>0 / {fmt(c.capacity)} photos</small>
                  </div>
                  <div className="rp-album-grid">
                    {Array.from({ length: 6 }, (_, i) => (
                      <span key={i} />
                    ))}
                  </div>
                  <small>Photos from photo challenges can be saved here.</small>
                </div>
              )}

              {reward.rewardType === 'app_theme' && (
                <div className="rp-section center">
                  <ThemeMock theme={c} compact />
                  <div className="rp-actions">
                    <span className="rp-btn" style={{ background: c.primary }}>
                      Apply theme
                    </span>
                  </div>
                </div>
              )}
            </div>
          )}
        </div>
        {bm && <p className="preview-note">{PREVIEW_MS_NOTE}</p>}
      </div>
    </div>
  );
}
