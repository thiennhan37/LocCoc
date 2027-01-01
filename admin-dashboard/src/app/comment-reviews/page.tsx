"use client";

import Link from "next/link";
import { FormEvent, useState } from "react";

const gateway = process.env.NEXT_PUBLIC_API_URL || "http://localhost:8080";
type Item = {
  id: string;
  postId: string;
  version: number;
  body: string;
  prediction: string | null;
  authorRequested: boolean;
};
type DisplayLevel = "CLEAN" | "OFFENSIVE" | "HATE";
type Prediction = { label: string; probabilities: Record<string, number>; truncated: boolean; model_version: string };

function Scores({ value }: { value: string | null }) {
  if (!value) return <p>Chưa có dự đoán AI</p>;
  const result: Prediction = JSON.parse(value);
  return <div className="text-sm text-slate-300">
    <p>Dự đoán AI (tham khảo) · {result.label}</p>
    <p>{Object.entries(result.probabilities).map(([label, p]) => label + " " + (100 * p).toFixed(1) + "%").join(" · ")}</p>
    <small>{result.model_version}{result.truncated && " · Văn bản đã bị cắt"}</small>
  </div>;
}

export default function CommentReviews() {
  const [token, setToken] = useState("");
  const [items, setItems] = useState<Item[]>([]);
  const [message, setMessage] = useState("");
  const [busy, setBusy] = useState(false);

  async function load(access: string) {
    const response = await fetch(gateway + "/admin/comment-reviews", {
      cache: "no-store", headers: { Authorization: "Bearer " + access },
    });
    if (!response.ok) throw new Error("Không thể tải hàng chờ (HTTP " + response.status + ").");
    setItems(await response.json());
  }

  async function run(action: () => Promise<void>) {
    setBusy(true);
    setMessage("");
    try { await action(); }
    catch (e) { setMessage(e instanceof Error ? e.message : "Không thể kết nối."); }
    finally { setBusy(false); }
  }

  function login(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const data = new FormData(event.currentTarget);
    void run(async () => {
      const response = await fetch(gateway + "/auth/login", {
        method: "POST", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ email: data.get("email"), password: data.get("password") }),
      });
      if (!response.ok) throw new Error("Đăng nhập thất bại.");
      const session = await response.json();
      if (!session.accessToken) throw new Error("Không nhận được phiên đăng nhập.");
      await load(session.accessToken);
      setToken(session.accessToken);
    });
  }

  function decide(item: Item, displayLevel: DisplayLevel | null) {
    void run(async () => {
      const approved = displayLevel && (!item.authorRequested || displayLevel !== "HATE");
      const response = await fetch(gateway + "/admin/comment-reviews/" + item.postId + "/" + item.id, {
        method: "POST", headers: { Authorization: "Bearer " + token, "Content-Type": "application/json" },
        body: JSON.stringify({ version: item.version, status: approved ? "APPROVED" : "REJECTED", displayLevel }),
      });
      if (response.status === 409) {
        await load(token);
        throw new Error("Bình luận đã thay đổi. Hàng chờ vừa được cập nhật.");
      }
      if (!response.ok) throw new Error("Không thể ghi quyết định (HTTP " + response.status + ").");
      await load(token);
    });
  }

  return <main className="mx-auto max-w-3xl space-y-5 p-8">
    <Link href="/">← Dashboard</Link>
    <h1 className="text-2xl font-semibold">Duyệt bình luận</h1>
    {message && <p role="alert">{message}</p>}
    {!token ? <form className="grid max-w-sm gap-3" onSubmit={login}>
      <label>Email quản trị <input className="border p-2 w-full" type="email" name="email" required /></label>
      <label>Mật khẩu <input className="border p-2 w-full" type="password" name="password" required /></label>
      <button disabled={busy}>Đăng nhập</button>
    </form> : <>
      <div className="flex gap-5"><button disabled={busy} onClick={() => void run(() => load(token))}>Tải lại</button>
      <button disabled={busy} onClick={() => { setToken(""); setItems([]); }}>Đóng phiên duyệt</button></div>
      {!items.length && <p>Hàng chờ trống.</p>}
      {items.map(item => <article key={`${item.id}-${item.version}`} className="space-y-2 border-t py-4">
        {item.authorRequested && <p className="text-sm">Tác giả yêu cầu xem xét lại</p>}
        <p className="whitespace-pre-wrap break-words">{item.body}</p>
        <Scores value={item.prediction} />
        <form className="flex flex-wrap items-end gap-4" onSubmit={event => {
          event.preventDefault();
          const level = new FormData(event.currentTarget).get("displayLevel") as DisplayLevel;
          decide(item, level);
        }}>
          <label className="grid gap-1">
            {item.authorRequested ? "Nhãn sau khi xem xét" : "Phạm vi hiển thị"}
            <select name="displayLevel" className="rounded border bg-slate-900 p-1" defaultValue="" required>
              <option value="" disabled>Chọn phạm vi</option>
              <option value="CLEAN">Hiển thị mặc định (CLEAN)</option>
              <option value="OFFENSIVE">Khi người xem mở rộng (OFFENSIVE)</option>
              <option value="HATE">{item.authorRequested ? "Giữ chặn bình luận (HATE)" : "Chỉ chủ bài khi chọn Xem tất cả (HATE)"}</option>
            </select>
          </label>
          <button disabled={busy}>{item.authorRequested ? "Lưu kết quả" : "Duyệt"}</button>
          <button type="button" disabled={busy} onClick={() => decide(item, null)}>Từ chối</button>
        </form>
      </article>)}
    </>}
  </main>;
}
