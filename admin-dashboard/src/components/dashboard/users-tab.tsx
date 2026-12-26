"use client";

import React, { useState } from "react";
import {
  Users,
  Search,
  Camera,
  Smartphone,
  CheckCircle2,
  AlertTriangle,
  Sparkles,
} from "lucide-react";
import { UserAccount, UserStatus } from "@/types/admin";
import { formatNumber, cn } from "@/lib/utils";
import { toast } from "sonner";

interface UsersTabProps {
  users: UserAccount[];
  onUpdateStatus: (userId: string, newStatus: UserStatus) => Promise<unknown>;
}

export function UsersTab({ users, onUpdateStatus }: UsersTabProps) {
  const [searchTerm, setSearchTerm] = useState("");
  const [selectedRole, setSelectedRole] = useState<string>("ALL");
  const [selectedStatus, setSelectedStatus] = useState<string>("ALL");
  const [selectedTier, setSelectedTier] = useState<string>("ALL");
  const [loadingUserId, setLoadingUserId] = useState<string | null>(null);
  const tierCodes = Array.from(new Set(
    users.flatMap((user) => user.currentTierCode ? [user.currentTierCode] : []),
  )).sort();

  const filteredUsers = users.filter((u) => {
    const matchesSearch =
      u.fullName.toLowerCase().includes(searchTerm.toLowerCase()) ||
      u.username.toLowerCase().includes(searchTerm.toLowerCase()) ||
      u.email.toLowerCase().includes(searchTerm.toLowerCase());

    const matchesRole = selectedRole === "ALL" || u.role === selectedRole;
    const matchesStatus = selectedStatus === "ALL" || u.status === selectedStatus;
    const matchesTier = selectedTier === "ALL" || u.currentTierCode === selectedTier;

    return matchesSearch && matchesRole && matchesStatus && matchesTier;
  });

  const handleToggleBan = async (user: UserAccount) => {
    const newStatus: UserStatus = user.status === "BANNED" ? "ACTIVE" : "BANNED";
    setLoadingUserId(user.id);
    try {
      await onUpdateStatus(user.id, newStatus);
      if (newStatus === "BANNED") {
        toast.error(`Đã khóa tài khoản: ${user.fullName} (${user.username})`, {
          description: "Tài khoản bị ngắt kết nối khỏi Widget và không thể chia sẻ khoảnh khắc",
        });
      } else {
        toast.success(`Đã mở khóa tài khoản: ${user.fullName}`, {
          description: "Tài khoản đã được kích hoạt lại bình thường",
        });
      }
    } catch (err) {
      toast.error(err instanceof Error ? err.message : "Không thể cập nhật trạng thái người dùng.");
    } finally {
      setLoadingUserId(null);
    }
  };

  return (
    <div className="space-y-6 animate-in fade-in duration-300">
      {/* Header & Filter Controls */}
      <div className="glass-panel rounded-2xl p-5 flex flex-col gap-4 lg:flex-row lg:items-center lg:justify-between">
        {/* Search Box */}
        <div className="relative flex-1 max-w-md">
          <Search className="absolute left-3.5 top-1/2 -translate-y-1/2 h-4 w-4 text-slate-600" />
          <input
            type="text"
            placeholder="Tìm theo tên, username (@username) hoặc email..."
            value={searchTerm}
            onChange={(e) => setSearchTerm(e.target.value)}
            className="w-full rounded-xl border border-slate-200 bg-white py-2 pl-10 pr-4 text-xs text-slate-800 placeholder-slate-500 focus:border-slate-400 focus:outline-none focus:ring-1 focus:ring-slate-300"
          />
        </div>

        {/* Filter Pills */}
        <div className="flex flex-wrap items-center gap-2 text-xs">
          <div className="flex items-center gap-1.5 rounded-xl border border-slate-200 bg-white p-1">
            <span className="px-2 font-medium text-slate-600">Gói Cước:</span>
            {["ALL", ...tierCodes].map((tier) => (
              <button
                key={tier}
                onClick={() => setSelectedTier(tier)}
                className={cn(
                  "rounded-lg px-2.5 py-1 font-medium transition",
                  selectedTier === tier
                    ? "bg-slate-100 text-slate-900 border border-slate-200 font-semibold"
                    : "text-slate-600 hover:text-slate-900"
                )}
              >
                {tier === "ALL" ? "Tất cả" : tier}
              </button>
            ))}
          </div>

          <div className="flex items-center gap-1.5 rounded-xl border border-slate-200 bg-white p-1">
            <span className="px-2 font-medium text-slate-600">Vai trò:</span>
            {["ALL", "USER", "CREATOR", "ADMIN"].map((role) => (
              <button
                key={role}
                onClick={() => setSelectedRole(role)}
                className={cn(
                  "rounded-lg px-2.5 py-1 font-medium transition",
                  selectedRole === role
                    ? "bg-slate-100 text-slate-900 border border-slate-200 font-semibold"
                    : "text-slate-600 hover:text-slate-900"
                )}
              >
                {role === "ALL" ? "Tất cả" : role}
              </button>
            ))}
          </div>

          <div className="flex items-center gap-1.5 rounded-xl border border-slate-200 bg-white p-1">
            <span className="px-2 font-medium text-slate-600">Trạng thái:</span>
            {[
              ["ALL", "Tất cả"],
              ["ACTIVE", "Hoạt động"],
              ["BANNED", "Bị khóa"],
              ["PENDING_VERIFICATION", "Chờ xác minh"],
              ["INACTIVE", "Vô hiệu"],
            ].map(([status, label]) => (
              <button
                key={status}
                onClick={() => setSelectedStatus(status)}
                className={cn(
                  "rounded-lg px-2.5 py-1 font-medium transition",
                  selectedStatus === status
                    ? "bg-slate-100 text-slate-900 border border-slate-200 font-semibold"
                    : "text-slate-600 hover:text-slate-900"
                )}
              >
                {label}
              </button>
            ))}
          </div>
        </div>
      </div>

      {/* Users Data Table */}
      <div className="glass-panel rounded-2xl overflow-hidden">
        <div className="overflow-x-auto">
          <table className="w-full text-left text-xs">
            <thead className="border-b border-slate-200 bg-slate-50 uppercase tracking-wider text-[11px] text-slate-600 font-semibold">
              <tr>
                <th className="py-3.5 px-4">Tài Khoản LocCoc</th>
                <th className="py-3.5 px-4">Gói Hội Viên</th>
                <th className="py-3.5 px-4">Vòng Bạn Bè</th>
                <th className="py-3.5 px-4">Khoảnh Khắc Đã Gửi</th>
                <th className="py-3.5 px-4">Live Widgets</th>
                <th className="py-3.5 px-4">Trạng Thái</th>
                <th className="py-3.5 px-4 text-right">Hành Động</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-200">
              {filteredUsers.length === 0 ? (
                <tr>
                  <td colSpan={7} className="py-8 text-center text-slate-500">
                    Không tìm thấy người dùng phù hợp
                  </td>
                </tr>
              ) : (
                filteredUsers.map((user) => (
                  <tr
                    key={user.id}
                    className="hover:bg-slate-50 transition duration-150"
                  >
                    {/* User Info */}
                    <td className="py-3.5 px-4">
                      <div className="flex items-center gap-3">
                        <img
                          src={user.avatarUrl || `https://api.dicebear.com/7.x/avataaars/svg?seed=${user.username}`}
                          alt={user.fullName}
                          className="h-9 w-9 rounded-full bg-slate-100 border border-slate-200"
                        />
                        <div>
                          <div className="flex items-center gap-1.5">
                            <span className="font-semibold text-slate-800">{user.fullName}</span>
                            {user.currentTierCode === "VIP" && (
                              <Sparkles className="h-3.5 w-3.5 text-purple-700" />
                            )}
                            {user.currentTierCode === "PRO" && (
                              <Sparkles className="h-3.5 w-3.5 text-slate-600" />
                            )}
                          </div>
                          <div className="flex items-center gap-2 text-[11px] text-slate-600">
                            <span className="font-mono text-slate-600">{user.username}</span>
                            <span>•</span>
                            <span className="text-slate-500">{user.email}</span>
                          </div>
                        </div>
                      </div>
                    </td>

                    {/* Tier Badge */}
                    <td className="py-3.5 px-4">
                      <span
                        className={cn(
                          "inline-flex items-center gap-1 rounded-full px-2.5 py-0.5 text-[10px] font-bold uppercase",
                          user.currentTierCode === "VIP"
                            ? "bg-purple-500/10 text-purple-700 border border-purple-500/20"
                            : user.currentTierCode === "PRO"
                            ? "bg-slate-50 text-slate-600 border border-slate-200"
                            : "bg-slate-100 text-slate-600 border border-slate-200"
                        )}
                      >
                        {user.currentTierName || user.currentTierCode || "Chưa đăng ký"}
                      </span>
                    </td>

                    {/* Friends Count */}
                    <td className="py-3.5 px-4">
                      <div className="flex items-center gap-1.5 font-medium text-slate-800">
                        <Users className="h-3.5 w-3.5 text-slate-600" />
                        <span>{user.friendsCount == null ? "—" : user.friendsCount} bạn thân</span>
                      </div>
                    </td>

                    {/* Moments Shared */}
                    <td className="py-3.5 px-4">
                      <div className="flex items-center gap-1.5 font-medium text-slate-800">
                        <Camera className="h-3.5 w-3.5 text-rose-700" />
                        <span>{user.momentsCount == null ? "—" : formatNumber(user.momentsCount)} khoảnh khắc</span>
                      </div>
                    </td>

                    {/* Widgets Count */}
                    <td className="py-3.5 px-4">
                      <div className="flex items-center gap-1.5 text-slate-700">
                        <Smartphone className="h-3.5 w-3.5 text-teal-700" />
                        <span>{user.widgetsCount == null ? "—" : user.widgetsCount} widget active</span>
                      </div>
                    </td>

                    {/* Status */}
                    <td className="py-3.5 px-4">
                      <span
                        className={cn(
                          "inline-flex items-center gap-1 rounded-full px-2.5 py-0.5 text-[10px] font-semibold",
                          user.status === "ACTIVE"
                            ? "bg-emerald-500/10 text-emerald-700 border border-emerald-500/20"
                            : user.status === "BANNED"
                              ? "bg-red-500/10 text-red-700 border border-red-500/20"
                              : "bg-slate-100 text-slate-700 border border-slate-200"
                        )}
                      >
                        {user.status === "ACTIVE" ? (
                          <>
                            <CheckCircle2 className="h-3 w-3" /> Hoạt động
                          </>
                        ) : user.status === "BANNED" ? (
                          <>
                            <AlertTriangle className="h-3 w-3" /> Bị khóa
                          </>
                        ) : user.status === "PENDING_VERIFICATION" ? (
                          <>Chờ xác minh</>
                        ) : (
                          <>Đã vô hiệu</>
                        )}
                      </span>
                    </td>

                    {/* Actions */}
                    <td className="py-3.5 px-4 text-right">
                      <button
                        onClick={() => handleToggleBan(user)}
                        disabled={loadingUserId === user.id
                          || user.role === "ADMIN"
                          || !["ACTIVE", "BANNED"].includes(user.status)}
                        className={cn(
                          "rounded-lg px-3 py-1.5 font-medium transition text-xs",
                          user.status === "BANNED"
                            ? "bg-emerald-500/10 text-emerald-700 hover:bg-emerald-500/20 border border-emerald-500/20"
                            : "bg-red-500/10 text-red-700 hover:bg-red-500/20 border border-red-500/20",
                          (user.role === "ADMIN" || !["ACTIVE", "BANNED"].includes(user.status))
                            && "opacity-40 cursor-not-allowed"
                        )}
                        title={!["ACTIVE", "BANNED"].includes(user.status)
                          ? "Chỉ có thể khóa tài khoản đang hoạt động hoặc mở khóa tài khoản bị khóa"
                          : undefined}
                      >
                        {!["ACTIVE", "BANNED"].includes(user.status)
                          ? "Không khả dụng"
                          : user.status === "BANNED"
                            ? "Mở khóa"
                            : "Khóa tài khoản"}
                      </button>
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  );
}
