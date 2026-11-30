import { useState } from 'react';
import { Navigate, useLocation, useNavigate } from 'react-router-dom';
import { useAuth } from '../auth/AuthContext';
import { AdminVerificationError, NotAdminError } from '../auth/errors';
import FullPageLoader from '../components/FullPageLoader';

function messageFor(error) {
  if (error instanceof NotAdminError) {
    return 'Access denied. This account is not registered as an administrator.';
  }
  if (error instanceof AdminVerificationError) {
    return 'Signed in, but admin access could not be verified. Check your connection and try again.';
  }
  switch (error?.code) {
    case 'auth/invalid-credential':
    case 'auth/wrong-password':
    case 'auth/user-not-found':
      return 'Incorrect email or password.';
    case 'auth/invalid-email':
      return 'Please enter a valid email address.';
    case 'auth/user-disabled':
      return 'This account has been disabled.';
    case 'auth/too-many-requests':
      return 'Too many failed attempts. Please wait a moment and try again.';
    case 'auth/network-request-failed':
      return 'Network error. Check your internet connection.';
    default:
      return 'Login failed. Please try again.';
  }
}

const FEATURES = [
  { icon: '👥', title: 'Users', caption: 'Students & visitors' },
  { icon: '🗺️', title: 'Quests', caption: 'Locations & rewards' },
  { icon: '📊', title: 'Live Reports', caption: 'Feedback & activity' },
];

export default function LoginPage() {
  const { isAdmin, loading, login } = useAuth();
  const navigate = useNavigate();
  const location = useLocation();

  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const [remember, setRemember] = useState(true);
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState('');

  if (loading) return <FullPageLoader label="Checking session..." />;
  if (isAdmin) return <Navigate to="/dashboard" replace />;

  async function handleSubmit(event) {
    event.preventDefault();
    if (!email.trim() || !password) {
      setError('Please enter your admin email and password.');
      return;
    }
    setError('');
    setSubmitting(true);
    try {
      await login(email, password, remember);
      const target = location.state?.from?.pathname ?? '/dashboard';
      navigate(target, { replace: true });
    } catch (err) {
      setError(messageFor(err));
      setPassword('');
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <div className="login-shell">
      <section className="brand-panel">
        <div className="brand-logo">
          <span className="brand-mark">UQ</span>
          <span className="brand-name">UMSQuest</span>
        </div>

        <div className="brand-copy">
          <p className="brand-eyebrow">Admin Web Portal</p>
          <h1>Control Center for Campus Quest Operations</h1>
          <p className="brand-sub">
            Manage quests, locations, badges, rewards and announcements for every UMSQuest player
            from one place.
          </p>
        </div>

        <div className="brand-tiles">
          {FEATURES.map((f) => (
            <div className="brand-tile" key={f.title}>
              <span className="tile-icon">{f.icon}</span>
              <strong>{f.title}</strong>
              <span>{f.caption}</span>
            </div>
          ))}
        </div>
      </section>

      <section className="form-panel">
        <form className="login-card" onSubmit={handleSubmit} noValidate>
          <div className="login-header">
            <span className="lock-badge">🔒</span>
            <h2>Administrator Login</h2>
            <p>Sign in with your admin account to continue.</p>
          </div>

          {error && (
            <div className="form-error" role="alert">
              {error}
            </div>
          )}

          <label className="field">
            <span>Admin email</span>
            <input
              type="email"
              autoComplete="username"
              placeholder="admin@ums.edu.my"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              disabled={submitting}
              autoFocus
            />
          </label>

          <label className="field">
            <span>Password</span>
            <div className="password-wrap">
              <input
                type={showPassword ? 'text' : 'password'}
                autoComplete="current-password"
                placeholder="Enter your password"
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                disabled={submitting}
              />
              <button
                type="button"
                className="toggle-visibility"
                onClick={() => setShowPassword((v) => !v)}
                aria-label={showPassword ? 'Hide password' : 'Show password'}
              >
                {showPassword ? 'Hide' : 'Show'}
              </button>
            </div>
          </label>

          <label className="remember">
            <input
              type="checkbox"
              checked={remember}
              onChange={(e) => setRemember(e.target.checked)}
              disabled={submitting}
            />
            <span>Remember this device</span>
          </label>

          <button type="submit" className="primary-btn" disabled={submitting}>
            {submitting ? 'Verifying...' : 'Login to Admin Dashboard'}
          </button>

          <p className="login-footnote">
            Access is restricted to UMSQuest administrators. All sign-ins are verified by Firebase.
          </p>
        </form>
      </section>
    </div>
  );
}
