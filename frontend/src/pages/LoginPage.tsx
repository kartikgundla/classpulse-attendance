import { useState, type FormEvent } from "react";

import { supabase } from "@/api/supabase";

const field = "w-full rounded-lg border border-slate-400 bg-transparent p-3";

export function LoginPage() {
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [message, setMessage] = useState("");
  const [busy, setBusy] = useState(false);

  async function run(mode: "in" | "up" | "reset", event?: FormEvent) {
    event?.preventDefault();
    if (!supabase) return setMessage("Supabase is not configured.");
    if (!email || (mode !== "reset" && !password)) return setMessage("Fill in the fields first.");
    setBusy(true);
    const { error } =
      mode === "in"
        ? await supabase.auth.signInWithPassword({ email, password })
        : mode === "up"
          ? await supabase.auth.signUp({ email, password })
          : await supabase.auth.resetPasswordForEmail(email);
    setBusy(false);
    const done = { in: "Signed in.", up: "Check your email to confirm.", reset: "Reset email sent." };
    setMessage(error ? error.message : done[mode]);
  }

  return (
    <form onSubmit={(e) => void run("in", e)} className="mx-auto max-w-sm space-y-3 p-4">
      <h1 className="text-2xl font-bold">Sign in to ClassPulse</h1>
      <input className={field} type="email" aria-label="Email" placeholder="Email"
        value={email} onChange={(e) => setEmail(e.target.value)} />
      <input className={field} type="password" aria-label="Password" placeholder="Password"
        value={password} onChange={(e) => setPassword(e.target.value)} />
      <button disabled={busy} className="w-full rounded-lg bg-indigo-600 p-3 text-white">Sign in</button>
      <button type="button" disabled={busy} onClick={() => void run("up")} className="w-full p-2">Create account</button>
      <button type="button" disabled={busy} onClick={() => void run("reset")} className="w-full p-2">Forgot password</button>
      <p role="status">{message}</p>
    </form>
  );
}