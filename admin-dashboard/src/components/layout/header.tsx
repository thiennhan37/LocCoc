"use client";

import React from "react";
import {
  Search,
  Sparkles,
  Zap,
  RefreshCw,
  ChevronRight,
  ChevronDown,
  LogOut,
  LockKeyhole,
} from "lucide-react";
import { TabKey } from "./sidebar";
import { cn } from "@/lib/utils";
import type { AdminIdentity } from "@/lib/auth-session";

interface HeaderProps {
  currentTab: TabKey;
  useLiveApi: boolean;
  onSelectDataMode: (useLive: boolean) => void;
  onOpenCommand: () => void;
  onRefreshData: () => void;
  isRefreshing?: boolean;
  user: AdminIdentity;
  onChangePassword: () => void;
  onSignOut: () => void;
}

const TAB_TITLES: Record<TabKey, { title: string; subtitle: string }> = {
  overview: {
    title: "Tổng quan Nền tảng Khoảnh khắc LocCoc",
    subtitle: "Người dùng, gói hội viên, thanh toán PayOS và hoạt động nền tảng",
  },
  users: {
    title: "Quản lý Người dùng & Vòng Bạn Bè (IAM)",
    subtitle: "Danh sách tài khoản, username, số lượng bạn bè, số khoảnh khắc đã đăng và trạng thái",
  },
  tiers: {
    title: "Quản lý Gói hội viên",
    subtitle: "Cấu hình số lượng bạn bè, thời lượng video khoảnh khắc, Cloud Storage và quyền lợi hội viên",
  },
  payments: {
    title: "Lịch sử Giao dịch PayOS (VietQR)",
    subtitle: "Theo dõi trạng thái thanh toán nâng cấp gói cước tự động, Webhook HMAC SHA256",
  },
  audit: {
    title: "Nhật ký Hoạt động (Audit Logs)",
    subtitle: "Lưu vết toàn bộ thao tác bảo mật, gỡ nội dung vi phạm và thay đổi cấu hình",
  },
  system: {
    title: "Trạng thái Hạ tầng Microservices",
    subtitle: "Gateway (8080), Auth (8000), User (8081), Admin (8086), Payment (8085); health checks chưa được tích hợp",
  },
};

