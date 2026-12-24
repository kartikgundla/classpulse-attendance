import { useCallback, useEffect, useState } from "react";
import { Link } from "react-router-dom";
// add with the imports
import { ExportButton } from "@/components/ExportButton";

import { apiRequest } from "@/api/client";

type Item = { id: string; name: string };
type Session = { id: string; session_date: string; period_label: string; session_type: string; status: string };
type Correction = { id: string; class_id: string; existing_status: string; requested_status: string; reason: string; status: string };
const box = "w-full rounded-lg border bg-transparent p-3";

export function SessionsPage() {
  const [classId, setClassId] = useState("");
  const [subjects, setSubjects] = useState<Item[]>([]);
  const [batches, setBatches] = useState<Item[]>([]);
  const [sessions, setSessions] = useState<Session[]>([]);
  const [requests, setRequests] = useState<Correction[]>([]);
  const [message, setMessage] = useState("");

  const fail = (e: Error) => setMessage(e.message);
  const load = useCallback(async () => {
    const me = await apiRequest<{ memberships: { class_id: string; role: string }[] }>("/auth/me");
    const id = me.memberships.find((m) => m.role !== "student")?.class_id;
    if (!id) return setMessage("You are not a CR of any class.");
    setClassId(id);
    setSubjects(await apiRequest<Item[]>(`/classes/${id}/subjects`));
    setBatches(await apiRequest<Item[]>(`/classes/${id}/batches`));
    setSessions(await apiRequest<Session[]>(`/classes/${id}/sessions`));
    const all = await apiRequest<Correction[]>("/corrections");
    setRequests(all.filter((r) => r.class_id === id && r.status === "pending"));
  }, []);

  useEffect(() => {
    load().catch(fail);
  }, [load]);

  async function send(path: string, method: string, body?: object) {
    try {
      await apiRequest(path, { method, body: body && JSON.stringify(body) });
      setMessage("Done.");
      await load();
    } catch (e) {
      fail(e as Error);
    }
  }

  return (
    <div className="mx-auto max-w-lg space-y-3 p-4">
      <h1 className="text-2xl font-bold">Sessions</h1>
      <p role="status">{message}</p>
      
    // add above 
      {classId && <ExportButton classId={classId} />}

      <form className="space-y-2" onSubmit={(e) => {
        e.preventDefault();
        const f = Object.fromEntries(new FormData(e.currentTarget));
        void send(`/classes/${classId}/sessions`, "POST", {
          ...f, batch_id: f.batch_id || null, session_type: f.batch_id ? "practical" : "lecture",
        });
      }}>
        <select name="subject_id" required className={box} aria-label="Subject">
          {subjects.map((s) => <option key={s.id} value={s.id}>{s.name}</option>)}
        </select>
        <select name="batch_id" className={box} aria-label="Batch">
          <option value="">Lecture (whole class)</option>
          {batches.map((b) => <option key={b.id} value={b.id}>Practical: {b.name}</option>)}
        </select>
        <input name="session_date" type="date" required className={box} aria-label="Date" />
        <input name="period_label" required placeholder="Period" className={box} aria-label="Period" />
        <button className="w-full rounded-lg bg-indigo-600 p-3 text-white">Create session</button>
      </form>
      {sessions.map((s) => (
        <div key={s.id} className="flex flex-wrap gap-3">
          <Link className="underline" to={`/take/${s.id}`}>
            {s.session_date} · {s.period_label} · {s.session_type}
          </Link>
          <span>{s.status}</span>
          {(["lock", "reopen", "cancel"] as const).map((a) => (
            <button key={a} className="underline"
              onClick={() => window.confirm(`${a} this session?`) && void send(`/sessions/${s.id}/status/${a}`, "POST")}>
              {a}
            </button>
          ))}
        </div>
      ))}
      <h2 className="text-xl font-bold">Pending corrections</h2>
      {requests.map((r) => (
        <div key={r.id} className="space-x-3">
          <span>{r.existing_status} → {r.requested_status}: {r.reason}</span>
          {(["approved", "rejected"] as const).map((d) => (
            <button key={d} className="underline" onClick={() => void send(`/corrections/${r.id}`, "PATCH", { decision: d })}>
              {d === "approved" ? "Approve" : "Reject"}
            </button>
          ))}
        </div>
      ))}
    </div>
  );
}