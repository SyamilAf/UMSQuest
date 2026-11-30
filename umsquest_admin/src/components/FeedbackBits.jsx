import { feedbackStatusOf } from '../data/feedbackData';

export function timeAgo(d) {
  if (!d) return '—';
  const s = Math.floor((Date.now() - d.getTime()) / 1000);
  if (s < 60) return 'just now';
  if (s < 3600) return `${Math.floor(s / 60)} min ago`;
  if (s < 86400) return `${Math.floor(s / 3600)} h ago`;
  if (s < 2 * 86400) return 'Yesterday';
  if (s < 7 * 86400) return `${Math.floor(s / 86400)} days ago`;
  return d.toLocaleDateString('en-MY', { day: 'numeric', month: 'short', year: 'numeric' });
}

export function FeedbackStatusChip({ status }) {
  const s = feedbackStatusOf(status);
  return <span className={`chip ${s.chip}`}>{s.label}</span>;
}

export function Stars({ value, size = 14 }) {
  if (value == null) return <span className="fb-no-rating">—</span>;
  return (
    <span className="fb-stars" style={{ fontSize: size }} aria-label={`${value} out of 5 stars`}>
      {'★'.repeat(value)}
      <i>{'★'.repeat(5 - value)}</i>
    </span>
  );
}
