import { useEffect, useState } from 'react';
import { localize } from '../data/translations';
import { PREVIEW_MS_NOTE, PreviewLang } from './LangBits';
import { BadgeArt } from './BadgeBits';
import { badgeCategoryOf, rarityOf } from '../data/badgesData';

/**
 * How a badge looks in the app: in the Badges tab (earned and still
 * locked), and in the "Badge unlocked!" pop-up.
 *   badge: normalized badge (or form values in the same shape)
 *   src: full art (animated files play); requirement: the sentence players see
 */
export default function BadgePreview({ badge: base, src, requirement, onClose }) {
  const [view, setView] = useState('grid');
  const [lang, setLang] = useState('en');
  const bm = lang === 'ms';
  const badge = bm ? localize(base) : base;
  const rarity = rarityOf(badge.rarity);
  const category = badgeCategoryOf(badge.category);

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
            <button type="button" className={view === 'grid' ? 'on' : ''} onClick={() => setView('grid')}>
              Badges tab
            </button>
            <button type="button" className={view === 'unlock' ? 'on' : ''} onClick={() => setView('unlock')}>
              Unlocked pop-up
            </button>
          </div>
          <button type="button" className="drawer-close static" aria-label="Close" onClick={onClose}>
            ✕
          </button>
        </div>
        {badge.status && badge.status !== 'active' && (
          <span className="chip chip-warn">
            {badge.status === 'draft' ? 'Draft: players can’t earn this yet' : 'Inactive: no one new can earn this'}
          </span>
        )}

        <PreviewLang lang={lang} onChange={setLang} />

        <div className="phone">
          <div className="phone-notch" />
          {view === 'grid' ? (
            <div className="qp-list bp-grid-screen">
              <div className="qp-tabs">
                {['All', 'Exploration', 'Eco', 'Academic', 'Special'].map((t) => (
                  <span key={t} className={t === category.label ? 'on' : ''}>
                    {t}
                  </span>
                ))}
              </div>
              <div className="bp-grid">
                <div className="bp-tile">
                  <BadgeArt badge={badge} src={src} size={64} />
                  <strong>{badge.name?.trim() || 'Badge name'}</strong>
                  <small style={{ color: rarity.color }}>{rarity.label}</small>
                </div>
                <div className="bp-tile">
                  <BadgeArt badge={badge} src={src} size={64} locked secret={badge.isSecret} />
                  <strong>{badge.isSecret ? '???' : badge.name?.trim() || 'Badge name'}</strong>
                  <small>{badge.isSecret ? 'Secret badge' : requirement}</small>
                </div>
                {[0, 1, 2, 3].map((i) => (
                  <div key={i} className="bp-tile ghost">
                    <span className="bp-ghost-art" />
                    <i />
                  </div>
                ))}
              </div>
              <p className="bp-caption">Earned · not earned yet</p>
            </div>
          ) : (
            <div className="bp-unlock">
              <div className="bp-unlock-card">
                <span className="bp-unlock-kicker">Badge unlocked!</span>
                <span className="bp-glow" style={{ '--rarity': rarity.color }}>
                  <BadgeArt badge={badge} src={src} size={132} />
                </span>
                <strong>{badge.name?.trim() || 'Badge name'}</strong>
                <span className="bp-rarity" style={{ color: rarity.color }}>
                  {rarity.label} · {category.label}
                </span>
                <p>{badge.description?.trim() || requirement}</p>
                <span className="bp-btn">Awesome!</span>
              </div>
            </div>
          )}
        </div>
        {bm && <p className="preview-note">{PREVIEW_MS_NOTE}</p>}
      </div>
    </div>
  );
}
