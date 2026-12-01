import React, { createContext, useCallback, useContext, useEffect, useState } from 'react';
import { getUserToken, setUserToken, userApi } from '../api/userClient';
import { useApp } from './AppContext';
import type { UserPrincipal } from '../types';

interface UserContextValue {
  loading: boolean;
  principal: UserPrincipal | null;
  refreshUserAuth: () => Promise<void>;
  userLogout: () => Promise<void>;
}

const UserContext = createContext<UserContextValue | null>(null);

export const UserProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const { toast } = useApp();
  const [loading, setLoading] = useState(true);
  const [principal, setPrincipal] = useState<UserPrincipal | null>(null);

  const refreshUserAuth = useCallback(async () => {
    if (!getUserToken()) {
      setPrincipal(null);
      setLoading(false);
      return;
    }
    try {
      const res = await userApi.me();
      setPrincipal(res.principal);
    } catch {
      setUserToken('');
      setPrincipal(null);
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void refreshUserAuth();
  }, [refreshUserAuth]);

  const userLogout = useCallback(async () => {
    try {
      await userApi.logout();
    } catch {
      // ignore logout transport error
    }
    setUserToken('');
    setPrincipal(null);
    toast('已退出用户面板', 'info');
  }, [toast]);

  return (
    <UserContext.Provider
      value={{
        loading,
        principal,
        refreshUserAuth,
        userLogout,
      }}
    >
      {children}
    </UserContext.Provider>
  );
};

export function useUser(): UserContextValue {
  const ctx = useContext(UserContext);
  if (!ctx) throw new Error('useUser must be used within UserProvider');
  return ctx;
}
