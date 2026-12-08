import { Navigate, Route, Routes } from 'react-router-dom';
import { isFirebaseConfigured } from './firebase';
import { AuthProvider } from './auth/AuthContext';
import RequireAdmin from './auth/RequireAdmin';
import AdminLayout from './layout/AdminLayout';
import LoginPage from './pages/LoginPage';
import DashboardPage from './pages/DashboardPage';
import UsersPage from './pages/UsersPage';
import LocationsPage from './pages/LocationsPage';
import LocationFormPage from './pages/LocationFormPage';
import ToursPage from './pages/ToursPage';
import TourFormPage from './pages/TourFormPage';
import CampusPathsPage from './pages/CampusPathsPage';
import CampusPathFormPage from './pages/CampusPathFormPage';
import QuestsPage from './pages/QuestsPage';
import QuestFormPage from './pages/QuestFormPage';
import RewardsPage from './pages/RewardsPage';
import RewardFormPage from './pages/RewardFormPage';
import BadgesPage from './pages/BadgesPage';
import BadgeFormPage from './pages/BadgeFormPage';
import TitlesPage from './pages/TitlesPage';
import LeaderboardPage from './pages/LeaderboardPage';
import LeaderboardEventPage from './pages/LeaderboardEventPage';
import LeaderboardEventFormPage from './pages/LeaderboardEventFormPage';
import InsightsPage from './pages/InsightsPage';
import NotificationsPage from './pages/NotificationsPage';
import NotificationFormPage from './pages/NotificationFormPage';
import SettingsPage from './pages/SettingsPage';
import ConfigMissing from './pages/ConfigMissing';

export default function App() {
  if (!isFirebaseConfigured) return <ConfigMissing />;

  return (
    <AuthProvider>
      <Routes>
        <Route path="/login" element={<LoginPage />} />
        <Route
          element={
            <RequireAdmin>
              <AdminLayout />
            </RequireAdmin>
          }
        >
          <Route path="/dashboard" element={<DashboardPage />} />
          <Route path="/users" element={<UsersPage />} />
          <Route path="/users/:userId" element={<UsersPage />} />
          <Route path="/locations" element={<LocationsPage />} />
          <Route path="/locations/new" element={<LocationFormPage />} />
          <Route path="/locations/:locationId" element={<LocationsPage />} />
          <Route path="/locations/:locationId/edit" element={<LocationFormPage key="edit" />} />
          <Route path="/tours" element={<ToursPage />} />
          <Route path="/tours/new" element={<TourFormPage />} />
          <Route path="/tours/:tourId/edit" element={<TourFormPage key="edit" />} />
          <Route path="/tours/:tourId" element={<Navigate to="edit" replace />} />
          <Route path="/shortcuts" element={<CampusPathsPage />} />
          <Route path="/shortcuts/new" element={<CampusPathFormPage />} />
          <Route path="/shortcuts/:pathId/edit" element={<CampusPathFormPage key="edit" />} />
          <Route path="/shortcuts/:pathId" element={<Navigate to="edit" replace />} />
          <Route path="/quests" element={<QuestsPage />} />
          <Route path="/quests/new" element={<QuestFormPage />} />
          <Route path="/quests/:questId" element={<QuestsPage />} />
          <Route path="/quests/:questId/edit" element={<QuestFormPage key="edit" />} />
          <Route path="/rewards" element={<RewardsPage />} />
          <Route path="/rewards/new" element={<RewardFormPage />} />
          <Route path="/rewards/:rewardId" element={<RewardsPage />} />
          <Route path="/rewards/:rewardId/edit" element={<RewardFormPage key="edit" />} />
          <Route path="/badges" element={<BadgesPage />} />
          <Route path="/badges/new" element={<BadgeFormPage />} />
          <Route path="/badges/:badgeId" element={<BadgesPage />} />
          <Route path="/badges/:badgeId/edit" element={<BadgeFormPage key="edit" />} />
          <Route path="/titles" element={<TitlesPage />} />
          <Route path="/leaderboard" element={<LeaderboardPage />} />
          <Route path="/leaderboard/player/:userId" element={<LeaderboardPage />} />
          <Route path="/leaderboard/events/new" element={<LeaderboardEventFormPage />} />
          <Route path="/leaderboard/events/:eventId" element={<LeaderboardEventPage />} />
          <Route path="/leaderboard/events/:eventId/player/:userId" element={<LeaderboardEventPage />} />
          <Route path="/leaderboard/events/:eventId/edit" element={<LeaderboardEventFormPage key="edit" />} />
          <Route path="/notifications" element={<NotificationsPage />} />
          <Route path="/notifications/new" element={<NotificationFormPage />} />
          <Route path="/notifications/:notifId" element={<NotificationsPage />} />
          <Route path="/notifications/:notifId/edit" element={<NotificationFormPage key="edit" />} />
          <Route path="/insights" element={<InsightsPage />} />
          <Route path="/insights/feedback/:feedbackId" element={<InsightsPage />} />
          {/* Feedback and Reports are now part of Insights & Reports. */}
          <Route path="/feedback/*" element={<Navigate to="/insights?tab=feedback&status=New" replace />} />
          <Route path="/reports/*" element={<Navigate to="/insights" replace />} />
          <Route path="/settings" element={<SettingsPage />} />
          <Route path="/settings/:section" element={<SettingsPage />} />
        </Route>
        <Route path="*" element={<Navigate to="/dashboard" replace />} />
      </Routes>
    </AuthProvider>
  );
}
