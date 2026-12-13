"use client";

import React, { type FormEvent, useEffect, useState } from "react";
import { ArrowRight, LockKeyhole, ShieldCheck } from "lucide-react";
import Image from "next/image";
import { AuthApiError } from "@/lib/auth-session";
import { useAuth } from "@/lib/auth-provider";

export default function AdminLoginPage() {
  const { status, errorMessage, signIn } = useAuth();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [formError, setFormError] = useState<string | null>(null);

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

  const isChecking = status === "checking";
  const visibleError = formError ?? (status === "unavailable" ? errorMessage : null);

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
              <h2 className="text-2xl font-bold tracking-tight text-slate-950">Đăng nhập</h2>
              <p className="mt-2 text-sm leading-6 text-slate-600">
                Nhập email và mật khẩu tài khoản quản trị của bạn.
              </p>
            </div>

            {visibleError && (
              <div
                role="alert"
                className="mb-5 rounded-xl border border-red-200 bg-red-50 px-4 py-3 text-sm leading-6 text-red-800"
              >
                {visibleError}
              </div>
            )}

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
                <input
                  id="admin-password"
                  name="password"
                  type="password"
                  autoComplete="current-password"
                  required
                  value={password}
                  onChange={(event) => setPassword(event.target.value)}
                  disabled={isChecking || isSubmitting}
                  className="h-12 w-full rounded-xl border border-slate-300 bg-white px-4 text-base text-slate-900 outline-none transition placeholder:text-slate-500 focus:border-orange-500 focus:ring-4 focus:ring-orange-100 disabled:bg-slate-50"
                  placeholder="Nhập mật khẩu"
                />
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

            <p className="mt-7 border-t border-slate-200 pt-5 text-xs leading-5 text-slate-600">
              Phiên quản trị được xác minh bởi Auth Service. Token làm mới được lưu trong cookie
              HttpOnly; trang này không cung cấp chế độ bỏ qua đăng nhập.
            </p>
          </div>
        </section>
      </div>
    </main>
  );
}
