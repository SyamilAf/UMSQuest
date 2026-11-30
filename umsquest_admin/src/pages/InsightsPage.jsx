import { useParams, useSearchParams } from 'react-router-dom';
import FeedbackPanel from '../components/FeedbackPanel';
import InsightsAnalytics from '../components/InsightsAnalytics';
import InsightsOverview from '../components/InsightsOverview';

// Insights & Reports: Overview, Feedback, Analytics & Reports.
const TABS = [
  { key: 'overview', label: 'Overview', icon: '🧭', ready: true },
  { key: 'feedback', label: 'Feedback', icon: '💬', ready: true },
  { key: 'analytics', label: 'Analytics & Reports', icon: '📈', ready: true },
];

export default function InsightsPage() {
  const { feedbackId } = useParams();
  const [params, setParams] = useSearchParams();
  const requested = TABS.find((t) => t.key === params.get('tab') && t.ready);
  // A feedback item's side panel always opens over the Feedback tab.
  const tab = feedbackId ? 'feedback' : requested?.key ?? 'overview';

  function switchTab(key) {
    const next = new URLSearchParams();
    if (key !== 'overview') next.set('tab', key);
    setParams(next, { replace: true });
  }

  return (
    <div className="page-stack">
      <div className="segmented full lb-board-tabs" role="tablist">
        {TABS.map((t) => (
          <button
            key={t.key}
            type="button"
            role="tab"
            aria-selected={tab === t.key}
            className={tab === t.key ? 'on' : ''}
            disabled={!t.ready}
            title={t.ready ? undefined : 'Coming in the next stage'}
            onClick={() => switchTab(t.key)}
          >
            {t.icon} {t.label}
          </button>
        ))}
      </div>

      {tab === 'overview' && <InsightsOverview />}
      {tab === 'feedback' && <FeedbackPanel />}
      {tab === 'analytics' && <InsightsAnalytics />}
    </div>
  );
}
