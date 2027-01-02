"use client";

import React, { useState } from "react";
import {
  Sparkles,
  Check,
  Plus,
  Edit2,
  Users,
  Video,
  HardDrive,
  Clock,
  Crown,
  Power,
  X,
} from "lucide-react";
import { SubscriptionTier } from "@/types/admin";
import { formatVND, formatNumber, cn } from "@/lib/utils";
import { toast } from "sonner";

interface TiersTabProps {
  tiers: SubscriptionTier[];
  onSaveTier: (tier: Partial<SubscriptionTier> & { name: string; code: string }) => Promise<unknown>;
  onSetTierActive: (id: string, isActive: boolean) => Promise<unknown>;
}

interface LimitNumberInputProps {
  id: string;
  label: string;
  value: number;
  min?: number;
  unlimited: boolean;
  onChange: (value: number) => void;
  onUnlimitedChange: (value: boolean) => void;
}

function LimitNumberInput({
  id,
  label,
  value,
  min = 0,
  unlimited,
  onChange,
  onUnlimitedChange,
}: LimitNumberInputProps) {
  return (
    <div className="space-y-1.5">
      <label htmlFor={id} className="block font-medium text-slate-700">{label}</label>
      <div className="flex items-center gap-3">
        <input
          id={id}
          type="number"
          min={min}
          step={1}
          required={!unlimited}
          value={value}
          disabled={unlimited}
          onChange={(event) => onChange(Number(event.target.value))}
          className="min-w-0 flex-1 rounded-xl border border-slate-300 bg-white p-2.5 text-slate-900 focus:border-orange-500 focus:outline-none focus:ring-2 focus:ring-orange-100 disabled:cursor-not-allowed disabled:bg-slate-50 disabled:text-slate-500"
        />
        <label
          htmlFor={`${id}-unlimited`}
          className="inline-flex shrink-0 cursor-pointer items-center gap-2 text-xs text-slate-700"
        >
          <input
            id={`${id}-unlimited`}
            type="checkbox"
            checked={unlimited}
            onChange={(event) => onUnlimitedChange(event.target.checked)}
            className="h-4 w-4 rounded border-slate-300 accent-orange-600 focus:ring-orange-500"
          />
          Không giới hạn
        </label>
      </div>
    </div>
  );
}

function formatTierLimit(
  value: number | null | undefined,
  unit: string,
  unlimitedLabel = "Không giới hạn",
) {
  if (value == null) return "Chưa cấu hình";
  if (value === -1) return unlimitedLabel;
  return `${formatNumber(value)} ${unit}`.trim();
}

