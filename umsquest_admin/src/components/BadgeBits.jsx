import { LEGACY_ICON_EMOJI, badgeThumbSrc, rarityOf } from '../data/badgesData';

const STATUS_LABEL = { active: 'Active', draft: 'Draft', inactive: 'Inactive' };

export function BadgeStatusChip({ status }) {
  const cls = status === 'active' ? 'chip-ok' : status === 'draft' ? 'chip-warn' : 'chip-muted';
  return <span className={`chip ${cls}`}>{STATUS_LABEL[status] ?? status}</span>;
}

export function RarityChip({ rarity }) {
  const r = rarityOf(rarity);
  return (
    <span className="chip rarity-chip" style={{ '--rarity': r.color }}>
      {r.label}
    </span>
  );
}

/**
 * The badge as players see it: its art inside a ring in the rarity colour.
 * locked: greyed out with a lock, like before it's earned (secret badges
 * show "?" instead of their art).
 */
export function BadgeArt({ badge, src, size = 64, locked = false, secret = false }) {
  const r = rarityOf(badge.rarity);
  const image = src ?? badgeThumbSrc(badge);
  const hidden = locked && secret;
  return (
    <span
      className={`badge-art ${locked ? 'locked' : ''} rarity-${badge.rarity ?? 'common'}`}
      style={{ width: size, height: size, '--rarity': r.color, fontSize: Math.round(size * 0.42) }}
    >
      {hidden ? (
        <span className="badge-secret">?</span>
      ) : image ? (
        <img src={image} alt="" />
      ) : (
        <span aria-hidden>{LEGACY_ICON_EMOJI[badge.icon] ?? '🏅'}</span>
      )}
      {locked && !hidden && <i className="badge-lock">🔒</i>}
    </span>
  );
}
