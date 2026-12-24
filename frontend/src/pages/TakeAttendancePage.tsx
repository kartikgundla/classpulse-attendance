import { useEffect, useState } from "react";
import { useParams } from "react-router-dom";

import { apiRequest } from "@/api/client";

type Status = "present" | "absent" | "late" | "excused" | "not_applicable";
type Student = { id: string; roll_number: string; full_name: string };
const colors = { present: "bg-green-700", absent: "bg-red-700", late: "bg-amber-600" };

export function TakeAttendancePage() {
  const { sessionId } = useParams();
  const [students, setStudents] = useState<Student[]>([]);
  const [marks, setMarks] = useState<Record<string, Status>>({});
  const [search, setSearch] = useState("");
  const [message, setMessage] = useState("Loading…");
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    const base = `/sessions/${sessionId}`;
    Promise.all([
      apiRequest<Student[]>(`${base}/students`),
      apiRequest<{ student_id: string; status: Status }[]>(`${base}/attendance`),
    ])
      .then(([list, saved]) => {
        setStudents(list);
        setMarks(Object.fromEntries(saved.map((r) => [r.student_id, r.status])));
        setMessage(list.length ? "" : "No eligible students.");
      })
      .catch((e: Error) => setMessage(e.message));
  }, [sessionId]);

  const count = (s: Status) => students.filter((x) => marks[x.id] === s).length;
  const unmarked = students.filter((x) => !marks[x.id]).length;
  const term = search.toLowerCase();

  async function submit() {
    if (!window.confirm(`Submit: ${count("present")} present, ${count("absent")} absent?`)) return;
    setBusy(true);
    try {
      await apiRequest(`/sessions/${sessionId}/submit`, {
        method: "POST",
        body: JSON.stringify({
          idempotency_key: crypto.randomUUID(),
          records: students.map((s) => ({ student_id: s.id, status: marks[s.id] })),
        }),
      });
      setMessage("Attendance submitted.");
    } catch (e) {
      setMessage((e as Error).message);
    }
    setBusy(false);
  }
  async function saveDraft() {
    const records = Object.entries(marks).map(([student_id, status]) => ({ student_id, status }));
    try {
      await apiRequest(`/sessions/${sessionId}/attendance`, { method: "PUT", body: JSON.stringify(records) });
      setMessage("Draft saved.");
    } catch (e) {
      setMessage((e as Error).message);
    }
  }
  return (
    <div className="mx-auto max-w-lg space-y-3 p-4">
      <h1 className="text-2xl font-bold">Take attendance</h1>
      <p>P {count("present")} · A {count("absent")} · L {count("late")} · Unmarked {unmarked}</p>
      <button className="w-full rounded-lg border p-3"
        onClick={() => setMarks(Object.fromEntries(students.map((s) => [s.id, "present" as const])))}>
        Mark all present
      </button>
      <input className="w-full rounded-lg border bg-transparent p-3" aria-label="Search"
        placeholder="Search roll or name" value={search} onChange={(e) => setSearch(e.target.value)} />
      {students
        .filter((s) => `${s.roll_number} ${s.full_name}`.toLowerCase().includes(term))
        .map((s) => (
          <div key={s.id} className="flex items-center gap-2">
            <span className="flex-1">{s.roll_number}. {s.full_name}</span>
            {(["present", "absent", "late"] as const).map((v) => (
              <button key={v} aria-label={v} aria-pressed={marks[s.id] === v}
                onClick={() => setMarks((m) => ({ ...m, [s.id]: v }))}
                className={`h-11 w-11 rounded-lg border ${marks[s.id] === v ? `${colors[v]} text-white` : ""}`}>
                {v.charAt(0).toUpperCase()}
              </button>
            ))}
          </div>
        ))}
      <button disabled={busy || !students.length || unmarked > 0} onClick={() => void submit()}
        className="w-full rounded-lg bg-indigo-600 p-3 text-white disabled:opacity-50">
        Submit
      </button>
       <button className="w-full rounded-lg border p-3" onClick={() => void saveDraft()}>Save draft</button>

      <p role="status">{message}</p>
    </div>
  );
}