export function Header({
  currentTab,
  useLiveApi,
  onSelectDataMode,
  onOpenCommand,
  onRefreshData,
  isRefreshing,
  user,
  onChangePassword,
  onSignOut,
}: HeaderProps) {
  const currentInfo = TAB_TITLES[currentTab];
  const initials = user.displayName
    .trim()
    .split(/\s+/)
    .slice(-2)
    .map((part) => part[0])
    .join("")
    .toLocaleUpperCase("vi-VN");

  return (
    <header className="dashboard-header sticky top-0 z-20 flex h-auto min-h-16 w-full flex-wrap items-center justify-between gap-x-4 gap-y-2 border-b border-slate-200 bg-white px-4 py-2 sm:px-6 lg:h-16 lg:flex-nowrap lg:py-0">
      {/* Title & Breadcrumb */}
      <div className="flex w-full min-w-0 flex-col lg:flex-1 lg:w-auto">
        <div className="flex items-center gap-2 text-xs text-slate-600">
          <span>LocCoc Admin</span>
          <ChevronRight className="h-3.5 w-3.5 text-slate-600" />
          <span className="font-medium text-slate-600 capitalize">{currentTab}</span>
        </div>
        <h1 className="truncate text-base font-bold text-slate-900 tracking-tight">
          {currentTab === "overview" ? (
            <>
              <span className="hidden xl:inline">{currentInfo.title}</span>
              <span className="xl:hidden">Tổng quan LocCoc</span>
            </>
          ) : (
            currentInfo.title
          )}
        </h1>
      </div>

      {/* Actions */}
      <div className="flex w-full shrink-0 items-center justify-end gap-2 lg:w-auto lg:gap-3">
        {/* Command Menu Search Trigger */}
        <button
          onClick={onOpenCommand}
          aria-label="Tìm kiếm tác vụ"
          title="Tìm kiếm tác vụ"
          className="flex shrink-0 items-center gap-2 rounded-lg border border-slate-200 bg-white px-3 py-1.5 text-xs text-slate-600 transition hover:border-slate-200 hover:text-slate-800"
        >
          <Search className="h-3.5 w-3.5" />
          <span className="hidden xl:inline">Tìm kiếm tác vụ...</span>
          <kbd className="ml-2 hidden rounded bg-slate-100 px-1.5 py-0.5 text-[10px] font-mono text-slate-600 xl:inline">
            ⌘K
          </kbd>
        </button>

        {/* Refresh Button */}
        <button
          onClick={onRefreshData}
          disabled={isRefreshing}
          aria-label="Làm mới dữ liệu ngay"
          title="Làm mới dữ liệu ngay"
          className="flex h-9 w-9 items-center justify-center rounded-lg border border-slate-200 bg-white text-slate-600 transition hover:border-slate-200 hover:text-slate-800"
        >
          <RefreshCw className={cn("h-4 w-4", isRefreshing && "animate-spin text-slate-600")} />
        </button>

        {/* Live API / Mock Toggle */}
        <div className="flex items-center rounded-lg border border-slate-200 bg-white p-0.5 text-xs">
          <button
            onClick={() => onSelectDataMode(false)}
            aria-pressed={!useLiveApi}
            className={cn(
              "flex items-center gap-1.5 whitespace-nowrap rounded-md px-2.5 py-1 font-medium transition focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-slate-400 focus-visible:ring-offset-1",
              !useLiveApi
                ? "bg-slate-900 text-white font-semibold shadow-sm"
                : "text-slate-600 hover:bg-slate-50 hover:text-slate-900"
            )}
          >
            <Sparkles className="h-3.5 w-3.5" />
            <span>Demo Data</span>
          </button>
          <button
            onClick={() => onSelectDataMode(true)}
            aria-pressed={useLiveApi}
            className={cn(
              "flex items-center gap-1.5 whitespace-nowrap rounded-md px-2.5 py-1 font-medium transition focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-slate-400 focus-visible:ring-offset-1",
              useLiveApi
                ? "bg-slate-900 text-white font-semibold shadow-sm"
                : "text-slate-600 hover:bg-slate-50 hover:text-slate-900"
            )}
          >
            <Zap className="h-3.5 w-3.5" />
            <span>Live Gateway</span>
          </button>
        </div>

        {/* Admin Profile */}
        <details className="group relative border-l border-slate-200 pl-2">
          <summary className="flex cursor-pointer list-none items-center gap-2 rounded-lg p-1.5 hover:bg-slate-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-orange-500">
            <span className="flex h-8 w-8 shrink-0 items-center justify-center rounded-full border border-orange-200 bg-orange-50 text-xs font-bold text-orange-900">
              {initials || user.email.slice(0, 1).toLocaleUpperCase("vi-VN")}
            </span>
            <span className="hidden min-w-0 flex-col text-left lg:flex">
              <span className="max-w-36 truncate text-xs font-semibold leading-tight text-slate-900">
                {user.displayName}
              </span>
              <span className="text-[10px] font-medium text-slate-600">
                {user.role === "admin" ? "Quản trị viên" : user.role}
              </span>
            </span>
            <ChevronDown className="hidden h-3.5 w-3.5 text-slate-600 sm:block" aria-hidden="true" />
          </summary>
          <div className="absolute right-0 top-full z-50 mt-2 w-64 rounded-xl border border-slate-200 bg-white p-2 shadow-lg">
            <div className="border-b border-slate-100 px-3 py-2">
              <p className="truncate text-sm font-semibold text-slate-900">{user.displayName}</p>
              <p className="truncate text-xs text-slate-600">{user.email}</p>
              <p className="mt-1 text-xs font-medium text-orange-800">Quản trị viên</p>
            </div>
            <button
              type="button"
              onClick={(event) => {
                event.currentTarget.closest("details")?.removeAttribute("open");
                onChangePassword();
              }}
              className="mt-1 flex w-full items-center gap-2 rounded-lg px-3 py-2.5 text-left text-sm font-medium text-slate-700 hover:bg-slate-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-orange-500"
            >
              <LockKeyhole className="h-4 w-4" aria-hidden="true" />
              Đổi mật khẩu
            </button>
            <button
              type="button"
              onClick={(event) => {
                event.currentTarget.closest("details")?.removeAttribute("open");
                onSignOut();
              }}
              className="mt-1 flex w-full items-center gap-2 rounded-lg px-3 py-2.5 text-left text-sm font-medium text-red-700 hover:bg-red-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-red-500"
            >
              <LogOut className="h-4 w-4" aria-hidden="true" />
              Đăng xuất
            </button>
          </div>
        </details>
      </div>
    </header>
  );
}
