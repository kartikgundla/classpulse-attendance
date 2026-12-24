import { useState } from "react";

type Entry = { date: string; status: string };
const colors: Record<string, string> = {
  present: "bg-green-700 text-white",
  absent: "bg-red-700 text-white",
  late: "bg-amber-600 text-white",
  excused: "bg-blue-600 text-white",
};

export function AttendanceCalendar({ history }: { history: Entry[] }) {
  const [month, setMonth] = useState(() => new Date().toLocaleDateString("en-CA").slice(0, 7));
  const [picked, setPicked] = useState("");
  const [year = 0, number = 1] = month.split("-").map(Number);
  const days = new Date(year, number, 0).getDate();
  const offset = new Date(year, number - 1, 1).getDay();
  const on = (date: string) => history.filter((h) => h.date === date);
  // A day with mixed results shows the worst one.
  const worst = (list: Entry[]) =>
    ["absent", "late", "excused", "present"].find((s) => list.some((h) => h.status === s));

  return (
    <div className="space-y-2">
      <input type="month" aria-label="Month" value={month}
        onChange={(e) => e.target.value && setMonth(e.target.value)}
        className="w-full rounded-lg border bg-transparent p-3" />
      <div className="grid grid-cols-7 gap-1 text-center">
        {["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"].map((d) => <span key={d}>{d}</span>)}
        {Array.from({ length: offset }, (_, i) => <span key={`gap${i}`} />)}
        {Array.from({ length: days }, (_, i) => {
          const date = `${month}-${String(i + 1).padStart(2, "0")}`;
          const status = worst(on(date));
          return (
            <button key={date} aria-label={`${date} ${status ?? "no class"}`}
              onClick={() => setPicked(date)}
              className={`rounded p-2 ${status ? colors[status] : ""}`}>
              {i + 1}
            </button>
          );
        })}
      </div>
      {picked && <p>{picked}: {on(picked).map((h) => h.status).join(", ") || "no class"}</p>}
    </div>
  );
}