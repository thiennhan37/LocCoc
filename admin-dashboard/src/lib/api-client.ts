import {
  MOCK_KPIS,
  MOCK_TIERS,
  MOCK_USERS,
  MOCK_TRANSACTIONS,
  MOCK_AUDIT_LOGS,
  MOCK_SERVICES,
  MOCK_REVENUE_CHART,
} from "./mock-data";
import {
  UserAccount,
  SubscriptionTier,
  PayOSTransaction,
  AuditLogItem,
  ServiceHealth,
  DashboardOverviewData,
} from "@/types/admin";
import { authenticatedFetch } from "./auth-session";

export const API_BASE_URL = process.env.NEXT_PUBLIC_API_URL || "http://localhost:8080";

class AdminApiError extends Error {
  constructor(
    path: string,
    status: number,
    message?: string,
  ) {
    super(message
      ? `${message} (${path}, HTTP ${status}).`
      : `Gateway không tải được ${path} (HTTP ${status}).`);
    this.name = "AdminApiError";
  }
}

async function getLiveJson(path: string): Promise<unknown> {
  const response = await authenticatedFetch(`${API_BASE_URL}${path}`, {
    headers: { "Content-Type": "application/json" },
  });
  if (!response.ok) {
    let message: string | undefined;
    try {
      const body: unknown = await response.json();
      if (isRecord(body) && typeof body.message === "string") message = body.message;
    } catch {
      // Keep the status-based message when the upstream body is not JSON.
    }
    throw new AdminApiError(path, response.status, message);
  }
  return response.json();
}

// In-memory state store for interactive mock updates
let localUsers = [...MOCK_USERS];
let localTiers = [...MOCK_TIERS];
const localTransactions = [...MOCK_TRANSACTIONS];
const localAuditLogs = [...MOCK_AUDIT_LOGS];

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

