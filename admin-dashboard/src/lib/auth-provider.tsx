"use client";

import React, {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
} from "react";
import { useQueryClient } from "@tanstack/react-query";
import { toast } from "sonner";
import {
  AuthApiError,
  clearAccessToken,
  getAccessToken,
  getApiBaseUrl,
  resolveAdminSession,
  readAuthPayload,
  setAccessToken,
  type AdminSession,
  type AuthPayload,
} from "./auth-session";

type AuthStatus = "checking" | "anonymous" | "authenticated" | "unavailable" | "signing-out";

interface AuthContextValue {
  status: AuthStatus;
  session: AdminSession | null;
  errorMessage: string | null;
  signIn: (email: string, password: string) => Promise<void>;
  changePassword: (currentPassword: string, newPassword: string) => Promise<void>;
  signOut: () => Promise<void>;
}

interface AuthState {
  status: AuthStatus;
  session: AdminSession | null;
  errorMessage: string | null;
}

const AuthContext = createContext<AuthContextValue | null>(null);

export function AuthProvider({ children }: { children: React.ReactNode }) {
  const [state, setState] = useState<AuthState>({
    status: "checking",
    session: null,
    errorMessage: null,
  });
  const queryClient = useQueryClient();
  const refreshPromise = useRef<Promise<AdminSession | null> | null>(null);
  const apiBaseUrl = getApiBaseUrl();

  const refreshSession = useCallback(async (): Promise<AdminSession | null> => {
    if (refreshPromise.current) return refreshPromise.current;
    const request = (async () => {
      try {
        const response = await fetch(`${apiBaseUrl}/auth/refresh`, {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: "{}",
          credentials: "include",
          cache: "no-store",
        });
        if (response.status === 401 || response.status === 403) {
          clearAccessToken();
          return null;
        }
        if (!response.ok) {
          throw new AuthApiError(
            `Auth/Gateway trả về lỗi HTTP ${response.status}.`,
            response.status,
          );
        }

        const payload = readAuthPayload(await response.json()) as AuthPayload;
        if (typeof payload.accessToken !== "string") {
          throw new AuthApiError("Phản hồi khôi phục phiên không hợp lệ.");
        }
        setAccessToken(payload.accessToken);
        return await resolveAdminSession(payload);
      } catch (error) {
        if (error instanceof TypeError) {
          throw new AuthApiError("Không thể kết nối Auth/Gateway. Hãy kiểm tra server và thử lại.");
        }
        throw error;
      }
    })();

    refreshPromise.current = request;
    try {
      return await request;
    } finally {
      refreshPromise.current = null;
    }
  }, [apiBaseUrl]);

  const acceptSession = useCallback(
    (session: AdminSession) => {
      setState({ status: "authenticated", session, errorMessage: null });
      if (session.profileWarning) toast.warning(session.profileWarning);
    },
    [],
  );

  useEffect(() => {
    let active = true;
    if (new URLSearchParams(window.location.search).get("logout") === "unconfirmed") {
      clearAccessToken();
      void Promise.resolve().then(() => {
        if (!active) return;
        setState({
          status: "unavailable",
          session: null,
          errorMessage:
            "Auth/Gateway chưa xác nhận đăng xuất; phiên trên máy chủ có thể vẫn còn. Hãy đăng nhập lại khi dịch vụ hoạt động.",
        });
      });
      return () => {
        active = false;
      };
    }

    void refreshSession()
      .then((session) => {
        if (!active) return;
        if (session) acceptSession(session);
        else setState({ status: "anonymous", session: null, errorMessage: null });
      })
      .catch((error: unknown) => {
        if (!active) return;
        clearAccessToken();
        setState({
          status: "unavailable",
          session: null,
          errorMessage:
            error instanceof Error
              ? error.message
              : "Không thể xác minh phiên đăng nhập với Auth/Gateway.",
        });
      });

    return () => {
      active = false;
    };
  }, [acceptSession, refreshSession]);

  const renewSession = useCallback(async () => {
    const hadSession = state.status === "authenticated";
    setState({ status: "checking", session: null, errorMessage: null });
    queryClient.clear();
    try {
      const session = await refreshSession();
      if (session) {
        acceptSession(session);
        await queryClient.invalidateQueries();
        return;
      }
      clearAccessToken();
      setState({ status: "anonymous", session: null, errorMessage: null });
      if (hadSession) window.location.replace("/login?expired=1");
    } catch (error) {
      clearAccessToken();
      const message =
        error instanceof Error
          ? error.message
          : "Không thể khôi phục phiên đăng nhập.";
      setState({ status: "unavailable", session: null, errorMessage: message });
      if (hadSession) window.location.replace("/login?sessionError=1");
    }
  }, [acceptSession, queryClient, refreshSession, state.status]);

  useEffect(() => {
    const onUnauthorized = () => {
      if (state.status === "authenticated") void renewSession();
    };
    const onPageShow = (event: PageTransitionEvent) => {
      if (event.persisted) void renewSession();
    };
    const onPageHide = () => {
      queryClient.clear();
      clearAccessToken();
      setState({ status: "checking", session: null, errorMessage: null });
    };
    window.addEventListener("loccoc-auth-unauthorized", onUnauthorized);
    window.addEventListener("pageshow", onPageShow);
    window.addEventListener("pagehide", onPageHide);
    return () => {
      window.removeEventListener("loccoc-auth-unauthorized", onUnauthorized);
      window.removeEventListener("pageshow", onPageShow);
      window.removeEventListener("pagehide", onPageHide);
    };
  }, [queryClient, renewSession, state.status]);

  useEffect(() => {
    if (state.status !== "authenticated" || !state.session) return;
    const delay = Math.max(1000, state.session.expiresAt - Date.now() - 60_000);
    const timer = window.setTimeout(() => void renewSession(), delay);
    return () => window.clearTimeout(timer);
  }, [renewSession, state.session, state.status]);

  const signIn = useCallback(
    async (email: string, password: string) => {
      let response: Response;
      try {
        response = await fetch(`${apiBaseUrl}/auth/login`, {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ email, password }),
          credentials: "include",
          cache: "no-store",
        });
      } catch (error) {
        if (error instanceof TypeError) {
          throw new AuthApiError("Không thể kết nối Auth/Gateway. Hãy kiểm tra server và thử lại.");
        }
        throw error;
      }

      if (!response.ok) {
        if (response.status === 401) {
          throw new AuthApiError("Email hoặc mật khẩu không đúng.", response.status);
        }
        if (response.status === 403) {
          throw new AuthApiError("Tài khoản này không có quyền quản trị.", response.status);
        }
        if (response.status === 429) {
          throw new AuthApiError("Bạn đã thử đăng nhập quá nhiều lần. Hãy thử lại sau.", response.status);
        }
        if (response.status >= 500) {
          throw new AuthApiError(`Auth/Gateway đang gặp lỗi (HTTP ${response.status}).`, response.status);
        }
        throw new AuthApiError(`Không thể đăng nhập (HTTP ${response.status}).`, response.status);
      }

      try {
        const payload = readAuthPayload(await response.json());
        const session = await resolveAdminSession(payload);
        acceptSession(session);
      } catch (error) {
        clearAccessToken();
        if (error instanceof AuthApiError) throw error;
        if (error instanceof TypeError) {
          throw new AuthApiError("Không thể kết nối để tải thông tin phiên.");
        }
        throw error;
      }
    },
    [acceptSession, apiBaseUrl],
  );

  const changePassword = useCallback(
    async (currentPassword: string, newPassword: string) => {
      if (state.status !== "authenticated" || !state.session) {
        throw new AuthApiError("Phiên đăng nhập không còn hợp lệ.", 401);
      }
      const accessToken = getAccessToken();
      if (!accessToken) throw new AuthApiError("Phiên đăng nhập không còn hợp lệ.", 401);

      let response: Response;
      try {
        response = await fetch(`${apiBaseUrl}/auth/change-password`, {
          method: "POST",
          headers: {
            "Content-Type": "application/json",
            Authorization: `Bearer ${accessToken}`,
          },
          body: JSON.stringify({ currentPassword, newPassword }),
          credentials: "include",
          cache: "no-store",
        });
      } catch (error) {
        if (error instanceof TypeError) {
          throw new AuthApiError("Không thể kết nối Auth/Gateway. Hãy kiểm tra server và thử lại.");
        }
        throw error;
      }

      if (!response.ok) {
        if (response.status === 401) {
          throw new AuthApiError("Mật khẩu hiện tại không đúng.", response.status);
        }
        if (response.status === 409) {
          throw new AuthApiError("Mật khẩu mới chưa đáp ứng chính sách bảo mật.", response.status);
        }
        if (response.status === 429) {
          throw new AuthApiError("Bạn đã gửi yêu cầu quá nhiều lần. Hãy thử lại sau.", response.status);
        }
        throw new AuthApiError(`Không thể đổi mật khẩu (HTTP ${response.status}).`, response.status);
      }

      const payload = readAuthPayload(await response.json());
      if (
        typeof payload.accessToken !== "string" ||
        typeof payload.expiresIn !== "number" ||
        !Number.isFinite(payload.expiresIn) ||
        payload.expiresIn <= 0
      ) {
        throw new AuthApiError("Phản hồi đổi mật khẩu không hợp lệ.");
      }
      setAccessToken(payload.accessToken);
      queryClient.clear();
      acceptSession({
        ...state.session,
        expiresAt: Date.now() + payload.expiresIn * 1000,
      });
    },
    [acceptSession, apiBaseUrl, queryClient, state.session, state.status],
  );

  const signOut = useCallback(async () => {
    const accessToken = getAccessToken();
    setState({ status: "signing-out", session: null, errorMessage: null });
    queryClient.clear();

    let logoutError: string | null = null;
    try {
      if (!accessToken) throw new AuthApiError("Phiên đăng nhập không còn hợp lệ.", 401);
      const response = await fetch(`${apiBaseUrl}/auth/logout`, {
        method: "POST",
        headers: { Authorization: `Bearer ${accessToken}` },
        credentials: "include",
        cache: "no-store",
      });
      if (!response.ok) {
        logoutError =
          response.status === 401
            ? "Phiên đã hết hạn; máy chủ chưa xác nhận thu hồi phiên."
            : `Máy chủ chưa xác nhận đăng xuất (HTTP ${response.status}).`;
      }
    } catch (error) {
      logoutError =
        error instanceof TypeError
          ? "Không thể kết nối Auth/Gateway để xác nhận đăng xuất."
          : error instanceof Error
            ? error.message
            : "Không thể xác nhận đăng xuất với máy chủ.";
    } finally {
      clearAccessToken();
      if (logoutError) {
        window.location.replace(`/login?logout=unconfirmed`);
      } else {
        setState({ status: "anonymous", session: null, errorMessage: null });
        window.location.replace("/login");
      }
    }
  }, [apiBaseUrl, queryClient]);

  const value = useMemo<AuthContextValue>(
    () => ({
      status: state.status,
      session: state.session,
      errorMessage: state.errorMessage,
      signIn,
      changePassword,
      signOut,
    }),
    [changePassword, signIn, signOut, state],
  );

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}

export function useAuth(): AuthContextValue {
  const context = useContext(AuthContext);
  if (!context) throw new Error("useAuth must be used within AuthProvider");
  return context;
}
