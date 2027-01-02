"use client";

import React, { type FormEvent, useEffect, useState } from "react";
import { ArrowLeft, ArrowRight, Eye, EyeOff, LockKeyhole, ShieldCheck } from "lucide-react";
import Image from "next/image";
import { AuthApiError, getApiBaseUrl, readAuthPayload } from "@/lib/auth-session";
import { useAuth } from "@/lib/auth-provider";

export default function AdminLoginPage() {
  const { status, errorMessage, signIn } = useAuth();
  const [view, setView] = useState<"login" | "forgot" | "reset">("login");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [showPassword, setShowPassword] = useState(false);
  const [requestId, setRequestId] = useState("");
  const [otp, setOtp] = useState("");
  const [newPassword, setNewPassword] = useState("");
  const [confirmPassword, setConfirmPassword] = useState("");
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [formError, setFormError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);

  useEffect(() => {
    if (status === "authenticated") window.location.replace("/");
  }, [status]);

  const handleSubmit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    setFormError(null);
    setIsSubmitting(true);
    try {
      await signIn(email.trim(), password);
      window.location.replace("/");
    } catch (error) {
      setFormError(
        error instanceof AuthApiError
          ? error.message
          : "Không thể hoàn tất đăng nhập. Vui lòng thử lại.",
      );
    } finally {
      setIsSubmitting(false);
    }
  };

  const requestPasswordReset = async () => {
    setFormError(null);
    setNotice(null);
    setIsSubmitting(true);
    try {
      const response = await fetch(`${getApiBaseUrl()}/auth/forgot-password`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ email: email.trim() }),
        credentials: "include",
        cache: "no-store",
      });
      if (!response.ok) {
        if (response.status === 429) {
          throw new AuthApiError("Bạn vừa yêu cầu mã. Hãy chờ một lúc rồi thử gửi lại.", response.status);
        }
        throw new AuthApiError(`Không thể gửi yêu cầu đặt lại mật khẩu (HTTP ${response.status}).`, response.status);
      }

      const payload = readAuthPayload(await response.json());
      if (typeof payload.requestId !== "string") {
        throw new AuthApiError("Phản hồi yêu cầu đặt lại mật khẩu không hợp lệ.");
      }
      setRequestId(payload.requestId);
      setView("reset");
      setNotice(`Mã xác minh đã được gửi tới ${email.trim()}. Nếu đây không phải yêu cầu của bạn, hãy bỏ qua email.`);
    } catch (error) {
      setFormError(
        error instanceof Error ? error.message : "Không thể gửi yêu cầu đặt lại mật khẩu.",
      );
    } finally {
      setIsSubmitting(false);
    }
  };

  const handleRequestPasswordReset = (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    void requestPasswordReset();
  };

  const handleResetPassword = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    setFormError(null);
    setNotice(null);
    if (newPassword !== confirmPassword) {
      setFormError("Mật khẩu xác nhận không khớp.");
      return;
    }
    if (!requestId) {
      setFormError("Yêu cầu xác minh đã hết hạn. Hãy gửi lại mã.");
      setView("forgot");
      return;
    }

    setIsSubmitting(true);
    try {
      const response = await fetch(`${getApiBaseUrl()}/auth/reset-password`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          email: email.trim(),
          requestId,
          otp: otp.trim(),
          newPassword,
        }),
        credentials: "include",
        cache: "no-store",
      });
      if (!response.ok) {
        if (response.status === 400) {
          throw new AuthApiError("Mã xác minh không đúng hoặc đã hết hạn.");
        }
        if (response.status === 409) {
          throw new AuthApiError("Mật khẩu mới chưa đáp ứng chính sách bảo mật.");
        }
        if (response.status === 429) {
          throw new AuthApiError("Bạn đã gửi yêu cầu quá nhiều lần. Hãy thử lại sau.");
        }
        throw new AuthApiError(`Không thể đặt lại mật khẩu (HTTP ${response.status}).`);
      }

      setView("login");
      setPassword("");
      setOtp("");
      setNewPassword("");
      setConfirmPassword("");
      setRequestId("");
      setNotice("Đặt lại mật khẩu thành công. Hãy đăng nhập bằng mật khẩu mới.");
    } catch (error) {
      setFormError(
        error instanceof Error ? error.message : "Không thể đặt lại mật khẩu. Vui lòng thử lại.",
      );
    } finally {
      setIsSubmitting(false);
    }
  };

  const isChecking = status === "checking";
  const visibleError = formError ?? (view === "login" && status === "unavailable" ? errorMessage : null);

  return (
    <main className="flex min-h-screen items-center justify-center bg-[#f7f8fa] px-4 py-6 sm:px-6 sm:py-10">
      <div className="grid w-full max-w-5xl overflow-hidden rounded-2xl border border-slate-200 bg-white shadow-[0_24px_70px_-38px_rgba(15,23,42,0.28)] lg:min-h-[620px] lg:grid-cols-[1.05fr_0.95fr] lg:rounded-3xl">
        <section className="relative hidden flex-col justify-between overflow-hidden bg-[#fff7ed] p-6 sm:p-10 lg:order-1 lg:flex lg:p-14">
          <div className="pointer-events-none absolute -right-20 -top-20 h-72 w-72 rounded-full border-[34px] border-orange-100/80" />
          <div className="pointer-events-none absolute -bottom-28 -left-20 h-72 w-72 rounded-full border-[34px] border-orange-100/70" />

          <div className="relative z-10 flex items-center gap-3">
            <Image
              src="/loccoc-logo.jpg"
              alt="LocCoc"
              width={48}
              height={48}
              priority
              className="h-12 w-12 rounded-2xl border border-orange-200 object-cover"
            />
            <div>
              <p className="text-lg font-bold tracking-tight text-slate-900">LocCoc</p>
              <p className="text-sm font-medium text-slate-600">Cổng quản trị</p>
            </div>
          </div>

          <div className="relative z-10 my-7 max-w-md sm:my-10 lg:my-14">
            <div className="mb-5 inline-flex items-center gap-2 rounded-full border border-orange-200 bg-white/80 px-3 py-1.5 text-sm font-semibold text-orange-900">
              <ShieldCheck className="h-4 w-4" aria-hidden="true" />
              Chỉ dành cho quản trị viên
            </div>
            <h1 className="text-3xl font-bold leading-tight tracking-[-0.03em] text-slate-950 sm:text-4xl lg:text-5xl">
              Quản trị nền tảng, an toàn từ phiên đăng nhập.
            </h1>
            <p className="mt-4 max-w-sm text-sm leading-6 text-slate-700 sm:mt-5 sm:text-base sm:leading-7">
              Đăng nhập bằng tài khoản quản trị LocCoc để tiếp tục. Tài khoản người dùng thông thường
              sẽ không được cấp quyền vào dashboard.
            </p>
          </div>

          <p className="relative z-10 hidden text-sm text-slate-600 lg:block">
            Kết nối xác thực qua LocCoc Gateway
          </p>
        </section>

        <section className="flex items-center px-6 py-8 sm:px-12 sm:py-10 lg:order-2 lg:px-14">
          <div className="mx-auto w-full max-w-md">
            <div className="mb-8 flex items-center gap-3 lg:hidden">
              <Image
                src="/loccoc-logo.jpg"
                alt="LocCoc"
                width={40}
                height={40}
                priority
                className="h-10 w-10 rounded-xl border border-orange-200 object-cover"
              />
              <div>
                <p className="font-bold tracking-tight text-slate-900">LocCoc</p>
                <p className="text-sm text-slate-600">Cổng quản trị</p>
              </div>
            </div>
            <div className="mb-8">
              <div className="mb-5 flex h-11 w-11 items-center justify-center rounded-xl border border-slate-200 bg-slate-50 text-slate-700">
                <LockKeyhole className="h-5 w-5" aria-hidden="true" />
              </div>
              <h2 className="text-2xl font-bold tracking-tight text-slate-950">
                {view === "login"
                  ? "Đăng nhập"
                  : view === "forgot"
                    ? "Quên mật khẩu"
                    : "Đặt lại mật khẩu"}
              </h2>
              <p className="mt-2 text-sm leading-6 text-slate-600">
                {view === "login"
                  ? "Nhập email và mật khẩu tài khoản quản trị của bạn."
                  : view === "forgot"
                    ? "Nhập email quản trị để nhận mã xác minh đặt lại mật khẩu."
                    : "Nhập mã trong email và tạo mật khẩu mới có ít nhất 10 ký tự."}
              </p>
            </div>

            {notice && (
              <div
                role="status"
                aria-live="polite"
                className="mb-5 rounded-xl border border-emerald-200 bg-emerald-50 px-4 py-3 text-sm leading-6 text-emerald-900"
              >
                {notice}
              </div>
            )}

            {visibleError && (
              <div
                role="alert"
                className="mb-5 rounded-xl border border-red-200 bg-red-50 px-4 py-3 text-sm leading-6 text-red-800"
              >
                {visibleError}
              </div>
            )}

            {view === "login" && (
              <form onSubmit={handleSubmit} className="space-y-5">
                <div className="space-y-2">
                  <label htmlFor="admin-email" className="text-sm font-semibold text-slate-800">
                    Email
                  </label>
                  <input
                    id="admin-email"
                    name="email"
                    type="email"
                    autoComplete="username"
                    required
                    value={email}
                    onChange={(event) => setEmail(event.target.value)}
                    disabled={isChecking || isSubmitting}
                    className="h-12 w-full rounded-xl border border-slate-300 bg-white px-4 text-base text-slate-900 outline-none transition placeholder:text-slate-500 focus:border-orange-500 focus:ring-4 focus:ring-orange-100 disabled:bg-slate-50"
                    placeholder="ten@congty.vn"
                  />
                </div>

                <div className="space-y-2">
                  <label htmlFor="admin-password" className="text-sm font-semibold text-slate-800">
                    Mật khẩu
                  </label>
                  <div className="relative">
                    <input
                      id="admin-password"
                      name="password"
                      type={showPassword ? "text" : "password"}
                      autoComplete="current-password"
                      required
                      value={password}
                      onChange={(event) => setPassword(event.target.value)}
                      disabled={isChecking || isSubmitting}
                      className="h-12 w-full rounded-xl border border-slate-300 bg-white px-4 pr-12 text-base text-slate-900 outline-none transition placeholder:text-slate-500 focus:border-orange-500 focus:ring-4 focus:ring-orange-100 disabled:bg-slate-50"
                      placeholder="Nhập mật khẩu"
                    />
                    <button
                      type="button"
                      aria-label={showPassword ? "Ẩn mật khẩu" : "Hiện mật khẩu"}
                      aria-pressed={showPassword}
                      onClick={() => setShowPassword((visible) => !visible)}
                      className="absolute inset-y-0 right-0 flex w-12 items-center justify-center rounded-r-xl text-slate-600 hover:text-slate-900 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-orange-500"
                    >
                      {showPassword
                        ? <EyeOff className="h-4 w-4" aria-hidden="true" />
                        : <Eye className="h-4 w-4" aria-hidden="true" />}
                    </button>
                  </div>
                  <div className="flex justify-end">
                    <button
                      type="button"
                      onClick={() => {
                        setFormError(null);
                        setNotice(null);
                        setView("forgot");
                      }}
                      className="text-sm font-semibold text-orange-800 underline-offset-4 hover:underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-orange-500"
                    >
                      Quên mật khẩu?
                    </button>
                  </div>
                </div>

                <button
                  type="submit"
                  disabled={isChecking || isSubmitting}
                  className="flex h-12 w-full items-center justify-center gap-2 rounded-xl bg-orange-600 px-4 text-base font-semibold text-white transition hover:bg-orange-700 focus-visible:outline-none focus-visible:ring-4 focus-visible:ring-orange-200 disabled:cursor-not-allowed disabled:bg-orange-300"
                >
                  {isChecking ? "Đang kiểm tra phiên..." : isSubmitting ? "Đang đăng nhập..." : "Đăng nhập"}
                  {!isChecking && !isSubmitting && <ArrowRight className="h-4 w-4" aria-hidden="true" />}
                </button>
              </form>
            )}

            {view === "forgot" && (
              <form onSubmit={handleRequestPasswordReset} className="space-y-5">
                <div className="space-y-2">
                  <label htmlFor="reset-email" className="text-sm font-semibold text-slate-800">
                    Email quản trị
                  </label>
                  <input
                    id="reset-email"
                    name="email"
                    type="email"
                    autoComplete="email"
                    required
                    value={email}
                    onChange={(event) => setEmail(event.target.value)}
                    disabled={isSubmitting}
                    className="h-12 w-full rounded-xl border border-slate-300 bg-white px-4 text-base text-slate-900 outline-none transition placeholder:text-slate-500 focus:border-orange-500 focus:ring-4 focus:ring-orange-100 disabled:bg-slate-50"
                    placeholder="ten@congty.vn"
                  />
                </div>
                <button
                  type="submit"
                  disabled={isSubmitting}
                  className="flex h-12 w-full items-center justify-center gap-2 rounded-xl bg-orange-600 px-4 text-base font-semibold text-white transition hover:bg-orange-700 focus-visible:outline-none focus-visible:ring-4 focus-visible:ring-orange-200 disabled:cursor-not-allowed disabled:bg-orange-300"
                >
                  {isSubmitting ? "Đang gửi mã..." : "Gửi mã xác minh"}
                  {!isSubmitting && <ArrowRight className="h-4 w-4" aria-hidden="true" />}
                </button>
                <button
                  type="button"
                  onClick={() => {
                    setFormError(null);
                    setNotice(null);
                    setView("login");
                  }}
                  className="flex min-h-10 w-full items-center justify-center gap-2 rounded-xl px-4 text-sm font-semibold text-slate-700 hover:bg-slate-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-orange-500"
                >
                  <ArrowLeft className="h-4 w-4" aria-hidden="true" />
                  Quay lại đăng nhập
                </button>
              </form>
            )}

            {view === "reset" && (
              <form onSubmit={handleResetPassword} className="space-y-5">
                <div className="space-y-2">
                  <label htmlFor="reset-otp" className="text-sm font-semibold text-slate-800">
                    Mã xác minh
                  </label>
                  <input
                    id="reset-otp"
                    name="otp"
                    type="text"
                    inputMode="numeric"
                    autoComplete="one-time-code"
                    pattern="[0-9]{6}"
                    maxLength={6}
                    required
                    value={otp}
                    onChange={(event) => setOtp(event.target.value.replace(/\D/g, "").slice(0, 6))}
                    disabled={isSubmitting}
                    className="h-12 w-full rounded-xl border border-slate-300 bg-white px-4 text-base tracking-[0.2em] text-slate-900 outline-none transition placeholder:text-slate-500 focus:border-orange-500 focus:ring-4 focus:ring-orange-100 disabled:bg-slate-50"
                    placeholder="Nhập 6 chữ số"
                  />
                </div>
                <div className="space-y-2">
                  <label htmlFor="reset-new-password" className="text-sm font-semibold text-slate-800">
                    Mật khẩu mới
                  </label>
                  <input
                    id="reset-new-password"
                    name="newPassword"
                    type="password"
                    autoComplete="new-password"
                    minLength={10}
                    maxLength={128}
                    required
                    value={newPassword}
                    onChange={(event) => setNewPassword(event.target.value)}
                    disabled={isSubmitting}
                    className="h-12 w-full rounded-xl border border-slate-300 bg-white px-4 text-base text-slate-900 outline-none transition placeholder:text-slate-500 focus:border-orange-500 focus:ring-4 focus:ring-orange-100 disabled:bg-slate-50"
                    placeholder="Ít nhất 10 ký tự"
                  />
                </div>
                <div className="space-y-2">
                  <label htmlFor="reset-confirm-password" className="text-sm font-semibold text-slate-800">
                    Xác nhận mật khẩu mới
                  </label>
                  <input
                    id="reset-confirm-password"
                    name="confirmPassword"
                    type="password"
                    autoComplete="new-password"
                    minLength={10}
                    maxLength={128}
                    required
                    value={confirmPassword}
                    onChange={(event) => setConfirmPassword(event.target.value)}
                    disabled={isSubmitting}
                    className="h-12 w-full rounded-xl border border-slate-300 bg-white px-4 text-base text-slate-900 outline-none transition placeholder:text-slate-500 focus:border-orange-500 focus:ring-4 focus:ring-orange-100 disabled:bg-slate-50"
                    placeholder="Nhập lại mật khẩu mới"
                  />
                </div>
                <button
                  type="submit"
                  disabled={isSubmitting}
                  className="flex h-12 w-full items-center justify-center gap-2 rounded-xl bg-orange-600 px-4 text-base font-semibold text-white transition hover:bg-orange-700 focus-visible:outline-none focus-visible:ring-4 focus-visible:ring-orange-200 disabled:cursor-not-allowed disabled:bg-orange-300"
                >
                  {isSubmitting ? "Đang cập nhật..." : "Đặt lại mật khẩu"}
                </button>
                <button
                  type="button"
                  onClick={() => {
                    setFormError(null);
                    setNotice(null);
                    setView("forgot");
                  }}
                  className="min-h-10 w-full rounded-xl px-4 text-sm font-semibold text-slate-700 hover:bg-slate-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-orange-500"
                >
                  Gửi mã khác hoặc đổi email
                </button>
              </form>
            )}

          </div>
        </section>
      </div>
    </main>
  );
}
