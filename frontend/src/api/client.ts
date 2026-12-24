import { supabase } from "@/api/supabase";

const API_BASE_URL = (
  import.meta.env.VITE_API_BASE_URL?.trim() || "http://localhost:8000/api/v1"
).replace(/\/+$/, "");

export interface HealthResponse {
  status: "ok";
  service: string;
  version: string;
  environment: string;
  timezone: string;
  timestamp: string;
  supabase_configured: boolean;
}

export class ApiError extends Error {
  readonly status: number;
  readonly code: string;
  readonly requestId?: string;

  constructor(message: string, status: number, code = "api_error", requestId?: string) {
    super(message);
    this.name = "ApiError";
    this.status = status;
    this.code = code;
    this.requestId = requestId;
  }
}

export async function apiRequest<T>(path: string, init: RequestInit = {}): Promise<T> {
  const headers = new Headers(init.headers);
  if (!headers.has("Content-Type") && init.body && !(init.body instanceof FormData)) {
    headers.set("Content-Type", "application/json");
  }

  if (supabase) {
    const {
      data: { session },
    } = await supabase.auth.getSession();
    if (session?.access_token && !headers.has("Authorization")) {
      headers.set("Authorization", `Bearer ${session.access_token}`);
    }
  }

  const normalizedPath = path.startsWith("/") ? path : `/${path}`;
  const response = await fetch(`${API_BASE_URL}${normalizedPath}`, {
    ...init,
    headers,
  });

  if (!response.ok) {
    let message = `Request failed (${response.status})`;
    let code = `http_${response.status}`;
    let requestId: string | undefined;

    try {
      const data = (await response.json()) as {
        error?: { message?: string; code?: string; request_id?: string };
      };
      if (data.error?.message) message = data.error.message;
      if (data.error?.code) code = data.error.code;
      requestId = data.error?.request_id;
    } catch {
      // Non-JSON error body; fall back to status message.
    }

    throw new ApiError(message, response.status, code, requestId);
  }

  return (await response.json()) as T;
}

export function fetchHealth(): Promise<HealthResponse> {
  return apiRequest<HealthResponse>("/health");
}