export function TiersTab({ tiers, onSaveTier, onSetTierActive }: TiersTabProps) {
  const [editingTier, setEditingTier] = useState<SubscriptionTier | null>(null);
  const [isCreateOpen, setIsCreateOpen] = useState(false);
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [updatingTierId, setUpdatingTierId] = useState<string | null>(null);

  // Form State
  const [name, setName] = useState("");
  const [code, setCode] = useState("");
  const [description, setDescription] = useState("");
  const [price, setPrice] = useState(0);
  const [durationDays, setDurationDays] = useState(30);
  const [maxFriends, setMaxFriends] = useState(10);
  const [unlimitedFriends, setUnlimitedFriends] = useState(false);
  const [maxMomentsPerDay, setMaxMomentsPerDay] = useState(20);
  const [unlimitedMoments, setUnlimitedMoments] = useState(false);
  const [maxVideoSeconds, setMaxVideoSeconds] = useState(5);
  const [cloudStorageGb, setCloudStorageGb] = useState(1);
  const [historyDays, setHistoryDays] = useState(365);
  const [unlimitedHistory, setUnlimitedHistory] = useState(true);
  const [featuresText, setFeaturesText] = useState("");

  const handleOpenEdit = (tier: SubscriptionTier) => {
    setEditingTier(tier);
    setName(tier.name);
    setCode(tier.code);
    setDescription(tier.description);
    setPrice(tier.price);
    setDurationDays(tier.durationDays);
    const friendsLimit = tier.limits?.maxFriends ?? 10;
    setUnlimitedFriends(friendsLimit === -1);
    setMaxFriends(friendsLimit === -1 ? 10 : friendsLimit);
    const momentsLimit = tier.limits?.maxMomentsPerDay ?? 20;
    setUnlimitedMoments(momentsLimit === -1);
    setMaxMomentsPerDay(momentsLimit === -1 ? 20 : momentsLimit);
    setMaxVideoSeconds(tier.limits?.maxVideoSeconds ?? 5);
    setCloudStorageGb(tier.limits?.cloudStorageGb ?? 1);
    const historyLimit = tier.limits?.historyDays ?? -1;
    setUnlimitedHistory(historyLimit === -1);
    setHistoryDays(historyLimit === -1 ? 365 : historyLimit);
    setFeaturesText(tier.features.join("\n"));
    setIsCreateOpen(true);
  };

  const handleOpenCreate = () => {
    setEditingTier(null);
    setName("");
    setCode("");
    setDescription("");
    setPrice(0);
    setDurationDays(30);
    setMaxFriends(50);
    setUnlimitedFriends(false);
    setMaxMomentsPerDay(20);
    setUnlimitedMoments(true);
    setMaxVideoSeconds(15);
    setCloudStorageGb(10);
    setHistoryDays(365);
    setUnlimitedHistory(true);
    setFeaturesText("Gửi khoảnh khắc không giới hạn\nVideo 15 giây\nLưu trữ Cloud 10GB");
    setIsCreateOpen(true);
  };

  const handleSave = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!name || !code) {
      toast.error("Vui lòng nhập tên gói và mã code");
      return;
    }

    setIsSubmitting(true);
    try {
      await onSaveTier({
        id: editingTier?.id,
        name,
        code,
        description,
        price: Number(price),
        durationDays: Number(durationDays),
        limits: {
          maxFriends: unlimitedFriends ? -1 : Number(maxFriends),
          maxMomentsPerDay: unlimitedMoments ? -1 : Number(maxMomentsPerDay),
          maxVideoSeconds: Number(maxVideoSeconds),
          cloudStorageGb: Number(cloudStorageGb),
          historyDays: unlimitedHistory ? -1 : Number(historyDays),
        },
        features: featuresText.split("\n").filter((f) => f.trim().length > 0),
        isActive: editingTier?.isActive ?? true,
      });

      toast.success(editingTier ? "Đã cập nhật gói cước thành công" : "Đã tạo gói cước mới thành công");
      setIsCreateOpen(false);
    } catch (error) {
      toast.error(error instanceof Error ? error.message : "Không thể lưu cấu hình gói cước.");
    } finally {
      setIsSubmitting(false);
    }
  };

  const handleSetTierActive = async (tier: SubscriptionTier) => {
    const isActive = !tier.isActive;
    setUpdatingTierId(tier.id);
    try {
      await onSetTierActive(tier.id, isActive);
      toast.success(isActive ? "Đã kích hoạt gói cước" : "Đã ngừng cung cấp gói cước");
    } catch (error) {
      toast.error(error instanceof Error ? error.message : "Không thể cập nhật trạng thái gói.");
    } finally {
      setUpdatingTierId(null);
    }
  };

  return (
    <div className="space-y-6 animate-in fade-in duration-300">
      {/* Action Header */}
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-sm font-bold text-slate-900 tracking-tight flex items-center gap-2">
            <Sparkles className="h-4 w-4 text-slate-600" />
            Cấu hình gói dịch vụ
          </h2>
          <p className="text-xs text-slate-600 mt-0.5">
            Quản lý giá, thời hạn và quyền lợi cho từng gói.
          </p>
        </div>
        <button
          onClick={handleOpenCreate}
          className="primary-action flex items-center gap-2 rounded-xl px-4 py-2 text-xs font-bold transition"
        >
          <Plus className="h-4 w-4" />
          <span>Tạo Gói Mới</span>
        </button>
      </div>

      {/* Tier Cards Grid */}
      <div className="grid grid-cols-1 items-stretch gap-6 md:grid-cols-2 lg:grid-cols-3">
        {tiers.map((tier) => {
          return (
            <div
              key={tier.id}
              className={cn(
                "relative flex h-full flex-col overflow-hidden rounded-2xl bg-white p-6 transition-colors",
                tier.isPopular
                  ? "border-2 border-orange-500 hover:border-orange-600"
                  : "border border-slate-200 hover:border-slate-300"
              )}
            >
              {tier.isPopular && (
                <div className="absolute right-0 top-0 flex items-center gap-1 rounded-bl-xl border-b border-l border-orange-200 bg-orange-50 px-3 py-1 text-[10px] font-bold uppercase tracking-wider text-orange-700">
                  <Crown className="h-3 w-3" />
                  Hot Nhất
                </div>
              )}

              <div className="flex flex-1 flex-col">
                {/* Header */}
                <div className="flex items-center justify-between pr-8">
                  <span
                    className={cn(
                      "rounded-lg px-2.5 py-0.5 text-[11px] font-bold uppercase tracking-wider",
                      "bg-slate-100 text-slate-700 border border-slate-200"
                    )}
                  >
                    {tier.code}
                  </span>
                  <div className="flex items-center gap-2">
                    {!tier.isActive && (
                      <span className="rounded-full bg-slate-100 px-2 py-1 text-[10px] font-semibold text-slate-600">
                        Đã ngừng bán
                      </span>
                    )}
                    <button
                      onClick={() => void handleSetTierActive(tier)}
                      disabled={updatingTierId === tier.id}
                      className="rounded-lg p-1.5 text-slate-600 hover:bg-slate-100 hover:text-slate-800 transition disabled:opacity-50"
                      title={tier.isActive ? "Ngừng cung cấp gói" : "Kích hoạt gói"}
                      aria-label={tier.isActive ? `Ngừng bán ${tier.name}` : `Kích hoạt ${tier.name}`}
                    >
                      <Power className="h-4 w-4" />
                    </button>
                    <button
                      onClick={() => handleOpenEdit(tier)}
                      className="rounded-lg p-1.5 text-slate-600 hover:bg-slate-100 hover:text-slate-800 transition"
                      title="Chỉnh sửa gói"
                      aria-label={`Chỉnh sửa ${tier.name}`}
                    >
                      <Edit2 className="h-4 w-4" />
                    </button>
                  </div>
                </div>

                <h3 className="mt-4 min-h-[56px] text-2xl font-extrabold leading-tight text-slate-950">
                  {tier.name}
                </h3>
                <p className="mt-1 min-h-[40px] text-sm text-slate-600">{tier.description}</p>

                {/* Price */}
                <div className="mt-5 flex min-h-[72px] items-baseline gap-1 border-b border-slate-200 pb-4">
                  <span className="text-3xl font-extrabold tracking-tight text-slate-950">
                    {formatVND(tier.price)}
                  </span>
                  <span className="text-xs text-slate-600">/ {tier.durationDays} ngày</span>
                </div>

                {/* Limits & Quotas */}
                <div className="my-4 grid grid-cols-2 gap-2">
                  <div className="min-h-[72px] rounded-xl bg-slate-50 p-2.5">
                    <span className="text-[10px] text-slate-500 uppercase tracking-wider flex items-center gap-1">
                      <Users className="h-3 w-3 text-slate-600" />
                      Bạn Bè Ghim
                    </span>
                    <div className="text-xs font-bold text-slate-800 mt-0.5">
                      {formatTierLimit(tier.limits?.maxFriends, "bạn")}
                    </div>
                  </div>

                  <div className="min-h-[72px] rounded-xl bg-slate-50 p-2.5">
                    <span className="text-[10px] text-slate-500 uppercase tracking-wider flex items-center gap-1">
                      <Video className="h-3 w-3 text-slate-600" />
                      Độ Dài Video
                    </span>
                    <div className="text-xs font-bold text-slate-800 mt-0.5">
                      {formatTierLimit(tier.limits?.maxVideoSeconds, "giây")}
                    </div>
                  </div>

                  <div className="min-h-[72px] rounded-xl bg-slate-50 p-2.5">
                    <span className="text-[10px] text-slate-500 uppercase tracking-wider flex items-center gap-1">
                      <HardDrive className="h-3 w-3 text-slate-600" />
                      Cloud Storage
                    </span>
                    <div className="text-xs font-bold text-slate-800 mt-0.5">
                      {formatTierLimit(tier.limits?.cloudStorageGb, "GB")}
                    </div>
                  </div>

                  <div className="min-h-[72px] rounded-xl bg-slate-50 p-2.5">
                    <span className="text-[10px] text-slate-500 uppercase tracking-wider flex items-center gap-1">
                      <Clock className="h-3 w-3 text-slate-600" />
                      Lưu Lịch Sử
                    </span>
                    <div className="text-xs font-bold text-slate-800 mt-0.5">
                      {formatTierLimit(tier.limits?.historyDays, "ngày", "Lưu vĩnh viễn")}
                    </div>
                  </div>

                  <div className="min-h-[72px] rounded-xl bg-slate-50 p-2.5">
                    <span className="text-[10px] text-slate-500 uppercase tracking-wider flex items-center gap-1">
                      <Sparkles className="h-3 w-3 text-slate-600" />
                      Khoảnh Khắc
                    </span>
                    <div className="text-xs font-bold text-slate-800 mt-0.5">
                      {formatTierLimit(tier.limits?.maxMomentsPerDay, "mỗi ngày")}
                    </div>
                  </div>
                </div>

                {/* Features List */}
                <div className="mt-4 space-y-2">
                  <span className="text-[11px] font-semibold text-slate-600 uppercase tracking-wider">
                    Đặc quyền gói cước:
                  </span>
                  {tier.features.map((feature, idx) => (
                    <div key={idx} className="flex items-start gap-2 text-xs text-slate-700">
                      <Check className="h-3.5 w-3.5 text-slate-600 shrink-0 mt-0.5" />
                      <span>{feature}</span>
                    </div>
                  ))}
                </div>
              </div>

              {/* Footer Revenue & Users */}
              <div className="mt-6 flex items-end justify-between gap-3 border-t border-slate-200 pt-4 text-xs">
                <div className="flex items-center gap-1.5 text-slate-600">
                  <Users className="h-3.5 w-3.5 shrink-0 text-slate-500" />
                  <span className="whitespace-nowrap">
                    <strong className="text-slate-900">{tier.subscribersCount == null ? "—" : formatNumber(tier.subscribersCount)}</strong> hội viên
                  </span>
                </div>
                <div className="text-right">
                  <span className="text-[10px] text-slate-500">Doanh thu/tháng</span>
                  <p className="font-semibold text-slate-900">{tier.monthlyRevenue == null ? "—" : formatVND(tier.monthlyRevenue)}</p>
                </div>
              </div>
            </div>
          );
        })}
      </div>

      {/* Edit / Create Tier Modal */}
      {isCreateOpen && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/40 p-4 animate-in fade-in-0">
          <div className="relative max-h-[calc(100vh-2rem)] w-full max-w-lg overflow-y-auto rounded-2xl border border-slate-200 bg-white p-6 text-slate-900 shadow-2xl">
            <div className="flex items-center justify-between border-b border-slate-200 pb-4">
              <h3 className="flex items-center gap-2 text-sm font-bold text-slate-900">
                <Sparkles className="h-4 w-4 text-slate-600" />
                {editingTier ? `Chỉnh sửa gói: ${editingTier.name}` : "Tạo Gói Hội Viên Mới"}
              </h3>
              <button
                onClick={() => setIsCreateOpen(false)}
                className="rounded-lg p-1 text-slate-600 hover:bg-slate-100 hover:text-slate-800"
                aria-label="Đóng"
              >
                <X className="h-4 w-4" />
              </button>
            </div>

            <form onSubmit={handleSave} className="space-y-4 mt-4 text-xs">
              <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
                <div>
                  <label className="mb-1 block font-medium text-slate-700">Tên Gói Hội Viên</label>
                  <input
                    type="text"
                    value={name}
                    onChange={(e) => setName(e.target.value)}
                    placeholder="VD: LocCoc VIP Supporter"
                    required
                    className="w-full rounded-xl border border-slate-300 bg-white p-2.5 text-slate-900 placeholder:text-slate-400 focus:border-orange-500 focus:outline-none focus:ring-2 focus:ring-orange-100"
                  />
                </div>
                <div>
                  <label className="mb-1 block font-medium text-slate-700">Mã Code (Uppercase)</label>
                  <input
                    type="text"
                    value={code}
                    onChange={(e) => setCode(e.target.value.toUpperCase())}
                    placeholder="VD: VIP_CREATOR"
                    required
                    disabled={Boolean(editingTier)}
                    className="w-full rounded-xl border border-slate-300 bg-white p-2.5 text-slate-900 placeholder:text-slate-400 focus:border-orange-500 focus:outline-none focus:ring-2 focus:ring-orange-100"
                  />
                </div>
              </div>

              <div>
                <label className="mb-1 block font-medium text-slate-700">Mô Tả Gói Cước</label>
                <input
                  type="text"
                  value={description}
                  onChange={(e) => setDescription(e.target.value)}
                  placeholder="Mô tả đặc quyền chính..."
                  className="w-full rounded-xl border border-slate-300 bg-white p-2.5 text-slate-900 placeholder:text-slate-400 focus:border-orange-500 focus:outline-none focus:ring-2 focus:ring-orange-100"
                />
              </div>

              <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
                <div>
                  <label className="mb-1 block font-medium text-slate-700">Giá gói (VNĐ)</label>
                  <input
                    type="number"
                    min={0}
                    step={1}
                    value={price}
                    onChange={(e) => setPrice(Number(e.target.value))}
                    required
                    className="w-full rounded-xl border border-slate-300 bg-white p-2.5 text-slate-900 focus:border-orange-500 focus:outline-none focus:ring-2 focus:ring-orange-100"
                  />
                </div>
                <div>
                  <label className="mb-1 block font-medium text-slate-700">Thời hạn gói (ngày)</label>
                  <input
                    type="number"
                    min={1}
                    step={1}
                    value={durationDays}
                    onChange={(e) => setDurationDays(Number(e.target.value))}
                    required
                    className="w-full rounded-xl border border-slate-300 bg-white p-2.5 text-slate-900 focus:border-orange-500 focus:outline-none focus:ring-2 focus:ring-orange-100"
                  />
                </div>
              </div>

              <div className="space-y-1">
                <h4 className="font-semibold text-slate-900">Hạn mức sử dụng</h4>
                <p className="text-[11px] text-slate-600">
                  Nhập số ngày, số lượng hoặc dung lượng; bật “Không giới hạn” khi không áp dụng hạn mức.
                </p>
              </div>

              <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
                <LimitNumberInput
                  id="max-friends"
                  label="Bạn bè ghim tối đa"
                  value={maxFriends}
                  unlimited={unlimitedFriends}
                  onChange={setMaxFriends}
                  onUnlimitedChange={setUnlimitedFriends}
                />
                <div>
                  <label htmlFor="max-video-seconds" className="mb-1 block font-medium text-slate-700">
                    Thời lượng video tối đa (giây)
                  </label>
                  <input
                    id="max-video-seconds"
                    type="number"
                    min={0}
                    step={1}
                    value={maxVideoSeconds}
                    onChange={(e) => setMaxVideoSeconds(Number(e.target.value))}
                    required
                    className="w-full rounded-xl border border-slate-300 bg-white p-2.5 text-slate-900 focus:border-orange-500 focus:outline-none focus:ring-2 focus:ring-orange-100"
                  />
                </div>
              </div>

              <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
                <div>
                  <label htmlFor="cloud-storage-gb" className="mb-1 block font-medium text-slate-700">
                    Lưu trữ đám mây (GB)
                  </label>
                  <input
                    id="cloud-storage-gb"
                    type="number"
                    min={0}
                    step={1}
                    value={cloudStorageGb}
                    onChange={(e) => setCloudStorageGb(Number(e.target.value))}
                    required
                    className="w-full rounded-xl border border-slate-300 bg-white p-2.5 text-slate-900 focus:border-orange-500 focus:outline-none focus:ring-2 focus:ring-orange-100"
                  />
                </div>
                <LimitNumberInput
                  id="max-moments-per-day"
                  label="Khoảnh khắc mỗi ngày"
                  value={maxMomentsPerDay}
                  unlimited={unlimitedMoments}
                  onChange={setMaxMomentsPerDay}
                  onUnlimitedChange={setUnlimitedMoments}
                />
              </div>

              <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
                <LimitNumberInput
                  id="history-days"
                  label="Thời gian lưu lịch sử (ngày)"
                  value={historyDays}
                  min={1}
                  unlimited={unlimitedHistory}
                  onChange={setHistoryDays}
                  onUnlimitedChange={setUnlimitedHistory}
                />
              </div>

              <div>
                <label className="mb-1 block font-medium text-slate-700">Danh Sách Đặc Quyền (Mỗi dòng 1 đặc quyền)</label>
                <textarea
                  rows={4}
                  value={featuresText}
                  onChange={(e) => setFeaturesText(e.target.value)}
                  className="w-full rounded-xl border border-slate-300 bg-white p-2.5 font-mono text-xs text-slate-900 focus:border-orange-500 focus:outline-none focus:ring-2 focus:ring-orange-100"
                />
              </div>

              <div className="flex items-center justify-end gap-3 border-t border-slate-200 pt-4">
                <button
                  type="button"
                  onClick={() => setIsCreateOpen(false)}
                  className="rounded-xl px-4 py-2 text-slate-600 hover:bg-slate-100 hover:text-slate-800 transition"
                >
                  Hủy
                </button>
                <button
                  type="submit"
                  disabled={isSubmitting}
                  className="primary-action rounded-xl px-5 py-2 font-bold transition"
                >
                  {isSubmitting ? "Đang lưu..." : "Lưu Cấu Hình Gói"}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
}
