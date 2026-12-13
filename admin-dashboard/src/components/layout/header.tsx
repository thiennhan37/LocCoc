"use client";

import React from "react";
import {
  Search,
  Sparkles,
  Zap,
  RefreshCw,
  ChevronRight,
} from "lucide-react";
import { TabKey } from "./sidebar";
import { cn } from "@/lib/utils";

interface HeaderProps {
  currentTab: TabKey;
  useLiveApi: boolean;
  onToggleLiveApi: () => void;
  onOpenCommand: () => void;
  onRefreshData: () => void;
  isRefreshing?: boolean;
}

const TAB_TITLES: Record<TabKey, { title: string; subtitle: string }> = {
  overview: {
    title: "Tổng quan Nền tảng Khoảnh khắc LocCoc",
    subtitle: "Moments, Friends, Live Widgets và doanh thu Gold/Plus qua PayOS",
  },
  users: {
    title: "Quản lý Người dùng & Vòng Bạn Bè (IAM)",
    subtitle: "Danh sách tài khoản, username, số lượng bạn bè, số khoảnh khắc đã đăng và trạng thái",
  },
  tiers: {
    title: "Quản lý Gói Nâng Cấp (LocCoc Gold / Plus)",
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
    subtitle: "Giám sát Gateway (3000), Auth (3001), User (3002), Admin (8086), Payment (8085)",
  },
};

export function Header({
  currentTab,
  useLiveApi,
  onToggleLiveApi,
  onOpenCommand,
  onRefreshData,
  isRefreshing,
}: HeaderProps) {
  const currentInfo = TAB_TITLES[currentTab];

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
          title="Làm mới dữ liệu"
          className="flex h-9 w-9 items-center justify-center rounded-lg border border-slate-200 bg-white text-slate-600 transition hover:border-slate-200 hover:text-slate-800"
        >
          <RefreshCw className={cn("h-4 w-4", isRefreshing && "animate-spin text-slate-600")} />
        </button>

        {/* Live API / Mock Toggle */}
        <div className="flex items-center rounded-lg border border-slate-200 bg-white p-0.5 text-xs">
          <button
            onClick={() => onToggleLiveApi()}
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
            onClick={() => onToggleLiveApi()}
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
        <div className="flex items-center gap-2 pl-2 border-l border-slate-200">
          <div className="flex h-8 w-8 items-center justify-center rounded-full border border-slate-200 bg-slate-100 font-bold text-slate-800 text-xs">
            ĐT
          </div>
          <div className="hidden lg:flex flex-col text-left">
            <span className="text-xs font-semibold text-slate-800 leading-tight">Đức Thịnh</span>
            <span className="text-[10px] text-slate-600 font-medium">Super Admin</span>
          </div>
        </div>
      </div>
    </header>
  );
}
