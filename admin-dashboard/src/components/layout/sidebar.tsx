"use client";

import React from "react";
import {
  LayoutDashboard,
  Users,
  Sparkles,
  CreditCard,
  ShieldAlert,
  Server,
  PanelLeftClose,
  PanelLeftOpen,
} from "lucide-react";
import { cn } from "@/lib/utils";

export type TabKey = "overview" | "users" | "tiers" | "payments" | "audit" | "system";

interface SidebarProps {
  currentTab: TabKey;
  onTabChange: (tab: TabKey) => void;
  isCollapsed: boolean;
  onToggleCollapse: () => void;
  isTransitionDisabled?: boolean;
  useLiveApi: boolean;
}

const NAV_ITEMS: { key: TabKey; label: string; icon: React.ComponentType<{ className?: string }> }[] = [
  { key: "overview", label: "Tổng quan & Chỉ số", icon: LayoutDashboard },
  { key: "users", label: "Người dùng & Bạn bè", icon: Users },
  { key: "tiers", label: "Gói hội viên", icon: Sparkles },
  { key: "payments", label: "Giao dịch PayOS", icon: CreditCard },
  { key: "audit", label: "Nhật ký Audit Log", icon: ShieldAlert },
  { key: "system", label: "Hạ tầng & Dịch vụ", icon: Server },
];

export function Sidebar({
  currentTab,
  onTabChange,
  isCollapsed,
  onToggleCollapse,
  isTransitionDisabled = false,
  useLiveApi,
}: SidebarProps) {
  return (
    <aside
      className={cn(
        "dashboard-sidebar relative z-30 flex shrink-0 flex-col border-r border-slate-200 bg-white transition-[width] duration-200 ease-in-out motion-reduce:transition-none",
        isCollapsed ? "w-full md:w-20" : "w-full md:w-64",
        isTransitionDisabled && "transition-none"
      )}
    >
      {/* Brand Header */}
      <div
        className={cn(
          "flex h-16 shrink-0 items-center border-b border-slate-200",
          isCollapsed ? "justify-center gap-1 px-2" : "gap-2 px-4"
        )}
      >
        <img
          src="/loccoc-logo.jpg"
          alt="LocCoc Logo"
          className={cn(
            "shrink-0 rounded-xl border border-slate-200 object-cover",
            isCollapsed ? "h-7 w-7" : "h-10 w-10"
          )}
        />
        {!isCollapsed && (
          <div className="flex min-w-0 flex-1 flex-col">
            <span className="whitespace-nowrap text-base font-bold tracking-tight text-slate-900">LocCoc Admin</span>
            <span className="whitespace-normal break-words text-[11px] leading-tight text-slate-600">
              Live Widget & Moments
            </span>
          </div>
        )}
        <button
          type="button"
          onClick={onToggleCollapse}
          aria-label={isCollapsed ? "Mở rộng thanh điều hướng" : "Thu gọn thanh điều hướng"}
          aria-expanded={!isCollapsed}
          aria-controls="admin-sidebar-navigation"
          title={isCollapsed ? "Mở rộng thanh điều hướng" : "Thu gọn thanh điều hướng"}
          className={cn(
            "inline-flex shrink-0 items-center justify-center rounded-lg text-slate-600 transition-colors hover:bg-slate-100 hover:text-slate-900 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-slate-500 focus-visible:ring-offset-2 motion-reduce:transition-none",
            isCollapsed ? "h-7 w-7" : "ml-auto h-8 w-8"
          )}
        >
          {isCollapsed ? (
            <PanelLeftOpen className="h-4 w-4" aria-hidden="true" />
          ) : (
            <PanelLeftClose className="h-4 w-4" aria-hidden="true" />
          )}
        </button>
      </div>

      {/* Navigation Items */}
      <nav id="admin-sidebar-navigation" className="flex flex-wrap gap-1.5 px-3 py-3 md:block md:flex-1 md:space-y-1.5 md:py-4">
        <div className={cn("mb-2 w-full px-3 text-[11px] font-semibold uppercase tracking-wider text-slate-500 md:mb-2", isCollapsed && "sr-only")}>
          Quản trị nền tảng
        </div>
        {NAV_ITEMS.map((item) => {
          const Icon = item.icon;
          const isActive = currentTab === item.key;
          return (
            <button
              key={item.key}
              onClick={() => onTabChange(item.key)}
              aria-label={item.label}
              aria-current={isActive ? "page" : undefined}
              className={cn(
                "group relative flex w-auto max-w-full shrink-0 items-center gap-2 rounded-lg px-3 py-2.5 text-xs font-medium transition-colors duration-150 motion-reduce:transition-none md:w-full md:gap-3 md:text-sm",
                isActive
                  ? "nav-selected border"
                  : "text-slate-700 hover:bg-slate-50 hover:text-slate-900",
                isCollapsed && "justify-center px-2"
              )}
            >
              {isActive && (
                <span className="absolute left-0 top-1/2 -translate-y-1/2 h-5 w-1 rounded-r-full bg-orange-500" />
              )}
              <Icon
                className={cn(
                  "h-5 w-5 shrink-0 transition-colors",
                  isActive ? "text-orange-700" : "text-slate-600 group-hover:text-slate-800"
                )}
              />
              {!isCollapsed && (
                <div className="flex flex-1 items-center overflow-hidden">
                  <span className="truncate">{item.label}</span>
                </div>
              )}
              {isCollapsed && (
                <span
                  aria-hidden="true"
                  className="pointer-events-none absolute left-full top-1/2 z-50 ml-2 -translate-y-1/2 whitespace-nowrap rounded-md border border-slate-200 bg-white px-2.5 py-1.5 text-xs font-medium text-slate-900 opacity-0 shadow-md transition-opacity duration-150 group-hover:opacity-100 group-focus-visible:opacity-100 motion-reduce:transition-none"
                >
                  {item.label}
                </span>
              )}
            </button>
          );
        })}
      </nav>

      {/* Data source footer */}
      <div className="p-3 border-t border-slate-200">
        <div className={cn("rounded-xl border border-slate-200 bg-slate-50 p-3 flex items-center gap-3", isCollapsed && "justify-center p-2")}>
          <div className={cn("h-2.5 w-2.5 shrink-0 rounded-full", useLiveApi ? "bg-blue-600" : "bg-amber-500")} />
          {!isCollapsed && (
            <div className="flex flex-col text-xs">
              <span className="font-medium text-slate-800">Nguồn dữ liệu</span>
              <span className={cn("text-[11px]", useLiveApi ? "text-blue-800" : "text-amber-900")}>
                {useLiveApi ? "Live Gateway" : "Dữ liệu demo"}
              </span>
            </div>
          )}
        </div>
      </div>
    </aside>
  );
}
