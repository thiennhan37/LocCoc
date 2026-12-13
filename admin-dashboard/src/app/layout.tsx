import type { Metadata } from "next";
import { Geist, Geist_Mono } from "next/font/google";
import "./globals.css";
import { AppProviders } from "@/lib/query-provider";

const geistSans = Geist({
  variable: "--font-geist-sans",
  subsets: ["latin"],
});

const geistMono = Geist_Mono({
  variable: "--font-geist-mono",
  subsets: ["latin"],
});

export const metadata: Metadata = {
  title: "LocCoc Admin | Quản trị nền tảng",
  description:
    "Trang quản trị nền tảng chia sẻ khoảnh khắc LocCoc (Moments, Friends, Live Widgets), gói Gold/Plus và thanh toán PayOS.",
};

export default function RootLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return (
    <html
      lang="vi"
      className={`${geistSans.variable} ${geistMono.variable} h-full antialiased`}
    >
      <body className="min-h-full flex flex-col bg-white text-slate-900 selection:bg-slate-200 selection:text-slate-900">
        <AppProviders>{children}</AppProviders>
      </body>
    </html>
  );
}
