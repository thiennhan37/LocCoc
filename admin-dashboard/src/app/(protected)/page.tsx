"use client";

import React, { useEffect, useState } from "react";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { Sidebar, TabKey } from "@/components/layout/sidebar";
import { Header } from "@/components/layout/header";
import { ChangePasswordDialog } from "@/components/layout/change-password-dialog";
import { CommandMenu } from "@/components/layout/command-menu";
import { OverviewTab } from "@/components/dashboard/overview-tab";
import { UsersTab } from "@/components/dashboard/users-tab";
import { TiersTab } from "@/components/dashboard/tiers-tab";
import { PaymentsTab } from "@/components/dashboard/payments-tab";
import { AuditTab } from "@/components/dashboard/audit-tab";
import { SystemTab } from "@/components/dashboard/system-tab";
import { AdminApi } from "@/lib/api-client";
import { useAuth } from "@/lib/auth-provider";
import { UserStatus, SubscriptionTier } from "@/types/admin";
import { toast } from "sonner";

const SIDEBAR_COLLAPSED_STORAGE_KEY = "loccoc-admin-sidebar-collapsed";

export default function AdminDashboardPage() {
  const [currentTab, setCurrentTab] = useState<TabKey>("overview");
  const [isSidebarCollapsed, setIsSidebarCollapsed] = useState(false);
  const [sidebarPreferenceLoaded, setSidebarPreferenceLoaded] = useState(false);
  const [isCommandOpen, setIsCommandOpen] = useState(false);
  const [isChangePasswordOpen, setIsChangePasswordOpen] = useState(false);
  const [useLiveApi, setUseLiveApi] = useState(true);

  const queryClient = useQueryClient();
  const { status, session, signOut } = useAuth();

  useEffect(() => {
    if (status === "anonymous" || status === "unavailable") {
      window.location.replace("/login");
    }
  }, [status]);

  useEffect(() => {
    let savedCollapsedPreference: boolean | undefined;

    try {
      const savedPreference = window.localStorage.getItem(SIDEBAR_COLLAPSED_STORAGE_KEY);
      if (savedPreference === "true") {
        savedCollapsedPreference = true;
      } else if (savedPreference === "false") {
        savedCollapsedPreference = false;
      }
    } catch (error) {
      console.error("Could not read the sidebar preference.", error);
      toast.error("Không thể khôi phục trạng thái thanh bên.");
    }

    let transitionFrameId: number | undefined;
    const preferenceFrameId = window.requestAnimationFrame(() => {
      if (savedCollapsedPreference !== undefined) {
        setIsSidebarCollapsed(savedCollapsedPreference);
      }
      transitionFrameId = window.requestAnimationFrame(() => {
        setSidebarPreferenceLoaded(true);
      });
    });

    return () => {
      window.cancelAnimationFrame(preferenceFrameId);
      if (transitionFrameId !== undefined) {
        window.cancelAnimationFrame(transitionFrameId);
      }
    };
  }, []);

  const handleToggleSidebar = () => {
    const nextCollapsed = !isSidebarCollapsed;
    setIsSidebarCollapsed(nextCollapsed);

    try {
      window.localStorage.setItem(SIDEBAR_COLLAPSED_STORAGE_KEY, String(nextCollapsed));
    } catch (error) {
      console.error("Could not save the sidebar preference.", error);
      toast.error("Không thể lưu trạng thái thanh bên; thay đổi chỉ áp dụng đến khi tải lại.");
    }
  };

  // Queries using TanStack Query
  const { data: kpis, isLoading: kpisLoading, error: kpisError, refetch: refetchKpis } = useQuery({
    queryKey: ["kpis", useLiveApi],
    queryFn: () => AdminApi.getKpis(useLiveApi),
    enabled: status === "authenticated",
  });

  const { data: revenueChart } = useQuery({
    queryKey: ["revenueChart", useLiveApi],
    queryFn: () => AdminApi.getRevenueChart(useLiveApi),
    enabled: status === "authenticated",
  });

  const { data: users = [], error: usersError, refetch: refetchUsers } = useQuery({
    queryKey: ["users", useLiveApi],
    queryFn: () => AdminApi.getUsers(useLiveApi),
    enabled: status === "authenticated",
  });

  const { data: tiers = [], error: tiersError, refetch: refetchTiers } = useQuery({
    queryKey: ["tiers", useLiveApi],
    queryFn: () => AdminApi.getTiers(useLiveApi),
    enabled: status === "authenticated",
  });

  const { data: transactions = [], error: transactionsError, refetch: refetchTransactions } = useQuery({
    queryKey: ["transactions", useLiveApi],
    queryFn: () => AdminApi.getTransactions(useLiveApi),
    enabled: status === "authenticated",
  });

  const { data: auditLogs = [], error: auditLogsError, refetch: refetchAuditLogs } = useQuery({
    queryKey: ["auditLogs", useLiveApi],
    queryFn: () => AdminApi.getAuditLogs(useLiveApi),
    enabled: status === "authenticated",
  });

  const { data: services = [], error: servicesError, refetch: refetchServices } = useQuery({
    queryKey: ["services"],
    queryFn: () => AdminApi.getServicesHealth(),
    enabled: status === "authenticated",
  });

  // Mutations
  const updateUserMutation = useMutation({
    mutationFn: ({ userId, status }: { userId: string; status: UserStatus }) =>
      AdminApi.updateUserStatus(userId, status),
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ["users"] });
      queryClient.invalidateQueries({ queryKey: ["auditLogs"] });
    },
  });

  const saveTierMutation = useMutation({
    mutationFn: (tier: Partial<SubscriptionTier> & { name: string; code: string }) =>
      AdminApi.saveTier(tier, useLiveApi),
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ["tiers"] });
      queryClient.invalidateQueries({ queryKey: ["kpis"] });
    },
  });

  const handleRefreshAll = async () => {
    const results = await Promise.all([
      refetchKpis(),
      refetchUsers(),
      refetchTiers(),
      refetchTransactions(),
      refetchAuditLogs(),
      refetchServices(),
    ]);
    if (!results.some((result) => result.isError)) {
      toast.success(useLiveApi ? "Đã làm mới dữ liệu từ Gateway." : "Đã làm mới Dữ liệu demo.");
    }
  };

  const handleSelectDataMode = (useLive: boolean) => {
    setUseLiveApi(useLive);
    if (useLive) {
      toast.info("Đang dùng Live Gateway.", {
        description: "API lỗi sẽ hiển thị lỗi, không tự thay bằng dữ liệu demo.",
      });
    } else {
      toast.info("Đang xem Dữ liệu demo.", {
        description: "Các số liệu mẫu không phản ánh dữ liệu thật.",
      });
    }
  };

  const currentTabError = useLiveApi
    ? {
        overview: kpisError,
        users: usersError,
        tiers: tiersError,
        payments: transactionsError,
        audit: auditLogsError,
        system: servicesError,
      }[currentTab]
    : undefined;
  const retryCurrentTab = {
    overview: refetchKpis,
    users: refetchUsers,
    tiers: refetchTiers,
    payments: refetchTransactions,
    audit: refetchAuditLogs,
    system: refetchServices,
  }[currentTab];

  if (status !== "authenticated" || !session) {
    return (
      <main className="flex min-h-screen items-center justify-center bg-slate-50 px-6 text-center">
        <p className="text-sm font-medium text-slate-700" role="status">
          {status === "signing-out" ? "Đang đăng xuất..." : "Đang xác minh phiên quản trị..."}
        </p>
      </main>
    );
  }

  return (
    <div className="dashboard-root flex min-h-screen w-full bg-white text-slate-900">
      {/* Sidebar */}
      <Sidebar
        currentTab={currentTab}
        onTabChange={(tab) => setCurrentTab(tab)}
        isCollapsed={isSidebarCollapsed}
        onToggleCollapse={handleToggleSidebar}
        isTransitionDisabled={!sidebarPreferenceLoaded}
        useLiveApi={useLiveApi}
      />

      {/* Main Content Area */}
      <div className="flex min-w-0 flex-1 flex-col overflow-x-hidden">
        <Header
          currentTab={currentTab}
          useLiveApi={useLiveApi}
          onSelectDataMode={handleSelectDataMode}
          onOpenCommand={() => setIsCommandOpen(true)}
          onRefreshData={handleRefreshAll}
          isRefreshing={kpisLoading}
          user={session.user}
          onChangePassword={() => setIsChangePasswordOpen(true)}
          onSignOut={signOut}
        />

        <main className="min-w-0 flex-1 p-6 md:p-8 max-w-[1600px] w-full mx-auto">
          {!useLiveApi && (
            <div className="mb-6 rounded-xl border border-amber-300 bg-amber-50 px-4 py-3 text-sm text-amber-950" role="status">
              <span className="font-semibold">Dữ liệu demo:</span> các số liệu và thao tác trong chế độ này chỉ là mẫu,
              không phản ánh hoặc thay đổi dữ liệu thật.
            </div>
          )}

          {useLiveApi && (
            <div className="mb-6 rounded-xl border border-slate-200 bg-slate-50 px-4 py-3 text-sm leading-6 text-slate-700">
              Live Gateway đang được chọn. Biểu đồ doanh thu, trạng thái dịch vụ và cập nhật trạng thái người dùng
              chưa có API; cấu hình gói cước được lưu qua API thật. Dữ liệu mẫu sẽ được ghi rõ <span className="font-semibold">Dữ liệu demo</span>.
            </div>
          )}

          {currentTabError && (
            <TabApiError
              error={currentTabError}
              onRetry={() => {
                void retryCurrentTab();
              }}
            />
          )}

          {!currentTabError && currentTab === "overview" && (
            <OverviewTab
              kpis={kpis}
              tiers={tiers}
              transactions={transactions}
              revenueChart={revenueChart}
              onNavigateTab={(tab) => setCurrentTab(tab)}
            />
          )}

          {!currentTabError && currentTab === "users" && (
            <UsersTab
              users={users}
              onUpdateStatus={async (userId, status) => {
                if (useLiveApi) {
                  throw new Error("User status changes are not available in the live API.");
                }
                await updateUserMutation.mutateAsync({ userId, status });
              }}
            />
          )}

          {!currentTabError && currentTab === "tiers" && (
            <TiersTab
              tiers={tiers}
              onSaveTier={async (tier) => {
                await saveTierMutation.mutateAsync(tier);
              }}
            />
          )}

          {!currentTabError && currentTab === "payments" && (
            <PaymentsTab transactions={transactions} />
          )}

          {!currentTabError && currentTab === "audit" && (
            <AuditTab logs={auditLogs} />
          )}

          {!currentTabError && currentTab === "system" && (
            <SystemTab services={services} />
          )}
        </main>
      </div>

      {/* Command Palette */}
      <CommandMenu
        isOpen={isCommandOpen}
        onClose={() => setIsCommandOpen(false)}
        onSelectTab={(tab) => setCurrentTab(tab)}
        onOpenCreateTier={() => {
          setCurrentTab("tiers");
        }}
      />

      {isChangePasswordOpen && (
        <ChangePasswordDialog onClose={() => setIsChangePasswordOpen(false)} />
      )}
    </div>
  );
}

function TabApiError({ error, onRetry }: { error: unknown; onRetry: () => void }) {
  return (
    <div className="rounded-xl border border-red-200 bg-red-50 p-5 text-sm text-red-900" role="alert">
      <p className="font-semibold">Không tải được dữ liệu của tab này từ Live Gateway.</p>
      <p className="mt-1 break-words">
        {error instanceof Error ? error.message : "Lỗi kết nối không xác định."}
      </p>
      <button
        type="button"
        onClick={onRetry}
        className="mt-4 rounded-lg border border-red-300 bg-white px-3 py-2 font-semibold text-red-900 hover:bg-red-100 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-red-500"
      >
        Thử tải lại
      </button>
    </div>
  );
}
