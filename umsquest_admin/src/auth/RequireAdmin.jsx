import { Navigate, useLocation } from 'react-router-dom';
import { useAuth } from './AuthContext';
import FullPageLoader from '../components/FullPageLoader';

/** Route guard: only verified admins get past this. */
export default function RequireAdmin({ children }) {
  const { isAdmin, loading } = useAuth();
  const location = useLocation();

  if (loading) return <FullPageLoader label="Checking admin access..." />;
  if (!isAdmin) return <Navigate to="/login" replace state={{ from: location }} />;
  return children;
}
