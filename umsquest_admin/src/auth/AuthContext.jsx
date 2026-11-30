import { createContext, useCallback, useContext, useEffect, useRef, useState } from 'react';
import {
  browserLocalPersistence,
  browserSessionPersistence,
  onAuthStateChanged,
  setPersistence,
  signInWithEmailAndPassword,
  signOut,
} from 'firebase/auth';
import { doc, getDoc } from 'firebase/firestore';
import { auth, db } from '../firebase';
import { AdminVerificationError, NotAdminError } from './errors';

const AuthContext = createContext(null);

/**
 * The admin check. No email or password lives in this code: Firebase Auth
 * verifies the credentials, then we read the signed-in user's own
 * users/{uid} document and require role === "admin".
 * Firestore security rules enforce the same check on every admin write,
 * so this function only decides what the UI shows.
 */
async function fetchIsAdmin(uid) {
  const snapshot = await getDoc(doc(db, 'users', uid));
  return snapshot.exists() && snapshot.data().role === 'admin';
}

export function AuthProvider({ children }) {
  const [user, setUser] = useState(null);
  const [isAdmin, setIsAdmin] = useState(false);
  const [loading, setLoading] = useState(true);
  // While login() is running it owns the state; the listener must not race it.
  const loginInFlight = useRef(false);

  useEffect(() => {
    const unsubscribe = onAuthStateChanged(auth, async (firebaseUser) => {
      if (loginInFlight.current) return;

      if (!firebaseUser) {
        setUser(null);
        setIsAdmin(false);
        setLoading(false);
        return;
      }

      // A remembered session was restored: re-check the role every time,
      // so an admin who was demoted loses access on next load.
      try {
        const admin = await fetchIsAdmin(firebaseUser.uid);
        if (admin) {
          setUser(firebaseUser);
          setIsAdmin(true);
        } else {
          await signOut(auth);
          setUser(null);
          setIsAdmin(false);
        }
      } catch {
        await signOut(auth);
        setUser(null);
        setIsAdmin(false);
      } finally {
        setLoading(false);
      }
    });
    return unsubscribe;
  }, []);

  const login = useCallback(async (email, password, remember) => {
    loginInFlight.current = true;
    try {
      // "Remember this device": keep the session after the browser closes,
      // otherwise end it when the tab/browser is closed.
      await setPersistence(auth, remember ? browserLocalPersistence : browserSessionPersistence);
      const credential = await signInWithEmailAndPassword(auth, email.trim(), password);

      let admin;
      try {
        admin = await fetchIsAdmin(credential.user.uid);
      } catch (error) {
        await signOut(auth);
        throw new AdminVerificationError(error);
      }

      if (!admin) {
        await signOut(auth);
        throw new NotAdminError();
      }

      setUser(credential.user);
      setIsAdmin(true);
      setLoading(false);
    } finally {
      loginInFlight.current = false;
    }
  }, []);

  const logout = useCallback(async () => {
    await signOut(auth);
    setUser(null);
    setIsAdmin(false);
  }, []);

  return (
    <AuthContext.Provider value={{ user, isAdmin, loading, login, logout }}>
      {children}
    </AuthContext.Provider>
  );
}

export function useAuth() {
  const context = useContext(AuthContext);
  if (!context) throw new Error('useAuth must be used inside <AuthProvider>');
  return context;
}
