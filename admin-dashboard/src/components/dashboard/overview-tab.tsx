"use client";

import React from "react";
import {
  ResponsiveContainer,
  AreaChart,
  Area,
  XAxis,
  YAxis,
  Tooltip,
} from "recharts";
import { KpiSummary, SubscriptionTier, PayOSTransaction, RevenueMetric } from "@/types/admin";
import { formatVND, formatNumber, formatDate, cn } from "@/lib/utils";
import type { TabKey } from "@/components/layout/sidebar";

interface OverviewTabProps {
  kpis?: KpiSummary;
  tiers?: SubscriptionTier[];
  transactions?: PayOSTransaction[];
  revenueChart?: RevenueMetric[];
  onNavigateTab: (tab: TabKey) => void;
}

export function OverviewTab({
  kpis,
  tiers = [],
  transactions = [],
  revenueChart = [],
  onNavigateTab,
}: OverviewTabProps) {
  if (!kpis) return null;

  const revenueTotal = revenueChart.reduce((total, item) => total + item.revenue, 0);

  return (
    <div className="space-y-6 animate-in fade-in duration-300">
      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-4">
        <div className="glass-panel rounded-xl p-5">
          <p className="text-sm font-medium text-slate-600">Doanh thu gói cước</p>
          <p className="mt-3 text-2xl font-bold tracking-tight text-slate-900">{kpis.mrr == null ? "—" : formatVND(kpis.mrr)}</p>
          <p className="mt-2 text-xs font-medium text-slate-500">{kpis.mrrGrowth == null ? "Chưa có dữ liệu so sánh" : `+${kpis.mrrGrowth}% tăng trưởng tháng`}</p>
        </div>

        <div className="glass-panel rounded-xl p-5">
          <p className="text-sm font-medium text-slate-600">Người dùng</p>
          <p className="mt-3 text-2xl font-bold tracking-tight text-slate-900">{kpis.totalUsers == null ? "—" : formatNumber(kpis.totalUsers)}</p>
          <p className="mt-2 text-xs font-medium text-slate-500">{kpis.usersGrowth == null ? "Chưa có dữ liệu so sánh" : `+${kpis.usersGrowth}% tăng trưởng`}</p>
        </div>

        <div className="glass-panel rounded-xl p-5">
          <p className="text-sm font-medium text-slate-600">Khoảnh khắc hôm nay</p>
          <p className="mt-3 text-2xl font-bold tracking-tight text-slate-900">{kpis.todayMomentsShared == null ? "—" : formatNumber(kpis.todayMomentsShared)}</p>
          <div className="mt-2 flex items-center justify-between gap-2 text-xs">
            <span className="text-slate-600">Live Widgets đang nhận ảnh</span>
            <span className="font-semibold text-slate-800">{kpis.todayActiveWidgets == null ? "—" : formatNumber(kpis.todayActiveWidgets)}</span>
          </div>
          <p className="mt-1 text-[11px] text-slate-500">Chưa có dữ liệu so sánh</p>
        </div>

        <div className="glass-panel rounded-xl p-5">
          <p className="text-sm font-medium text-slate-600">Hội viên Gold / Plus</p>
          <p className="mt-3 text-2xl font-bold tracking-tight text-slate-900">{kpis.activeSubscriptions == null ? "—" : formatNumber(kpis.activeSubscriptions)}</p>
          <p className="mt-2 text-xs font-medium text-emerald-700">
            {typeof kpis.subGrowth === "number" && Number.isFinite(kpis.subGrowth)
              ? `+${kpis.subGrowth}% tăng trưởng`
              : "Chưa có dữ liệu so sánh"}
          </p>
        </div>
      </div>

      <div className="grid grid-cols-1 gap-6 lg:grid-cols-3">
        <section className="glass-panel rounded-xl p-6 lg:col-span-2">
          <div className="mb-4 flex items-center justify-between gap-4">
            <h3 className="text-sm font-bold tracking-tight text-slate-900">
              Doanh thu gói Gold / Plus qua PayOS
            </h3>
            <div className="flex flex-wrap items-center justify-end gap-2">
              {revenueChart.length > 0 && (
                <span className="rounded-full border border-amber-300 bg-amber-50 px-2.5 py-1 text-[11px] font-semibold text-amber-900">
                  Dữ liệu demo
                </span>
              )}
              <span className="shrink-0 text-xs font-medium text-slate-600">
                {revenueChart.length > 0
                  ? `Tổng ${revenueChart.length} ngày: ${formatVND(revenueTotal)}`
                  : "Chưa có số liệu doanh thu theo ngày"}
              </span>
            </div>
          </div>

          <div className="h-64 w-full">
            {revenueChart.length === 0 ? (
              <div className="flex h-full items-center justify-center text-sm text-slate-500">
                Chưa có API doanh thu theo ngày.
              </div>
            ) : <ResponsiveContainer width="100%" height="100%">
              <AreaChart data={revenueChart}>
                <XAxis dataKey="date" stroke="#64748b" fontSize={12} tickLine={false} />
                <YAxis
                  stroke="#64748b"
                  fontSize={12}
                  tickLine={false}
                  tickFormatter={(val) => `${val / 1000000}M`}
                />
                <Tooltip
                  contentStyle={{
                    backgroundColor: "#ffffff",
                    borderColor: "#e5e7eb",
                    borderRadius: "0.75rem",
                    color: "#111827",
                    fontSize: "12px",
                  }}
                  formatter={(value) => [
                    typeof value === "number" ? formatVND(value) : String(value),
                    "Doanh thu",
                  ]}
                />
                <Area
                  type="monotone"
                  dataKey="revenue"
                  stroke="#f97316"
                  strokeWidth={2.5}
                  fill="none"
                  fillOpacity={0}
                />
              </AreaChart>
            </ResponsiveContainer>}
          </div>
        </section>

        <section className="glass-panel rounded-xl p-6">
          <h3 className="text-sm font-bold tracking-tight text-slate-900">Phân bổ gói hội viên</h3>
          <div className="mt-5 space-y-5" role="list" aria-label="Phân bổ gói hội viên">
            {tiers.map((tier) => {
              const share = tier.subscribersCount != null && kpis.totalUsers != null && kpis.totalUsers > 0
                ? Math.round((tier.subscribersCount / kpis.totalUsers) * 100)
                : null;

              return (
                <div key={tier.id} role="listitem" className="space-y-2">
                  <div className="flex items-center justify-between gap-3 text-xs">
                    <span className="truncate font-medium text-slate-800">{tier.name}</span>
                    <span className="shrink-0 text-slate-600">
                      {tier.subscribersCount == null ? "—" : formatNumber(tier.subscribersCount)}{share == null ? "" : ` (${share}%)`}
                    </span>
                  </div>
                  <div
                    className="h-3 overflow-hidden rounded-full bg-slate-200"
                    role="progressbar"
                    aria-label={`${tier.name}: ${share == null ? "chưa có dữ liệu" : `${share}%`}`}
                    aria-valuemin={0}
                    aria-valuemax={100}
                    aria-valuenow={share == null ? 0 : Math.min(share, 100)}
                  >
                    <div
                      className="h-full rounded-full bg-orange-500"
                      style={{ width: `${share == null ? 0 : Math.min(share, 100)}%` }}
                    />
                  </div>
                </div>
              );
            })}
          </div>
        </section>
      </div>

      {/* Recent PayOS transactions */}
      <div className="grid grid-cols-1 gap-6">
        <section className="glass-panel rounded-xl p-6">
          <div className="flex items-center justify-between mb-4">
            <h3 className="text-sm font-bold tracking-tight text-slate-900">
              Giao dịch PayOS gần đây
            </h3>
            <button
              onClick={() => onNavigateTab("payments")}
              className="text-xs font-semibold text-slate-700 hover:text-slate-900 transition"
            >
              Xem tất cả
            </button>
          </div>

          <div className="divide-y divide-slate-200">
            {transactions.slice(0, 4).map((tx) => (
              <div key={tx.id} className="flex items-center justify-between py-3">
                <div className="flex items-center gap-3">
                  <div
                    className={cn(
                      "flex h-9 w-9 shrink-0 items-center justify-center rounded-xl text-xs font-bold",
                      tx.status === "PAID"
                        ? "bg-slate-50 text-slate-600 border border-slate-200"
                        : tx.status === "PENDING"
                        ? "bg-blue-500/10 text-blue-700 border border-blue-500/20"
                        : "bg-red-500/10 text-red-700 border border-red-500/20"
                    )}
                  >
                    #{tx.orderCode.toString().slice(-4)}
                  </div>
                  <div>
                    <div className="flex items-center gap-2">
                      <span className="text-xs font-semibold text-slate-800">{tx.userName}</span>
                      <span className="rounded bg-slate-100 px-1.5 py-0.5 text-[10px] text-slate-600">
                        {tx.tierName}
                      </span>
                    </div>
                    <span className="text-[11px] text-slate-500">{formatDate(tx.createdAt)}</span>
                  </div>
                </div>
                <div className="text-right">
                  <div className="text-xs font-bold text-slate-900">{formatVND(tx.amount)}</div>
                  <span
                    className={cn(
                      "inline-flex items-center gap-1 text-[10px] font-medium",
                      tx.status === "PAID"
                        ? "text-emerald-700"
                        : tx.status === "PENDING"
                        ? "text-blue-700"
                        : "text-red-700"
                    )}
                  >
                    {tx.status === "PAID" ? "Đã thanh toán" : tx.status === "PENDING" ? "Chờ thanh toán" : tx.status}
                  </span>
                </div>
              </div>
            ))}
          </div>
        </section>
      </div>
    </div>
  );
}
