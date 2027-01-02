"use client";

import React, { useState } from "react";
import { Search, Code2, Terminal, X, Globe } from "lucide-react";
import { AuditLogItem } from "@/types/admin";
import { formatDate, cn } from "@/lib/utils";

interface AuditTabProps {
  logs: AuditLogItem[];
}

export function AuditTab({ logs }: AuditTabProps) {
  const [searchTerm, setSearchTerm] = useState("");
  const [selectedService, setSelectedService] = useState<string>("ALL");
  const [selectedStatus, setSelectedStatus] = useState<string>("ALL");
  const [inspectingLog, setInspectingLog] = useState<AuditLogItem | null>(null);

  const services = Array.from(new Set(logs.flatMap((log) => (log.service ? [log.service] : []))));
  const statuses = Array.from(new Set(logs.flatMap((log) => (log.status ? [log.status] : []))));

  const filtered = logs.filter((log) => {
    const needle = searchTerm.toLowerCase();
    const matchesSearch = [
      log.actorEmail,
      log.actorId,
      log.action,
      log.targetEntity,
      log.targetId,
      log.ipAddress,
    ].some((value) => value?.toLowerCase().includes(needle));

    const matchesService = selectedService === "ALL" || log.service === selectedService;
    const matchesStatus = selectedStatus === "ALL" || log.status === selectedStatus;

    return matchesSearch && matchesService && matchesStatus;
  });

  return (
    <div className="space-y-6 animate-in fade-in duration-300">
      {/* Search & Filters */}
      <div className="glass-panel rounded-2xl p-5 flex flex-col gap-4 lg:flex-row lg:items-center lg:justify-between">
        <div className="relative flex-1 max-w-md">
          <Search className="absolute left-3.5 top-1/2 -translate-y-1/2 h-4 w-4 text-slate-600" />
          <input
            type="text"
            placeholder="Tìm theo email/Admin ID, hành động, đối tượng hoặc IP..."
            value={searchTerm}
            onChange={(e) => setSearchTerm(e.target.value)}
            className="w-full rounded-xl border border-slate-200 bg-white py-2 pl-10 pr-4 text-xs text-slate-800 placeholder-slate-500 focus:border-emerald-500 focus:outline-none focus:ring-1 focus:ring-emerald-500"
          />
        </div>

        <div className="flex flex-wrap items-center gap-2 text-xs">
          <div className="flex items-center gap-1.5 rounded-xl border border-slate-200 bg-white p-1">
            <span className="px-2 font-medium text-slate-600">Microservice:</span>
            {["ALL", ...services].map((svc) => (
              <button
                key={svc}
                onClick={() => setSelectedService(svc)}
                className={cn(
                  "rounded-lg px-2.5 py-1 font-medium transition",
                  selectedService === svc
                    ? "bg-slate-100 text-slate-900 border border-slate-200"
                    : "text-slate-600 hover:text-slate-900"
                )}
              >
                {svc === "ALL" ? "Tất cả" : svc.replace("-service", "")}
              </button>
            ))}
          </div>

          <div className="flex items-center gap-1.5 rounded-xl border border-slate-200 bg-white p-1">
            <span className="px-2 font-medium text-slate-600">Kết quả:</span>
            {["ALL", ...statuses].map((st) => (
              <button
                key={st}
                onClick={() => setSelectedStatus(st)}
                className={cn(
                  "rounded-lg px-2.5 py-1 font-medium transition",
                  selectedStatus === st
                    ? "bg-slate-100 text-slate-900 border border-slate-200"
                    : "text-slate-600 hover:text-slate-900"
                )}
              >
                {st === "ALL" ? "Tất cả" : st === "SUCCESS" ? "Thành công" : "Từ chối / Lỗi"}
              </button>
            ))}
          </div>
        </div>
      </div>

      {/* Audit Log Table */}
      <div className="glass-panel rounded-2xl overflow-hidden">
        <div className="overflow-x-auto">
          <table className="w-full text-left text-xs">
            <thead className="border-b border-slate-200 bg-slate-50 uppercase tracking-wider text-[11px] text-slate-600 font-semibold">
              <tr>
                <th className="py-3.5 px-4">Thời Gian</th>
                <th className="py-3.5 px-4">Người Thực Hiện (Actor)</th>
                <th className="py-3.5 px-4">Dịch Vụ (Service)</th>
                <th className="py-3.5 px-4">Hành Động (Action)</th>
                <th className="py-3.5 px-4">Đối Tượng (Target)</th>
                <th className="py-3.5 px-4">IP & Thiết Bị</th>
                <th className="py-3.5 px-4">Trạng Thái</th>
                <th className="py-3.5 px-4 text-right">Chi Tiết</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-200">
              {filtered.length === 0 ? (
                <tr>
                  <td colSpan={8} className="py-8 text-center text-slate-500">
                    Không tìm thấy nhật ký audit log phù hợp
                  </td>
                </tr>
              ) : (
                filtered.map((log) => (
                  <tr key={log.id} className="hover:bg-slate-50 transition duration-150">
                    {/* Timestamp */}
                    <td className="py-3.5 px-4 whitespace-nowrap text-slate-600">
                      {formatDate(log.createdAt)}
                    </td>

                    {/* Actor */}
                    <td className="py-3.5 px-4">
                      <div className="font-semibold text-slate-800">{log.actorEmail ?? log.actorId}</div>
                      {log.actorRole && (
                        <span className="rounded bg-slate-100 px-1.5 py-0.2 text-[10px] text-slate-600">
                          {log.actorRole}
                        </span>
                      )}
                    </td>

                    {/* Service */}
                    <td className="py-3.5 px-4">
                      <span className="font-mono text-emerald-700 text-[11px]">
                        {log.service ?? "—"}
                      </span>
                    </td>

                    {/* Action */}
                    <td className="py-3.5 px-4">
                      <span className="font-mono font-bold text-slate-800">
                        {log.action}
                      </span>
                    </td>

                    {/* Target */}
                    <td className="py-3.5 px-4">
                      <div className="text-slate-700">
                        {log.targetEntity ?? (log.targetId ? "User ID" : "—")}
                      </div>
                      <div className="text-[10px] font-mono text-slate-500 truncate max-w-[120px]">
                        {log.targetId ?? "—"}
                      </div>
                    </td>

                    {/* IP */}
                    <td className="py-3.5 px-4">
                      <div className="flex items-center gap-1 text-slate-700">
                        <Globe className="h-3 w-3 text-slate-500" />
                        <span>{log.ipAddress ?? "—"}</span>
                      </div>
                    </td>

                    {/* Status */}
                    <td className="py-3.5 px-4">
                      <span
                        className={cn(
                          "inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-[10px] font-semibold",
                          log.status === "SUCCESS"
                            ? "bg-emerald-500/10 text-emerald-700 border border-emerald-500/20"
                            : log.status
                              ? "bg-red-500/10 text-red-700 border border-red-500/20"
                              : "bg-slate-100 text-slate-600 border border-slate-200"
                        )}
                      >
                        {log.status === "SUCCESS"
                          ? "Thành công"
                          : log.status
                            ? "Từ chối"
                            : "—"}
                      </span>
                    </td>

                    {/* Inspect Payload */}
                    <td className="py-3.5 px-4 text-right">
                      {log.details ? (
                        <button
                          onClick={() => setInspectingLog(log)}
                          className="inline-flex items-center gap-1 rounded-lg bg-slate-100 hover:bg-slate-200 px-2.5 py-1 text-slate-800 transition"
                        >
                          <Code2 className="h-3.5 w-3.5 text-emerald-700" />
                          <span>Payload</span>
                        </button>
                      ) : (
                        <span className="text-slate-600">-</span>
                      )}
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>
      </div>

      {/* Payload JSON Inspector Modal */}
      {inspectingLog && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/50 animate-in fade-in-0">
          <div className="relative w-full max-w-lg rounded-2xl border border-slate-200 bg-white p-6 shadow-2xl">
            <div className="flex items-center justify-between pb-3 border-b border-slate-200">
              <h3 className="text-sm font-bold text-slate-900 flex items-center gap-2">
                <Terminal className="h-4 w-4 text-emerald-700" />
                Audit Log Details: {inspectingLog.action}
              </h3>
              <button
                onClick={() => setInspectingLog(null)}
                className="rounded-lg p-1 text-slate-600 hover:bg-slate-100 hover:text-slate-800"
              >
                <X className="h-4 w-4" />
              </button>
            </div>

            <div className="my-4 rounded-xl bg-white p-4 border border-slate-200 overflow-x-auto font-mono text-xs text-emerald-700">
              <pre>
                {typeof inspectingLog.details === "string"
                  ? inspectingLog.details
                  : JSON.stringify(inspectingLog.details, null, 2)}
              </pre>
            </div>

            <div className="flex justify-end">
              <button
                onClick={() => setInspectingLog(null)}
                className="rounded-xl bg-slate-100 px-4 py-2 text-xs font-semibold text-slate-800 hover:bg-slate-200"
              >
                Đóng
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
