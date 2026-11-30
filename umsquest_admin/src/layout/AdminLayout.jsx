import { useEffect, useState } from 'react';
import { Link, NavLink, Outlet, useLocation, useNavigate } from 'react-router-dom';
import { useAuth } from '../auth/AuthContext';
import { MODULES, moduleByPath } from '../config/modules';
import { useNewFeedback } from '../data/dashboardData';
import { useEventAutomation } from '../data/leaderboardEventEngine';
import { maintenancePhase, useAppStatus, useGeneralSettings } from '../data/settingsData';
import { useMinuteTick } from '../data/notificationsData';
import { SettingsIcon } from '../components/SettingsBits';

const NAV = [{ key: 'dashboard', label: 'Dashboard', path: '/dashboard' }, ...MODULES];

function todayLabel(timeZone) {
  const opts = { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' };
  try {
    return new Date().toLocaleDateString('en-MY', { ...opts, timeZone });
  } catch {
    return new Date().toLocaleDateString('en-MY', opts);
  }
}

export default function AdminLayout() {
  const { user, logout } = useAuth();
  // Keeps seasonal leaderboard standings fresh and closes events as they end.
  useEventAutomation(user?.uid);
  const navigate = useNavigate();
  const location = useLocation();
  const [menuOpen, setMenuOpen] = useState(false);
  const [signingOut, setSigningOut] = useState(false);
  const newFeedback = useNewFeedback();
  const unread = newFeedback.docs.length;
  const { general } = useGeneralSettings();
  const { status } = useAppStatus();
  const now = useMinuteTick();
  const maintenance = maintenancePhase(status, new Date(now));

  // Close the mobile menu whenever the page changes.
  useEffect(() => setMenuOpen(false), [location.pathname]);

  const current = moduleByPath(location.pathname);
  const onSettings = location.pathname.startsWith('/settings');
  const pageTitle = onSettings ? 'Settings' : current ? current.title : 'Admin Dashboard';

  async function handleLogout() {
    setSigningOut(true);
    await logout();
    navigate('/login', { replace: true });
  }

  return (
    <div className={`admin-shell ${menuOpen ? 'menu-open' : ''}`}>
      <aside className="sidebar">
        <div className="sidebar-brand">
          <span className="sidebar-logo">🧭</span>
          <div>
            <strong>{general.appName}</strong>
            <span>Admin Portal</span>
          </div>
        </div>

        <nav className="sidebar-nav">
          {NAV.map((item) => (
            <NavLink
              key={item.key}
              to={item.path}
              className={({ isActive }) => `nav-item ${isActive ? 'active' : ''}`}
            >
              <span className="nav-dot" />
              {item.label}
              {item.key === 'insights' && unread > 0 && <span className="nav-count">{unread}</span>}
            </NavLink>
          ))}
        </nav>

        <div className="sidebar-footer">
          <div className="signed-in">
            <span>Signed in as</span>
            <strong title={user?.email}>{user?.email}</strong>
          </div>
          <button className="logout-btn" onClick={handleLogout} disabled={signingOut}>
            <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden>
              <path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4" />
              <path d="m16 17 5-5-5-5" />
              <path d="M21 12H9" />
            </svg>
            {signingOut ? 'Signing out...' : 'Log Out'}
          </button>
        </div>
      </aside>

      <button className="sidebar-backdrop" aria-label="Close menu" onClick={() => setMenuOpen(false)} />

      <div className="admin-main">
        <header className="topbar">
          <button className="menu-btn" aria-label="Open menu" onClick={() => setMenuOpen(true)}>
            ☰
          </button>
          <div className="topbar-title">
            <span className="topbar-eyebrow">{todayLabel(general.timeZone)}</span>
            <h1>{pageTitle}</h1>
          </div>
          {(maintenance === 'active' || maintenance === 'scheduled') && (
            <Link
              to="/settings/maintenance"
              className={`mt-pill ${maintenance}`}
              title={maintenance === 'active' ? 'Players are locked out of the app' : 'Maintenance is scheduled'}
            >
              <SettingsIcon name="maintenance" size={16} />
              <span>{maintenance === 'active' ? 'Maintenance on' : 'Maintenance scheduled'}</span>
            </Link>
          )}
          <Link to="/insights?tab=feedback&status=New" className="bell" aria-label={`${unread} new feedback`}>
            <svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
              <path d="M6 8a6 6 0 1 1 12 0c0 7 3 9 3 9H3s3-2 3-9" />
              <path d="M10.3 21a1.94 1.94 0 0 0 3.4 0" />
            </svg>
            {unread > 0 && <span className="bell-badge">{unread > 99 ? '99+' : unread}</span>}
          </Link>
          <Link to="/settings" className={`bell ${onSettings ? 'active' : ''}`} aria-label="Settings" title="Settings">
            <SettingsIcon name="gear" size={20} />
          </Link>
        </header>

        <main className="admin-content">
          <Outlet />
        </main>
      </div>
    </div>
  );
}
