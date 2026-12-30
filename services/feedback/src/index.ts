import { Ledger } from "./ledger";
import { fileIssue, type LinearConfig } from "./linear";
import { maxBodyBytes, parseReport, readScreenshot, Rejected } from "./report";

export interface Env extends LinearConfig {
  DB: D1Database;
  RATE_LIMITER: RateLimit;
  DAILY_LIMIT: string;
}

export default {
  async fetch(request, env): Promise<Response> {
    try {
      return await handle(request, env);
    } catch (error) {
      if (error instanceof Rejected) return answer(error.status, error.code);
      // Never log the report itself.
      console.error(error instanceof Error ? error.message : "Unknown error");
      return answer(503, "try_later", 300);
    }
  },
} satisfies ExportedHandler<Env>;

async function handle(request: Request, env: Env): Promise<Response> {
  if (new URL(request.url).pathname !== "/v1/reports") return answer(404, "not_found");
  if (request.method !== "POST") return answer(405, "post_only");
  // Browsers always send Origin on a cross-site POST and the app never does.
  if (request.headers.has("origin")) return answer(403, "app_only");

  // Used for this check only. The address is never stored or logged.
  const address = request.headers.get("cf-connecting-ip") ?? "unknown";
  if (!(await env.RATE_LIMITER.limit({ key: address })).success) return answer(429, "slow_down", 60);

  const length = Number(request.headers.get("content-length") ?? NaN);
  if (!Number.isInteger(length)) return answer(411, "length_required");
  if (length > maxBodyBytes) return answer(413, "too_large");

  const form = await request.formData().catch(() => {
    throw new Rejected(400, "bad_form");
  });
  const report = parseReport(form, await readScreenshot(form));

  const ledger = new Ledger(env.DB);
  switch (await ledger.claim(report.id, Number(env.DAILY_LIMIT) || 0)) {
    case "filed":
      return answer(200, "filed");
    case "busy":
      return answer(409, "in_progress", 120);
    case "full":
      return answer(429, "daily_limit", 6 * 60 * 60);
    case "claimed":
      await fileIssue(env, report);
      await ledger.markFiled(report.id);
      return answer(201, "filed");
  }
}

function answer(status: number, code: string, retryAfter?: number): Response {
  const headers = new Headers({ "cache-control": "no-store" });
  if (retryAfter) headers.set("retry-after", String(retryAfter));
  return Response.json({ code }, { status, headers });
}
