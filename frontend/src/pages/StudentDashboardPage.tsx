import { useEffect, useState } from "react";
// add with the imports
import { AttendanceCalendar } from "@/components/AttendanceCalendar";

import { apiRequest } from "@/api/client";

type Data = {
  overall: string | null;
  subjects: { subject_id: string; type: string; percentage: string | null }[];
  history: { session_id: string; date: string; status: string }[];
  months: { month: string; percentage: string | null }[];
};
type Named = { id: string; name: string };
type Klass = { id: string; attendance_threshold: number };
type Request = { id: string; session_id: string; status: string };

const show = (p: string | null) => (p === null ? "N/A" : `${p}%`);

export function StudentDashboardPage() {
  const [data, setData] = useState<Data>();
  const [names, setNames] = useState<Record<string, string>>({});
  const [threshold, setThreshold] = useState(75);
  const [requests, setRequests] = useState<Request[]>([]);
  const [message, setMessage] = useState("Loading…");

  useEffect(() => {
    async function load() {
      const me = await apiRequest<{ memberships: { class_id: string; role: string }[] }>("/auth/me");
      const mine = me.memberships.find((m) => m.role === "student") ?? me.memberships[0];
      if (!mine) return setMessage("You are not linked to a class yet.");
      const [summary, subjects, classes, sent] = await Promise.all([
        apiRequest<Data>(`/me/attendance?class_id=${mine.class_id}`),
        apiRequest<Named[]>(`/classes/${mine.class_id}/subjects`),
        apiRequest<Klass[]>("/classes"),
        apiRequest<Request[]>("/corrections"),
      ]);
      setData(summary);
      setNames(Object.fromEntries(subjects.map((s) => [s.id, s.name])));
      setThreshold(Number(classes.find((c) => c.id === mine.class_id)?.attendance_threshold ?? 75));
      setRequests(sent);
      setMessage("");
    }
    load().catch((e: Error) => setMessage(e.message));
  }, []);

  async function ask(sessionId: string) {
    const reason = window.prompt("Why should this be marked present? (5+ characters)");
    if (!reason) return;
    try {
      const made = await apiRequest<Request>("/corrections", {
        method: "POST",
        body: JSON.stringify({ session_id: sessionId, requested_status: "present", reason }),
      });
      setRequests((r) => [made, ...r]);
      setMessage("Request sent.");
    } catch (e) {
      setMessage((e as Error).message);
    }
  }

  const low = (p: string | null) => (p !== null && Number(p) < threshold ? "text-red-600" : "");

  return (
    <div className="mx-auto max-w-lg space-y-3 p-4">
      <h1 className="text-2xl font-bold">My attendance</h1>
      <p role="status">{message}</p>
      {data && (
        <>
          <p className={`text-4xl font-bold ${low(data.overall)}`}>{show(data.overall)}</p>
          {data.subjects.map((s) => (
            <p key={s.subject_id + s.type} className={low(s.percentage)}>
              {names[s.subject_id] ?? "Subject"} ({s.type}): {show(s.percentage)}
            </p>
          ))}
          {data.months.map((m) => <p key={m.month} className={low(m.percentage)}>{m.month}: {show(m.percentage)}</p>)}
          
// add above the History heading
          <AttendanceCalendar history={data.history} />
          <h2 className="text-xl font-bold">History</h2>
          {[...data.history]
            .sort((a, b) => b.date.localeCompare(a.date))
            .map((h) => {
              const sent = requests.find((r) => r.session_id === h.session_id);
              return (
                <div key={h.session_id} className="flex justify-between gap-2">
                  <span>{h.date}: {h.status}</span>
                  {sent ? (
                    <span>Request {sent.status}</span>
                  ) : (
                    h.status === "absent" && (
                      <button className="underline" onClick={() => void ask(h.session_id)}>
                        Request correction
                      </button>
                    )
                  )}
                </div>
              );
            })}
        </>
      )}
    </div>
  );
}