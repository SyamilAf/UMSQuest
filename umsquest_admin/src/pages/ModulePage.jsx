import { Link } from 'react-router-dom';

// Placeholder shown for each module until that module is built.
export default function ModulePage({ module }) {
  return (
    <div className="panel module-placeholder">
      <span className="module-icon big" style={{ background: module.tint }}>
        {module.icon}
      </span>
      <h2>{module.title}</h2>
      <p>Coming in the next stage.</p>
      <Link to="/dashboard" className="panel-link">
        ← Back to dashboard
      </Link>
    </div>
  );
}
