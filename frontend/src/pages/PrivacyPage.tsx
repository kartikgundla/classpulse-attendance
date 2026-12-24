import { Link } from "react-router-dom";

export function PrivacyPage() {
  return (
    <article className="max-w-2xl space-y-6">
      <div className="space-y-2">
        <h1 className="text-2xl font-bold tracking-tight text-slate-900 sm:text-3xl dark:text-white">
          Privacy & Responsible Attendance
        </h1>
        <p className="text-sm text-slate-600 dark:text-slate-400">
          How ClassPulse handles student records and optional verification modules.
        </p>
      </div>

      <section className="space-y-2">
        <h2 className="text-base font-semibold text-slate-900 dark:text-white">
          Minimal Attendance Data
        </h2>
        <p className="text-sm leading-relaxed text-slate-600 dark:text-slate-300">
          Students can access only their own attendance records. ClassPulse does not collect
          continuous background location or store raw passwords, authentication tokens, or biometric
          data in offline browser storage.
        </p>
      </section>

      <section className="space-y-2">
        <h2 className="text-base font-semibold text-slate-900 dark:text-white">
          Optional Location & Biometric Verification
        </h2>
        <p className="text-sm leading-relaxed text-slate-600 dark:text-slate-300">
          Room-area GPS verification (planned for Phase 8) is approximate location evidence only and
          always retains a manual review fallback. Face verification (planned for Phase 9) is
          disabled by default, requires explicit informed consent and institutional approval, and
          never replaces non-biometric manual attendance.
        </p>
      </section>

      <Link
        to="/"
        className="inline-flex text-sm font-medium text-blue-600 hover:underline dark:text-blue-400"
      >
        ← Back to overview
      </Link>
    </article>
  );
}
