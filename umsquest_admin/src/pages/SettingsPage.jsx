import { useEffect, useRef, useState } from 'react';
import { NavLink, Navigate, useParams } from 'react-router-dom';
import { SectionHead, SettingsIcon } from '../components/SettingsBits';
import SettingsGeneral from '../components/SettingsGeneral';
import SettingsMaintenance from '../components/SettingsMaintenance';
import SettingsSecurity from '../components/SettingsSecurity';
import SettingsAbout from '../components/SettingsAbout';
import { SETTINGS_SECTIONS, maintenancePhase, useAppStatus } from '../data/settingsData';
import { useMinuteTick } from '../data/notificationsData';

const PANELS = {
  general: SettingsGeneral,
  maintenance: SettingsMaintenance,
  security: SettingsSecurity,
  about: SettingsAbout,
};

export default function SettingsPage() {
  const { section = 'general' } = useParams();
  const [toast, setToast] = useState('');
  const { status } = useAppStatus();
  const now = useMinuteTick();
  const phase = maintenancePhase(status, new Date(now));
  const navRef = useRef(null);

  // On phones the section tabs scroll sideways: keep the open one in view.
  useEffect(() => {
    const nav = navRef.current;
    const active = nav?.querySelector('.st-nav-item.active');
    if (nav && active && nav.scrollWidth > nav.clientWidth) {
      nav.scrollTo({ left: active.offsetLeft - (nav.clientWidth - active.offsetWidth) / 2, behavior: 'smooth' });
    }
  }, [section]);

  useEffect(() => {
    if (!toast) return undefined;
    const t = setTimeout(() => setToast(''), 3200);
    return () => clearTimeout(t);
  }, [toast]);

  if (!PANELS[section]) return <Navigate to="/settings" replace />;

  return (
    <div className="st-layout">
      <nav className="st-nav" aria-label="Settings sections" ref={navRef}>
        {SETTINGS_SECTIONS.map((s) => (
          <NavLink key={s.key} to={s.key === 'general' ? '/settings' : `/settings/${s.key}`} end className={() => `st-nav-item ${section === s.key ? 'active' : ''}`}>
            <SettingsIcon name={s.key} size={18} />
            <span>{s.label}</span>
            {s.key === 'maintenance' && (phase === 'active' || phase === 'scheduled') && (
              <span className={`st-nav-flag ${phase}`}>{phase === 'active' ? 'On' : 'Soon'}</span>
            )}
          </NavLink>
        ))}
      </nav>

      <div className="st-body">
        {/* All sections stay mounted so unsaved edits survive switching tabs. */}
        {SETTINGS_SECTIONS.map((s) => {
          const Panel = PANELS[s.key];
          return (
            <div key={s.key} className="st-section" hidden={section !== s.key}>
              <SectionHead section={s} />
              <Panel onToast={setToast} />
            </div>
          );
        })}
      </div>

      {toast && (
        <div className="toast st-toast" role="status">
          {toast}
        </div>
      )}
    </div>
  );
}
