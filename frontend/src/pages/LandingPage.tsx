import { useQuery } from "@tanstack/react-query";
import {
  CheckCircle2,
  ClipboardCheck,
  FileSpreadsheet,
  ShieldCheck,
  Users,
  XCircle,
} from "lucide-react";

import { fetchHealth } from "@/api/client";
import { isSupabaseConfigured } from "@/api/supabase";

const CORE_CAPABILITIES = [
  {
    icon: ClipboardCheck,
    title: "Fast Lecture & Practical Marking",
    description:
      "Separate full-class lectures from batch-isolated practicals with draft saves, quick toggles, and atomic submissions.",
  },
  {
    icon: Users,
    title: "Role-Isolated Student Portal",
    description:
      "Students view only their own daily history, lecture/practical percentages, low-attendance alerts, and correction requests.",
  },
  {
    icon: FileSpreadsheet,
    title: "9-Sheet Excel Exports",
    description:
      "OpenPyXL workbooks generated from one centralized calculation engine with summaries, batch sheets, and defaulter lists.",
  },
  {
    icon: ShieldCheck,
    title: "Security & Privacy First",
    description:
      "Supabase Auth, Row Level Security, class-level RBAC, audit logs, and optional consent-based smart verification.",
  },
] as const;

export function LandingPage() {
  const healthQuery = useQuery({
    queryKey: ["system", "health"],
    queryFn: fetchHealth,
    retry: false,
  });

  return (
    <div className="space-y-12">
      <section className="max-w-2xl space-y-5">
        <p className="text-sm font-medium tracking-wide text-blue-600 uppercase dark:text-blue-400">
          Phase 1 Foundation
        </p>
        <h1 className="text-3xl font-bold tracking-tight text-slate-900 sm:text-4xl dark:text-white">
          Student attendance management built for Class Representatives
        </h1>
        <p className="text-base leading-relaxed text-slate-600 sm:text-lg dark:text-slate-300">
          Replace fragile spreadsheets with fast mobile attendance marking, accurate weighted
          percentages, student self-service, and formatted Excel reports—without hardcoding a
          single class, batch, or semester.
        </p>
      </section>

      <section
        aria-label="System connection status"
        className="grid gap-4 sm:grid-cols-2"
      >
        <div className="rounded-xl border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
          <div className="flex items-start justify-between gap-3">
            <div>
              <h2 className="text-sm font-semibold text-slate-900 dark:text-white">
                Backend API (`/api/v1/health`)
              </h2>
              <p className="mt-1 text-sm text-slate-600 dark:text-slate-400">
                {healthQuery.isLoading && "Checking FastAPI service..."}
                {healthQuery.isSuccess &&
                  `${healthQuery.data.service} v${healthQuery.data.version} · ${healthQuery.data.timezone}`}
                {healthQuery.isError &&
                  "Not reachable right now. Start uvicorn locally to verify live connectivity."}
              </p>
            </div>
            {healthQuery.isSuccess ? (
              <CheckCircle2 className="h-5 w-5 shrink-0 text-green-700 dark:text-green-400" aria-hidden="true" />
            ) : healthQuery.isError ? (
              <XCircle className="h-5 w-5 shrink-0 text-amber-600 dark:text-amber-400" aria-hidden="true" />
            ) : null}
          </div>
        </div>

        <div className="rounded-xl border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
          <div className="flex items-start justify-between gap-3">
            <div>
              <h2 className="text-sm font-semibold text-slate-900 dark:text-white">
                Supabase Auth Configuration
              </h2>
              <p className="mt-1 text-sm text-slate-600 dark:text-slate-400">
                {isSupabaseConfigured
                  ? "Publishable key detected. Auth workflows activate in Phase 2."
                  : "Not configured yet. Copy frontend/.env.example to .env.local before Phase 2."}
              </p>
            </div>
            {isSupabaseConfigured ? (
              <CheckCircle2 className="h-5 w-5 shrink-0 text-green-700 dark:text-green-400" aria-hidden="true" />
            ) : (
              <ShieldCheck className="h-5 w-5 shrink-0 text-slate-400" aria-hidden="true" />
            )}
          </div>
        </div>
      </section>

      <section aria-labelledby="capabilities-heading" className="space-y-4">
        <h2
          id="capabilities-heading"
          className="text-lg font-semibold tracking-tight text-slate-900 dark:text-white"
        >
          Planned Core Architecture
        </h2>
        <div className="grid gap-4 sm:grid-cols-2">
          {CORE_CAPABILITIES.map(({ icon: Icon, title, description }) => (
            <article
              key={title}
              className="rounded-xl border border-slate-200 bg-white p-5 transition hover:border-slate-300 dark:border-slate-800 dark:bg-slate-900 dark:hover:border-slate-700"
            >
              <Icon className="h-5 w-5 text-blue-600 dark:text-blue-400" aria-hidden="true" />
              <h3 className="mt-3 text-sm font-semibold text-slate-900 dark:text-white">{title}</h3>
              <p className="mt-1.5 text-sm leading-relaxed text-slate-600 dark:text-slate-400">
                {description}
              </p>
            </article>
          ))}
        </div>
      </section>
    </div>
  );
}
