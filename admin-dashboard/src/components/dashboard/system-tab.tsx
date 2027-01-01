"use client";

import React from "react";
import {
  Server,
  Database,
  Layers,
  RefreshCw,
} from "lucide-react";
import { ServiceHealth } from "@/types/admin";
import { toast } from "sonner";

interface SystemTabProps {
  services: ServiceHealth[];
  useLiveApi: boolean;
}

export function SystemTab({ services, useLiveApi }: SystemTabProps) {
  const handlePingAll = () => {
    toast.info(useLiveApi
      ? "Healthcheck chưa được cung cấp qua API; chưa thể kiểm tra cụm dịch vụ."
      : "Đang xem tình trạng dịch vụ mẫu.");
  };

  return (
    <div className="space-y-6 animate-in fade-in duration-300">
      {/* Overview Status Banner */}
      <div className="glass-panel rounded-2xl p-6 flex flex-col gap-4 lg:flex-row lg:items-center lg:justify-between">
        <div className="flex items-center gap-4">
          <Server className="h-6 w-6 shrink-0 text-slate-600" />
          <div>
            <div className="flex items-center gap-2">
              <h2 className="text-base font-bold text-slate-900 tracking-tight">
                LocCoc Microservices Cluster
              </h2>
              {useLiveApi ? (
                <span className="rounded-full border border-slate-300 bg-slate-100 px-2.5 py-0.5 text-xs font-semibold text-slate-700">
                  Chưa nối health checks
                </span>
              ) : (
                <span className="rounded-full border border-amber-300 bg-amber-50 px-2.5 py-0.5 text-xs font-semibold text-amber-900">
                  Dữ liệu demo
                </span>
              )}
            </div>
            <p className="text-xs text-slate-600 mt-0.5">
              {useLiveApi
                ? "Dashboard chưa tổng hợp health checks của các dịch vụ."
                : "Các trạng thái, độ trễ và uptime bên dưới là số liệu mẫu; chưa phản ánh tình trạng dịch vụ hiện tại."}
            </p>
          </div>
        </div>

        <button
          onClick={handlePingAll}
          disabled={useLiveApi}
          className="flex items-center gap-2 rounded-xl bg-slate-100 hover:bg-slate-200 px-4 py-2 text-xs font-bold text-slate-800 transition border border-slate-200"
        >
          <RefreshCw className="h-4 w-4 text-slate-600" />
          <span>{useLiveApi ? "Healthcheck chưa khả dụng" : "Làm mới Dữ liệu demo"}</span>
        </button>
      </div>

      {/* Services Grid */}
      {services.length === 0 ? (
        <div className="rounded-xl border border-slate-200 bg-slate-50 px-5 py-6 text-sm text-slate-700" role="status">
          {useLiveApi
            ? "Chưa có health check tổng hợp trong dashboard. Không có trạng thái mẫu nào được hiển thị."
            : "Không có dữ liệu dịch vụ mẫu."}
        </div>
      ) : <div className="grid grid-cols-1 gap-6 md:grid-cols-2 lg:grid-cols-3">
        {services.map((svc) => (
          <div
            key={svc.name}
            className="glass-panel rounded-2xl p-5 flex flex-col justify-between hover:border-slate-200 transition duration-200"
          >
            <div>
              <div className="flex items-center justify-between">
                <div className="flex items-center gap-2">
                  <span className="h-2.5 w-2.5 rounded-full bg-emerald-600" />
                  <span className="font-bold text-sm text-slate-900">{svc.name}</span>
                </div>
                <span className="rounded bg-slate-100 px-2 py-0.5 text-[10px] font-mono text-emerald-700">
                  :{svc.port}
                </span>
              </div>

              <div className="grid grid-cols-2 gap-3 my-4">
                <div className="rounded-xl bg-white p-3 border border-slate-200">
                  <span className="text-[10px] text-slate-500 uppercase tracking-wider">Độ trễ API</span>
                  <div className="text-sm font-bold text-emerald-700 mt-0.5">
                    {svc.latencyMs} ms
                  </div>
                </div>
                <div className="rounded-xl bg-white p-3 border border-slate-200">
                  <span className="text-[10px] text-slate-500 uppercase tracking-wider">Uptime</span>
                  <div className="text-sm font-bold text-slate-800 mt-0.5">
                    {svc.uptime}
                  </div>
                </div>
              </div>

              {/* Database pool if applicable */}
              {svc.dbPoolMax > 0 && (
                <div className="space-y-1.5 pt-2 border-t border-slate-200">
                  <div className="flex items-center justify-between text-xs">
                    <span className="text-slate-600 flex items-center gap-1">
                      <Database className="h-3 w-3 text-slate-500" />
                      HikariCP Pool:
                    </span>
                    <span className="font-mono text-slate-800">
                      {svc.dbPoolActive} / {svc.dbPoolMax} active
                    </span>
                  </div>
                  <div className="h-1.5 w-full rounded-full bg-slate-100 overflow-hidden">
                    <div
                      className="h-full bg-emerald-500 rounded-full"
                      style={{ width: `${(svc.dbPoolActive / svc.dbPoolMax) * 100}%` }}
                    />
                  </div>
                </div>
              )}
            </div>

            <div className="mt-4 pt-3 border-t border-slate-200 flex items-center justify-between text-[11px] text-slate-500">
              <span>Phiên bản v{svc.version}</span>
              <span>Cập nhật: {svc.lastChecked}</span>
            </div>
          </div>
        ))}
      </div>}

      {/* Infrastructure Nodes (PostgreSQL, MySQL, Redis, Kafka) */}
      {!useLiveApi && <div className="glass-panel rounded-2xl p-6">
        <h3 className="text-sm font-bold text-slate-900 mb-4 flex items-center gap-2">
          <Layers className="h-4 w-4 text-purple-700" />
          Hạ Tầng Dữ Liệu & Hàng Đợi (Infrastructure Topology)
        </h3>

        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
          <div className="rounded-xl bg-slate-50 p-4 border border-slate-200">
            <div className="flex items-center justify-between">
              <span className="font-semibold text-xs text-slate-800">PostgreSQL 17</span>
              <span className="h-2 w-2 rounded-full bg-emerald-500" />
            </div>
            <p className="text-[11px] text-slate-500 mt-1">IAM (Auth & User Database)</p>
            <div className="mt-2 text-xs font-mono text-slate-600">Host port: 5433</div>
          </div>

          <div className="rounded-xl bg-slate-50 p-4 border border-slate-200">
            <div className="flex items-center justify-between">
              <span className="font-semibold text-xs text-slate-800">MySQL 8.0</span>
              <span className="h-2 w-2 rounded-full bg-emerald-500" />
            </div>
            <p className="text-[11px] text-slate-500 mt-1">Admin & Payment Databases</p>
            <div className="mt-2 text-xs font-mono text-slate-600">Host port: 3307</div>
          </div>

          <div className="rounded-xl bg-slate-50 p-4 border border-slate-200">
            <div className="flex items-center justify-between">
              <span className="font-semibold text-xs text-slate-800">Redis 7</span>
              <span className="h-2 w-2 rounded-full bg-emerald-500" />
            </div>
            <p className="text-[11px] text-slate-500 mt-1">Token Blacklist & Rate Limiter</p>
            <div className="mt-2 text-xs font-mono text-slate-600">Port: 6379</div>
          </div>

          <div className="rounded-xl bg-slate-50 p-4 border border-slate-200">
            <div className="flex items-center justify-between">
              <span className="font-semibold text-xs text-slate-800">Apache Kafka 4.3</span>
              <span className="h-2 w-2 rounded-full bg-emerald-500" />
            </div>
            <p className="text-[11px] text-slate-500 mt-1">PayOS Domain Events & Webhook</p>
            <div className="mt-2 text-xs font-mono text-slate-600">Port: 9092</div>
          </div>
        </div>
      </div>}
    </div>
  );
}
