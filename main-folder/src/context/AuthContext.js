import React, { createContext, useContext, useState, useEffect, useCallback } from 'react';
import api from '../api/axios';
import { forgetEverything, load, problem } from '../data/cache';

const AuthContext = createContext(null);

function persistUser(session) {
  localStorage.setItem('token', session.token);
  localStorage.setItem('userId', session.id);
  localStorage.setItem('email', session.email || '');
  if (session.firstName) localStorage.setItem('firstName', session.firstName);
  else localStorage.removeItem('firstName');
}

function clearStoredUser() {
  localStorage.removeItem('token');
  localStorage.removeItem('userId');
  localStorage.removeItem('email');
  localStorage.removeItem('firstName');
  localStorage.removeItem('username');
}

function storedUser() {
  const token = localStorage.getItem('token');
  const id = localStorage.getItem('userId');
  if (!token || !id) return null;
  return { id, token, email: localStorage.getItem('email') || '', firstName: localStorage.getItem('firstName') || '', username: '' };
}

function userFromApi(userId, token, u) {
  return {
    id: userId,
    token,
    email: u.email || '',
    firstName: u.firstName || '',
    username: u.username || '',
  };
}

export const useAuth = () => {
  const context = useContext(AuthContext);
  if (!context) {
    throw new Error('useAuth must be used within AuthProvider');
  }
  return context;
};

export const AuthProvider = ({ children }) => {
  const [user, setUser] = useState(storedUser);

  const clearSession = useCallback(() => {
    // First, while we still know whose copies they are.
    forgetEverything();
    clearStoredUser();
    setUser(null);
  }, []);

  useEffect(() => {
    const onSessionExpired = () => clearSession();
    window.addEventListener('auth:session-expired', onSessionExpired);
    return () => window.removeEventListener('auth:session-expired', onSessionExpired);
  }, [clearSession]);

  // The last session opens at once. A server that's asleep or out of reach never signs you out.
  useEffect(() => {
    const session = storedUser();
    if (!session) return;
    // Signed out, or someone else signed in, while it was on its way: not the answer any more.
    const current = () => { const now = storedUser(); return now?.id === session.id && now.token === session.token; };
    // The same copy the pages use (`useProfile`), so it's asked for once.
    load('profile', () => api.get(`/users/getUser/${session.id}`).then((r) => r.data.found), { keep: true }).then((found) => {
      if (!current()) return;
      if (found) {
        const fresh = userFromApi(session.id, session.token, found);
        persistUser(fresh);
        setUser(fresh);
      } else if (problem('profile')?.response?.status === 404) clearSession();
    });
  }, [clearSession]);

  /** After changing your name, or your password (which ends the old session). */
  const update = useCallback((change) => {
    setUser((now) => {
      const next = { ...now, ...change };
      persistUser(next);
      return next;
    });
  }, []);

  const applySession = (userId, token, profile = {}) => {
    const session = {
      id: userId,
      token,
      email: profile.email || '',
      firstName: profile.firstName || '',
      username: profile.username || '',
    };
    persistUser(session);
    setUser(session);
    return session;
  };

  const login = async (credentials) => {
    try {
      const response = await api.post('/users/login', credentials);
      if (response.data.status === 200 && response.data.token) {
        applySession(response.data.userId, response.data.token, {
          email: response.data.email || credentials.email,
          firstName: response.data.firstName,
        });
        return { success: true };
      }
      return { success: false, message: response.data.message || 'Login failed' };
    } catch (error) {
      return {
        success: false,
        message:
          error.response?.data?.message ||
          error.response?.data?.err?.message ||
          'Invalid email or password',
      };
    }
  };

  const register = async (userData) => {
    try {
      const response = await api.post('/users/signup', userData);
      if (response.data.status === 200) {
        return { success: true };
      }
      return { success: false, message: response.data.err || response.data.message || 'Registration failed' };
    } catch (error) {
      const data = error.response?.data;
      return {
        success: false,
        message:
          (typeof data?.err === 'string' ? data.err : data?.err?.message) ||
          data?.message ||
          error.message ||
          'Registration failed',
      };
    }
  };

  // At once, even with the server asleep: it keeps no session to end.
  const logout = clearSession;

  const loginWithGoogle = async (idToken) => {
    try {
      const response = await api.post('/users/google', { idToken });
      if (response.data.success && response.data.token) {
        applySession(response.data.userId, response.data.token, {
          email: response.data.email,
          firstName: response.data.firstName,
          username: response.data.username,
        });
        return { success: true };
      }
      return { success: false, message: response.data.message || 'Google sign-in failed' };
    } catch (error) {
      return {
        success: false,
        message: error.response?.data?.message || 'Google sign-in failed',
      };
    }
  };

  const value = {
    user,
    isAuthenticated: Boolean(user),
    login,
    loginWithGoogle,
    register,
    logout,
    clearSession,
    update,
  };

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
};
