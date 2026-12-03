import { useMemo, useState } from 'react';
import { useNavigate, useParams } from 'react-router-dom';
import Avatar from '../components/Avatar';
import ClearGuestsDialog from '../components/ClearGuestsDialog';
import UserDetailDrawer from '../components/UserDetailDrawer';
import { useAuth } from '../auth/AuthContext';
import { StatusChip, TypeChip } from '../components/UserChips';
import { useUsers } from '../data/usersData';

const PAGE_SIZE = 25;
const fmt = (n) => n.toLocaleString('en-MY');

const TYPE_FILTERS = [
  { value: 'all', label: 'All' },
  { value: 'student', label: 'Students' },
  { value: 'external', label: 'External' },
  { value: 'guest', label: 'Guests' },
];
const STATUS_FILTERS = [
  { value: 'all', label: 'Any status' },
  { value: 'active', label: 'Active' },
  { value: 'suspended', label: 'Suspended' },
];
const EMAIL_FILTERS = [
  { value: 'all', label: 'Any email status' },
  { value: 'verified', label: 'Email verified' },
  { value: 'pending', label: 'Email pending' },
];

function Segmented({ options, value, onChange }) {
  return (
    <div className="segmented" role="tablist">
      {options.map((o) => (
        <button
          key={o.value}
          type="button"
          role="tab"
          aria-selected={value === o.value}
          className={value === o.value ? 'on' : ''}
          onClick={() => onChange(o.value)}
        >
          {o.label}
        </button>
      ))}
    </div>
  );
}

export default function UsersPage() {
  const { userId } = useParams();
  const navigate = useNavigate();
  const { users, loading, error } = useUsers();
  const { user: admin } = useAuth();
  const [clearing, setClearing] = useState(false);

  const [search, setSearch] = useState('');
  const [type, setType] = useState('all');
  const [status, setStatus] = useState('all');
  const [emailStatus, setEmailStatus] = useState('all');
  const [visible, setVisible] = useState(PAGE_SIZE);

  const counts = useMemo(() => {
    const live = users.filter((u) => u.accountStatus !== 'deleted');
    return {
      total: live.length,
      students: live.filter((u) => u.userType === 'student').length,
      // External = registered visitors; guests are counted on their own.
      external: live.filter((u) => u.userType === 'external' && !u.isGuest).length,
      guests: live.filter((u) => u.isGuest).length,
      suspended: live.filter((u) => u.accountStatus === 'suspended').length,
    };
  }, [users]);

  const filtered = useMemo(() => {
    const term = search.trim().toLowerCase();
    return users.filter((u) => {
      if (type === 'guest' && !u.isGuest) return false;
      if (type === 'student' && u.userType !== 'student') return false;
      if (type === 'external' && (u.userType !== 'external' || u.isGuest)) return false;
      if (status === 'active' && u.accountStatus === 'suspended') return false;
      if (status === 'suspended' && u.accountStatus !== 'suspended') return false;
      if (emailStatus !== 'all' && u.emailVerificationStatus !== emailStatus) return false;
      if (!term) return true;
      return (
        u.displayName.toLowerCase().includes(term) ||
        u.email.toLowerCase().includes(term) ||
        (u.studentId ?? '').toLowerCase().includes(term)
      );
    });
  }, [users, search, type, status, emailStatus]);

  const resetPaging = (setter) => (value) => {
    setter(value);
    setVisible(PAGE_SIZE);
  };

  const selected = userId ? users.find((u) => u.id === userId) : null;
  const filtersActive = search || type !== 'all' || status !== 'all' || emailStatus !== 'all';

  return (
    <div className="page-stack">
      <section className="stat-grid five">
        <div className="stat-card static">
          <span className="stat-icon">👥</span>
          <span className="stat-label">Total Users</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.total)}</strong>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">🎓</span>
          <span className="stat-label">Students</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.students)}</strong>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">🧳</span>
          <span className="stat-label">External Users</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.external)}</strong>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">🎮</span>
          <span className="stat-label">Guests</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.guests)}</strong>
        </div>
        <div className="stat-card static">
          <span className="stat-icon">⛔</span>
          <span className="stat-label">Suspended</span>
          <strong className="stat-value">{loading ? '—' : fmt(counts.suspended)}</strong>
        </div>
      </section>

      <section className="panel">
        <div className="panel-head">
          <h3>User Directory</h3>
          <div className="lb-head-actions">
            {!loading && users.some((u) => u.isGuest) && (
              <button type="button" className="btn btn-ghost-danger" onClick={() => setClearing(true)}>
                Clear inactive guests
              </button>
            )}
            {!loading && (
              <span className="pill">
                {filtersActive ? `${fmt(filtered.length)} of ${fmt(users.length)}` : fmt(users.length)}
              </span>
            )}
          </div>
        </div>

        <div className="toolbar">
          <label className="search-box">
            <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" aria-hidden>
              <circle cx="11" cy="11" r="7" />
              <path d="m20 20-3.5-3.5" />
            </svg>
            <input
              type="search"
              placeholder="Search name, email or student ID"
              value={search}
              onChange={(e) => resetPaging(setSearch)(e.target.value)}
            />
          </label>
          <div className="toolbar-filters">
            <Segmented options={TYPE_FILTERS} value={type} onChange={resetPaging(setType)} />
            <select className="select" value={status} onChange={(e) => resetPaging(setStatus)(e.target.value)}>
              {STATUS_FILTERS.map((o) => (
                <option key={o.value} value={o.value}>
                  {o.label}
                </option>
              ))}
            </select>
            <select className="select" value={emailStatus} onChange={(e) => resetPaging(setEmailStatus)(e.target.value)}>
              {EMAIL_FILTERS.map((o) => (
                <option key={o.value} value={o.value}>
                  {o.label}
                </option>
              ))}
            </select>
          </div>
        </div>

        {error ? (
          <p className="empty">Could not load users ({error.code}). Check that the Firestore rules are published.</p>
        ) : loading ? (
          <p className="empty">Loading users…</p>
        ) : filtered.length === 0 ? (
          <p className="empty">{users.length === 0 ? 'No users have registered yet.' : 'No users match these filters.'}</p>
        ) : (
          <>
            <ul className="user-list">
              {filtered.slice(0, visible).map((u) => (
                <li key={u.id}>
                  <button
                    type="button"
                    className={`user-row ${u.id === userId ? 'selected' : ''}`}
                    onClick={() => navigate(`/users/${u.id}`)}
                  >
                    <Avatar name={u.displayName} photoBase64={u.photoBase64} size={42} />
                    <span className="user-row-name">{u.displayName}</span>
                    <span className="user-row-tags">
                      <TypeChip type={u.userType} guest={u.isGuest} />
                      {(u.accountStatus === 'suspended' || u.accountStatus === 'deleted') && (
                        <StatusChip status={u.accountStatus} />
                      )}
                    </span>
                    <span className="module-arrow">›</span>
                  </button>
                </li>
              ))}
            </ul>
            {visible < filtered.length && (
              <button type="button" className="show-more" onClick={() => setVisible((v) => v + PAGE_SIZE)}>
                Show more ({fmt(filtered.length - visible)} left)
              </button>
            )}
          </>
        )}
      </section>

      {clearing && <ClearGuestsDialog users={users} adminId={admin?.uid ?? null} onClose={() => setClearing(false)} />}

      {userId && (
        <UserDetailDrawer
          userId={userId}
          user={selected}
          usersLoading={loading}
          onClose={() => navigate('/users')}
        />
      )}
    </div>
  );
}
