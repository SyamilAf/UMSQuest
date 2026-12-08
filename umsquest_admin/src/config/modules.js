// Single list of admin modules, shared by the sidebar and the dashboard grid.
// Settings isn't here: it opens from the gear icon in the top bar.
// `tint` is the soft background behind each module icon.
export const MODULES = [
  { key: 'users', label: 'Users', title: 'User Management', path: '/users', icon: '👥', tint: '#eef0ff' },
  { key: 'locations', label: 'Locations', title: 'Location Management', path: '/locations', icon: '📍', tint: '#e9f8f0' },
  { key: 'tours', label: 'Campus Tours', title: 'Campus Tours', path: '/tours', icon: '🗺️', tint: '#e0f4f7' },
  { key: 'shortcuts', label: 'Campus Shortcuts', title: 'Campus Shortcuts', path: '/shortcuts', icon: '🚶', tint: '#e8f6fb' },
  { key: 'quests', label: 'Quests', title: 'Quest Management', path: '/quests', icon: '🎯', tint: '#fff6e5' },
  { key: 'rewards', label: 'Rewards', title: 'Reward Management', path: '/rewards', icon: '🎁', tint: '#ffeef0' },
  { key: 'badges', label: 'Badges', title: 'Badge Management', path: '/badges', icon: '🏅', tint: '#f4efff' },
  { key: 'titles', label: 'Titles', title: 'Title Management', path: '/titles', icon: '🎖️', tint: '#fdf3e7' },
  { key: 'leaderboard', label: 'Leaderboard', title: 'Leaderboard Management', path: '/leaderboard', icon: '🏆', tint: '#fff8e1' },
  { key: 'insights', label: 'Insights & Reports', title: 'Insights & Reports', path: '/insights', icon: '📊', tint: '#eaf4ff' },
  { key: 'notifications', label: 'Notifications', title: 'Notification Management', path: '/notifications', icon: '🔔', tint: '#fff2e8' },
];

export function moduleByPath(pathname) {
  return MODULES.find((m) => pathname.startsWith(m.path));
}
