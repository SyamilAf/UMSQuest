import { imageSrc } from '../data/locationsData';
import { QUEST_STATUS_LABEL, questCategoryOf, typeOf } from '../data/questsData';

export function QuestStatusChip({ status }) {
  const cls = status === 'active' ? 'chip-ok' : status === 'draft' ? 'chip-warn' : 'chip-muted';
  return <span className={`chip ${cls}`}>{QUEST_STATUS_LABEL[status] ?? status}</span>;
}

export function EligibilityChip({ studentOnly }) {
  return studentOnly ? <span className="chip chip-student">Student Only</span> : <span className="chip chip-muted">All Users</span>;
}

/** Shown next to the status when a published quest is outside its dates. */
export function AvailabilityChip({ availability }) {
  if (availability === 'scheduled') return <span className="chip chip-tag">Starts later</span>;
  if (availability === 'ended') return <span className="chip chip-muted">Ended</span>;
  return null;
}

export function QuestTypeLabel({ mode }) {
  const t = typeOf(mode);
  return (
    <>
      {t.icon} {t.label}
    </>
  );
}

/** Cover thumbnail, or the type icon on a soft tile when there's no photo. */
export function QuestThumb({ quest, size = 72, src }) {
  const image = src ?? imageSrc(quest.coverThumb);
  const icon = quest.category ? questCategoryOf(quest.category).icon : typeOf(quest.mode).icon;
  return (
    <span className="loc-thumb quest-thumb" style={{ width: size, height: size, fontSize: Math.round(size * 0.42) }}>
      {image ? <img src={image} alt="" /> : <span aria-hidden>{icon}</span>}
    </span>
  );
}

/** Quests unlocked by a Challenge Access reward. */
export function RewardLockChip({ quest }) {
  return quest.requiresRewardId ? <span className="chip chip-tag">🔓 Reward-only</span> : null;
}
