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
  KpiSummary,
  RevenueMetric,
} from "@/types/admin";
import { authenticatedFetch } from "./auth-session";

const API_BASE_URL = process.env.NEXT_PUBLIC_API_URL || "http://localhost:8080";

class AdminApiError extends Error {
  constructor(
    path: string,
    status: number,
  ) {
    super(`Gateway không tải được ${path} (HTTP ${status}).`);
    this.name = "AdminApiError";
  }
}

async function getLiveJson<T>(path: string): Promise<T> {
  const response = await authenticatedFetch(`${API_BASE_URL}${path}`, {
    headers: { "Content-Type": "application/json" },
  });
  if (!response.ok) throw new AdminApiError(path, response.status);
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
  async getKpis(useLive = false): Promise<KpiSummary> {
    return useLive ? getLiveJson<KpiSummary>("/admin/reports/analytics") : MOCK_KPIS;
  },

  async getRevenueChart(): Promise<RevenueMetric[]> {
    return MOCK_REVENUE_CHART;
  },

  // Users Management
  async getUsers(useLive = false): Promise<UserAccount[]> {
    return useLive ? getLiveJson<UserAccount[]>("/admin/users") : localUsers;
  },

  async updateUserStatus(userId: string, status: UserAccount["status"]): Promise<UserAccount> {
    localUsers = localUsers.map((u) =>
      u.id === userId ? { ...u, status } : u
    );
    const updated = localUsers.find((u) => u.id === userId)!;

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
      details: { newStatus: status, username: updated?.username },
      createdAt: new Date().toISOString(),
    });

    return updated;
  },

  // Subscription Tiers
  async getTiers(useLive = false): Promise<SubscriptionTier[]> {
    return useLive ? getLiveJson<SubscriptionTier[]>("/admin/tiers") : localTiers;
  },

  async saveTier(tier: Partial<SubscriptionTier> & { name: string; code: string }): Promise<SubscriptionTier> {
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
        priceMonthly: tier.priceMonthly || 0,
        priceYearly: tier.priceYearly || 0,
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

  // PayOS Transactions
  async getTransactions(useLive = false): Promise<PayOSTransaction[]> {
    return useLive ? getLiveJson<PayOSTransaction[]>("/payments/history") : localTransactions;
  },

  // Audit Logs
  async getAuditLogs(useLive = false): Promise<AuditLogItem[]> {
    if (!useLive) return localAuditLogs;

    const response = await getLiveJson<unknown>("/admin/audit-logs");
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
  async getServicesHealth(): Promise<ServiceHealth[]> {
    return MOCK_SERVICES;
  },
};