async function sendLiveData(path: string, method: "POST" | "PUT", body: unknown): Promise<unknown> {
  const response = await authenticatedFetch(`${API_BASE_URL}${path}`, {
    method,
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  if (!response.ok) throw new AdminApiError(path, response.status);
  const payload: unknown = await response.json();
  if (!isRecord(payload) || payload.success !== true || !("data" in payload)) {
    throw new Error(`API ${path} returned an invalid ApiResponse.`);
  }
  return payload.data;
}

async function patchLiveStatus(path: string, body: unknown): Promise<void> {
  const response = await authenticatedFetch(`${API_BASE_URL}${path}`, {
    method: "PATCH",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  if (!response.ok) {
    let message: string | undefined;
    try {
      const payload: unknown = await response.json();
      if (isRecord(payload) && typeof payload.message === "string") message = payload.message;
    } catch {
      // Keep the status-based message when the upstream body is not JSON.
    }
    throw new AdminApiError(path, response.status, message);
  }
}

async function getLiveData(path: string): Promise<unknown> {
  const response = await getLiveJson(path);
  if (!isRecord(response) || response.success !== true || !("data" in response)) {
    throw new Error(`API ${path} returned an invalid ApiResponse.`);
  }
  return response.data;
}

function requireArray(value: unknown, path: string): unknown[] {
  if (!Array.isArray(value)) throw new Error(`API ${path} did not return a valid list.`);
  return value;
}

function requirePageContent(value: unknown, path: string): unknown[] {
  if (!isRecord(value)) throw new Error(`API ${path} did not return a valid page.`);
  return requireArray(value.content, path);
}

function requirePageTotal(value: unknown, path: string): number {
  if (!isRecord(value)) throw new Error(`API ${path} did not return a valid page.`);
  const total = numberOrNull(value.totalElements) ?? numberOrNull(value.total);
  if (total === null || total < 0) throw new Error(`API ${path} did not return a valid total.`);
  return total;
}

function numberOrNull(value: unknown): number | null {
  return typeof value === "number" && Number.isFinite(value) ? value : null;
}

function requireNumber(value: unknown, path: string, field: string): number {
  const parsed = numberOrNull(value);
  if (parsed === null) throw new Error(`API ${path} did not return a valid ${field}.`);
  return parsed;
}

function parseJson(value: unknown): unknown {
  if (typeof value !== "string") return value;
  try {
    return JSON.parse(value) as unknown;
  } catch {
    return null;
  }
}

function mapTier(value: unknown): SubscriptionTier {
  if (!isRecord(value)) throw new Error("Tier API returned an invalid record.");
  if ((typeof value.id !== "string" && typeof value.id !== "number")
    || typeof value.code !== "string" || typeof value.name !== "string") {
    throw new Error("Tier API is missing id, code or name.");
  }
  const rawLimits = parseJson(value.limitsJson);
  const limits = isRecord(rawLimits) ? rawLimits : {};
  const rawFeatures = parseJson(value.featuresJson);
  const features = Array.isArray(rawFeatures)
    ? rawFeatures.filter((feature): feature is string => typeof feature === "string")
    : [];

  return {
    id: String(value.id),
    code: value.code,
    name: value.name,
    description: typeof value.description === "string" ? value.description : "",
    price: numberOrNull(value.price) ?? 0,
    durationDays: numberOrNull(value.durationDays) ?? 30,
    limits: {
      maxFriends: numberOrNull(limits.maxFriends),
      maxMomentsPerDay: numberOrNull(limits.maxMomentsPerDay),
      maxVideoSeconds: numberOrNull(limits.maxVideoSeconds),
      cloudStorageGb: numberOrNull(limits.cloudStorageGb),
      historyDays: numberOrNull(limits.historyDays),
    },
    features,
    isActive: value.isActive === true,
    subscribersCount: numberOrNull(value.subscribersCount) ?? undefined,
    monthlyRevenue: numberOrNull(value.monthlyRevenue) ?? undefined,
    updatedAt: typeof value.updatedAt === "string" ? value.updatedAt : "",
  };
}

function mapUser(value: unknown): UserAccount {
  if (!isRecord(value) || typeof value.id !== "string") {
    throw new Error("Users API returned an invalid record.");
  }
  const email = typeof value.email === "string" ? value.email : "";
  const fullName = typeof value.fullName === "string" && value.fullName.trim()
    ? value.fullName
    : email || "Chưa có tên";
  const role = typeof value.role === "string" ? value.role.toUpperCase() : "USER";
  const status = typeof value.status === "string" ? value.status.toUpperCase() : "INACTIVE";
  const currentTierCode = typeof value.currentTierCode === "string" ? value.currentTierCode : null;

  return {
    id: value.id,
    email,
    fullName,
    username: typeof value.username === "string" && value.username.trim() ? value.username : "Chưa có username",
    phoneNumber: typeof value.phoneNumber === "string" ? value.phoneNumber : undefined,
    role: role === "ADMIN" || role === "CREATOR" || role === "MODERATOR" ? role : "USER",
    status: status === "SUSPENDED" ? "BANNED"
      : status === "ACTIVE" || status === "BANNED" || status === "PENDING_VERIFICATION"
        ? status
        : "INACTIVE",
    currentTierCode,
    currentTierName: typeof value.currentTierName === "string" ? value.currentTierName : currentTierCode,
    friendsCount: numberOrNull(value.friendsCount),
    momentsCount: numberOrNull(value.momentsCount),
    widgetsCount: numberOrNull(value.widgetsCount),
    totalSpent: numberOrNull(value.totalSpent),
    createdAt: typeof value.createdAt === "string" ? value.createdAt : "",
    lastActiveAt: typeof value.lastActiveAt === "string" ? value.lastActiveAt : undefined,
    avatarUrl: typeof value.avatarUrl === "string" ? value.avatarUrl : undefined,
  };
}

function mapPayment(value: unknown): PayOSTransaction {
  if (!isRecord(value) || (typeof value.orderCode !== "number" && typeof value.orderCode !== "string")) {
    throw new Error("Payment API returned an invalid transaction.");
  }
  const status = typeof value.status === "string" ? value.status.toUpperCase() : "PENDING";
  const mappedStatus = status === "SUCCESS" ? "PAID"
    : status === "FAILED" ? "FAILED"
      : status === "CANCELLED" ? "CANCELLED"
        : status === "EXPIRED" ? "EXPIRED"
          : status === "REFUNDED" ? "REFUNDED"
            : status === "PENDING" ? "PENDING"
              : null;
  if (!mappedStatus) throw new Error("Payment API returned an unsupported transaction status.");
  if (typeof value.userId !== "string" || (typeof value.tierId !== "string" && typeof value.tierId !== "number")
    || typeof value.createdAt !== "string") {
    throw new Error("Payment API returned a transaction missing required fields.");
  }
  const userId = value.userId;
  const tierId = String(value.tierId);
  const orderCode = Number(value.orderCode);
  if (!Number.isSafeInteger(orderCode)) throw new Error("Payment API returned an invalid order code.");

  return {
    id: String(value.orderCode),
    orderCode,
    userId,
    userName: "Người dùng chưa tra cứu",
    userEmail: "",
    tierId,
    tierName: "Gói chưa tra cứu",
    amount: requireNumber(value.amount, "/payments/history", "transaction amount"),
    status: mappedStatus,
    description: `PayOS order ${orderCode}`,
    payOsTransactionId: typeof value.paymentReference === "string" ? value.paymentReference : undefined,
    createdAt: value.createdAt,
  };
}

function mapAuditLog(value: unknown): AuditLogItem {
  if (!isRecord(value)) throw new Error("Audit Log API trả về bản ghi không hợp lệ.");
  if (
    (typeof value.id !== "string" && typeof value.id !== "number") ||
    typeof value.adminId !== "string" ||
    typeof value.action !== "string" ||
    typeof value.createdAt !== "string"
  ) {
    throw new Error("Audit Log API thiếu các trường bắt buộc.");
  }

  let details = value.detailsJson;
  if (typeof details === "string") {
    try {
      details = JSON.parse(details);
    } catch {
      details = value.detailsJson;
    }
  }

  return {
    id: String(value.id),
    actorId: value.adminId,
    action: value.action,
    service: "admin-service",
    ...(typeof value.targetUserId === "string"
      ? { targetEntity: "User", targetId: value.targetUserId }
      : {}),
    ...(typeof value.ipAddress === "string" ? { ipAddress: value.ipAddress } : {}),
    ...(details === null || details === undefined ? {} : { details }),
    createdAt: value.createdAt,
  };
}

export const AdminApi = {
  // KPIs & Overview
  async getDashboardOverview(useLive = false): Promise<DashboardOverviewData> {
    if (!useLive) {
      return { kpis: MOCK_KPIS, revenueChart: MOCK_REVENUE_CHART };
    }

    const [overviewData, userPage, paymentData] = await Promise.all([
      getLiveData("/admin/reports/overview"),
      getLiveData("/admin/users?page=0&size=1"),
      getLiveData("/payments/admin/analytics?days=30"),
    ]);
    if (!isRecord(overviewData)) throw new Error("Analytics API returned an invalid overview.");
    if (!isRecord(paymentData)) throw new Error("Payment analytics API returned an invalid response.");

    const revenueChart = requireArray(paymentData.dailyRevenue, "/payments/admin/analytics")
      .map((item) => {
        if (!isRecord(item) || typeof item.date !== "string") {
          throw new Error("Payment analytics API returned an invalid daily revenue record.");
        }
        return {
          date: item.date,
          revenue: requireNumber(item.revenue, "/payments/admin/analytics", "daily revenue"),
          transactions: requireNumber(item.transactions, "/payments/admin/analytics", "daily transaction count"),
        };
      });

    return {
      kpis: {
        mrr: requireNumber(overviewData.estimatedMonthlyRevenue, "/admin/reports/overview", "estimatedMonthlyRevenue"),
        mrrGrowth: null,
        totalUsers: requirePageTotal(userPage, "/admin/users"),
        usersGrowth: null,
        activeSubscriptions: requireNumber(overviewData.activeSubscriptions, "/admin/reports/overview", "activeSubscriptions"),
        subGrowth: null,
        paymentSuccessRate: paymentData.todaySuccessRate == null
          ? null
          : requireNumber(paymentData.todaySuccessRate, "/payments/admin/analytics", "todaySuccessRate"),
        todayTransactions: requireNumber(paymentData.todayTransactions, "/payments/admin/analytics", "todayTransactions"),
        todayRevenue: requireNumber(paymentData.todayRevenue, "/payments/admin/analytics", "todayRevenue"),
        todaySuccessfulTransactions: requireNumber(paymentData.todaySuccessfulTransactions, "/payments/admin/analytics", "todaySuccessfulTransactions"),
        todayFailedTransactions: requireNumber(paymentData.todayFailedTransactions, "/payments/admin/analytics", "todayFailedTransactions"),
        todayPendingTransactions: requireNumber(paymentData.todayPendingTransactions, "/payments/admin/analytics", "todayPendingTransactions"),
        servicesUpCount: null,
        servicesTotal: null,
      },
      revenueChart,
    };
  },

  // Users Management
  async getUsers(useLive = false): Promise<UserAccount[]> {
    if (!useLive) return localUsers;
    const data = await getLiveData("/admin/users?page=0&size=100");
    return requirePageContent(data, "/admin/users").map(mapUser);
  },

  async updateUserStatus(userId: string, status: UserAccount["status"], useLive = false): Promise<void> {
    if (useLive) {
      if (status !== "ACTIVE" && status !== "BANNED") {
        throw new Error("Chỉ có thể khóa tài khoản đang hoạt động hoặc mở khóa tài khoản bị khóa.");
      }
      await patchLiveStatus(`/auth/accounts/${encodeURIComponent(userId)}/status`, {
        status: status === "BANNED" ? "suspended" : "active",
      });
      return;
    }

    localUsers = localUsers.map((u) =>
      u.id === userId ? { ...u, status } : u
    );

    // Record audit log
    localAuditLogs.unshift({
      id: `aud-${Date.now()}`,
      actorId: "usr-01",
      actorEmail: "demo-actor",
      actorRole: "ADMIN",
      service: "admin-service",
      action: status === "BANNED" ? "BAN_USER" : "UPDATE_USER_STATUS",
      targetEntity: "UserAccount",
      targetId: userId,
      ipAddress: "127.0.0.1",
      userAgent: "LocCoc-WebAdmin",
      status: "SUCCESS",
      details: { newStatus: status, username: localUsers.find((user) => user.id === userId)?.username },
      createdAt: new Date().toISOString(),
    });
  },

  // Subscription Tiers
  async getTiers(useLive = false): Promise<SubscriptionTier[]> {
    if (!useLive) return localTiers.filter((tier) => tier.code.trim().toUpperCase() !== "ENTERPRISE");
    const [tierData, distributionData] = await Promise.all([
      getLiveData("/admin/tiers"),
      getLiveData("/admin/reports/tiers-distribution"),
    ]);
    const distribution = new Map<string, { userCount: number; monthlyRevenue: number }>();
    for (const item of requireArray(distributionData, "/admin/reports/tiers-distribution")) {
      if (isRecord(item) && typeof item.tierCode === "string") {
        distribution.set(item.tierCode, {
          userCount: numberOrNull(item.userCount) ?? 0,
          monthlyRevenue: numberOrNull(item.monthlyRevenue) ?? 0,
        });
      }
    }
    return requireArray(tierData, "/admin/tiers")
      .map((item) => {
        const tier = mapTier(item);
        const stats = distribution.get(tier.code);
        return stats === undefined
          ? tier
          : { ...tier, subscribersCount: stats.userCount, monthlyRevenue: stats.monthlyRevenue };
      })
      .filter((tier) => tier.isActive || tier.code.trim().toUpperCase() !== "ENTERPRISE");
  },

  async saveTier(
    tier: Partial<SubscriptionTier> & { name: string; code: string },
    useLive = false,
  ): Promise<SubscriptionTier> {
    if (useLive) {
      const path = tier.id ? `/admin/tiers/${encodeURIComponent(tier.id)}` : "/admin/tiers";
      const body = {
        ...(!tier.id ? { code: tier.code } : {}),
        name: tier.name,
        description: tier.description ?? "",
        price: tier.price ?? 0,
        durationDays: tier.durationDays ?? 30,
        limitsJson: JSON.stringify(tier.limits ?? {}),
        featuresJson: JSON.stringify(tier.features ?? []),
        ...(tier.id ? { isActive: tier.isActive ?? true } : {}),
      };
      const data = await sendLiveData(path, tier.id ? "PUT" : "POST", body);
      return mapTier(data);
    }
    if (tier.id) {
      localTiers = localTiers.map((t) =>
        t.id === tier.id ? ({ ...t, ...tier, updatedAt: new Date().toISOString() } as SubscriptionTier) : t
      );
      const updated = localTiers.find((t) => t.id === tier.id)!;
      return updated;
    } else {
      const newTier: SubscriptionTier = {
        id: `tier-${Date.now()}`,
        name: tier.name,
        code: tier.code.toUpperCase(),
        description: tier.description || "",
        price: tier.price || 0,
        durationDays: tier.durationDays || 30,
        limits: tier.limits || {
          maxFriends: 50,
          maxMomentsPerDay: -1,
          maxVideoSeconds: 15,
          cloudStorageGb: 10,
          historyDays: -1,
        },
        features: tier.features || [],
        isActive: tier.isActive ?? true,
        subscribersCount: 0,
        monthlyRevenue: 0,
        updatedAt: new Date().toISOString(),
      };
      localTiers.push(newTier);
      return newTier;
    }
  },

  async setTierActive(id: string, isActive: boolean, useLive = false): Promise<SubscriptionTier> {
    if (useLive) {
      const data = await sendLiveData(
        `/admin/tiers/${encodeURIComponent(id)}`,
        "PUT",
        { isActive },
      );
      return mapTier(data);
    }

    localTiers = localTiers.map((tier) =>
      tier.id === id ? { ...tier, isActive, updatedAt: new Date().toISOString() } : tier
    );
    const updated = localTiers.find((tier) => tier.id === id);
    if (!updated) throw new Error(`Tier ${id} was not found.`);
    return updated;
  },

  // PayOS Transactions
  async getTransactions(useLive = false): Promise<PayOSTransaction[]> {
    if (!useLive) return localTransactions;
    const data = await getLiveData("/payments/history?page=0&size=100");
    return requirePageContent(data, "/payments/history").map(mapPayment);
  },

  // Audit Logs
  async getAuditLogs(useLive = false): Promise<AuditLogItem[]> {
    if (!useLive) return localAuditLogs;

    const response = await getLiveJson("/admin/audit-logs");
    if (!isRecord(response) || response.success !== true || !isRecord(response.data)) {
      const message = isRecord(response) && typeof response.message === "string"
        ? response.message
        : "Audit Log API trả về cấu trúc phản hồi không hợp lệ.";
      throw new Error(message);
    }
    if (!Array.isArray(response.data.content)) {
      throw new Error("Audit Log API không trả về danh sách trong data.content.");
    }
    return response.data.content.map(mapAuditLog);
  },

  // System Services Health
  async getServicesHealth(useLive = false): Promise<ServiceHealth[]> {
    return useLive ? [] : MOCK_SERVICES;
  },
};
