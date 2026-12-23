const API_BASE_URL = process.env.NEXT_PUBLIC_API_URL || "http://localhost:8080";

let accessToken: string | null = null;

export interface AdminIdentity {
  id: string;
  email: string;
  role: "admin";
  displayName: string;
}

export interface AdminSession {
  user: AdminIdentity;
  expiresAt: number;
  profileWarning?: string;
}

export interface AuthPayload {
  accessToken?: unknown;
  refreshToken?: unknown;
  expiresIn?: unknown;
  user?: unknown;
  requestId?: unknown;
}

export class AuthApiError extends Error {
  constructor(
    message: string,
    readonly status?: number,
  ) {
    super(message);
    this.name = "AuthApiError";
  }
}

export function getAccessToken(): string | null {
  return accessToken;
}

export function setAccessToken(token: string): void {
  accessToken = token;
}

export function clearAccessToken(): void {
  accessToken = null;
}

export function getApiBaseUrl(): string {
  return API_BASE_URL;
}

export async function authenticatedFetch(
  input: string,
  init: RequestInit = {},
): Promise<Response> {
  const headers = new Headers(init.headers);
  const token = getAccessToken();
  if (token) headers.set("Authorization", `Bearer ${token}`);

  let response: Response;
  try {
    response = await fetch(input, {
      ...init,
      headers,
      credentials: "include",
      cache: "no-store",
    });
  } catch (error) {
    if (error instanceof TypeError) {
      throw new Error("Không thể kết nối Gateway để tải dữ liệu Live.");
    }
    throw error;
  }
  if (response.status === 401 && typeof window !== "undefined") {
    window.dispatchEvent(new Event("loccoc-auth-unauthorized"));
  }
  return response;
}

export async function resolveAdminSession(
  payload: AuthPayload,
): Promise<AdminSession> {
  const account = payload.user;
  if (!isRecord(account)) {
    throw new AuthApiError("Phiên đăng nhập không hợp lệ.", 403);
  }

  const { id, email, role } = account;
  if (
    typeof payload.accessToken !== "string" ||
    typeof id !== "string" ||
    typeof email !== "string" ||
    role !== "admin" ||
    typeof payload.expiresIn !== "number" ||
    !Number.isFinite(payload.expiresIn) ||
    payload.expiresIn <= 0
  ) {
    throw new AuthApiError("Phiên đăng nhập không hợp lệ.", 403);
  }

  const accessTokenValue = payload.accessToken;
  let displayName = email;
  let profileWarning: string | undefined;

  try {
    const response = await fetch(`${API_BASE_URL}/users/me`, {
      headers: { Authorization: `Bearer ${accessTokenValue}` },
      credentials: "include",
      cache: "no-store",
    });

    if (response.ok) {
      const profile: unknown = await response.json();
      if (isRecord(profile)) {
        const candidate =
          typeof profile.displayName === "string" && profile.displayName.trim()
            ? profile.displayName.trim()
            : typeof profile.username === "string" && profile.username.trim()
              ? profile.username.trim()
              : undefined;
        if (candidate) displayName = candidate;
      }
    } else {
      profileWarning = "Không tải được hồ sơ; đang hiển thị email của phiên.";
    }
  } catch (error) {
    if (!(error instanceof TypeError) && !(error instanceof SyntaxError)) throw error;
    profileWarning = "Không tải được hồ sơ; đang hiển thị email của phiên.";
  }

  setAccessToken(accessTokenValue);
  return {
    user: {
      id,
      email,
      role: "admin",
      displayName,
    },
    expiresAt: Date.now() + payload.expiresIn * 1000,
    ...(profileWarning ? { profileWarning } : {}),
  };
}

export function readAuthPayload(value: unknown): AuthPayload {
  if (!isRecord(value)) throw new AuthApiError("Phản hồi đăng nhập không hợp lệ.");
  return value;
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}
