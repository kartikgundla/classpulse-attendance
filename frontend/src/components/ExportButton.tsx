import { useState } from "react";

import { supabase } from "@/api/supabase";

const API = (import.meta.env.VITE_API_BASE_URL?.trim() || "http://localhost:8000/api/v1").replace(/\/+$/, "");

export function ExportButton({ classId }: { classId: string }) {
  const [message, setMessage] = useState("");

  async function download() {
    setMessage("Preparing…");
    try {
      const token = (await supabase?.auth.getSession())?.data.session?.access_token;
      const res = await fetch(`${API}/classes/${classId}/reports/export`, {
        headers: { Authorization: `Bearer ${token}` },
      });
      if (!res.ok) throw new Error(`Export failed (${res.status})`);
      const url = URL.createObjectURL(await res.blob());
      Object.assign(document.createElement("a"), { href: url, download: "attendance.xlsx" }).click();
      URL.revokeObjectURL(url);
      setMessage("");
    } catch (e) {
      setMessage((e as Error).message);
    }
  }

  return (
    <div>
      <button className="w-full rounded-lg border p-3" onClick={() => void download()}>Export Excel</button>
      <p role="status">{message}</p>
    </div>
  );
}