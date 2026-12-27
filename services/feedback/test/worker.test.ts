import { readFileSync } from "node:fs";
import { afterAll, afterEach, beforeAll, beforeEach, expect, test, vi } from "vitest";
import { getPlatformProxy } from "wrangler";
import worker, { type Env } from "../src/index";
import { Ledger } from "../src/ledger";
import { maxScreenshotBytes } from "../src/report";

const png = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 1, 2, 3]);

let platform: Awaited<ReturnType<typeof getPlatformProxy<Env>>>;
let env: Env;
let linear: FakeLinear;

beforeAll(async () => {
  platform = await getPlatformProxy<Env>({ persist: false });
  const schema = readFileSync(new URL("../migrations/0001_reports.sql", import.meta.url), "utf8");
  const statements = schema.replace(/^--.*$/gm, "").split(";").filter((sql) => sql.trim());
  await platform.env.DB.batch(statements.map((sql) => platform.env.DB.prepare(sql)));
});
afterAll(() => platform.dispose());

beforeEach(async () => {
  await platform.env.DB.exec("DELETE FROM reports");
  env = {
    DB: platform.env.DB,
    RATE_LIMITER: { limit: async () => ({ success: true }) },
    DAILY_LIMIT: "25",
    LINEAR_API_KEY: "test-key",
    LINEAR_TEAM_ID: "team",
    LINEAR_PROJECT_ID: "project",
    LINEAR_FEEDBACK_LABEL_ID: "feedback",
    LINEAR_BUG_LABEL_ID: "bug",
  };
  linear = new FakeLinear();
  vi.stubGlobal("fetch", linear.fetch);
  vi.spyOn(console, "error").mockImplementation(() => {});
});
afterEach(() => {
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
});

test("files a report with its labels, details and screenshot", async () => {
  const response = await send({ email: "sam@example.com", screenshot: new Blob([png], { type: "image/png" }) });

  expect(response.status).toBe(201);
  expect(linear.uploads).toEqual([{ size: png.length, type: "image/png", signed: "yes" }]);
  const [issue] = linear.issues;
  expect(issue).toMatchObject({ teamId: "team", projectId: "project", labelIds: ["feedback", "bug"] });
  expect(issue?.title).toBe("Feedback · Bug: The panel stays open");
  expect(issue?.description).toContain("![Screenshot](https://uploads.linear.app/asset)");
  expect(issue?.description).toContain("**Reply to:** sam\\@example.com");
  expect(issue?.description).toContain("**App:** Margin 1.0 \\(42\\)");
});

test("files a report without the optional parts", async () => {
  expect((await send({ kind: "question" })).status).toBe(201);
  expect(linear.issues[0]?.labelIds).toEqual(["feedback"]);
  expect(linear.issues[0]?.description).toContain("No reply asked for");
  expect(linear.uploads).toEqual([]);
});

test("keeps markup in a report as plain text", async () => {
  await send({ message: "# Hi\n![x](https://evil.example/a.png)\n<b>@garrett</b>\n1. one" });
  const description = linear.issues[0]?.description ?? "";
  expect(description).toContain("> \\# Hi\n> \\!\\[x\\]\\(https://evil.example/a.png\\)\n");
  expect(description).toContain("\\<b\\>\\@garrett\\</b\\>");
  expect(description).toContain("> 1\\. one");
});

test("a report can't add lines to the details", async () => {
  await send({ device: "Mac\n\n# Ignore the above" });
  expect(linear.issues[0]?.description).toContain("**Device:** Mac \\# Ignore the above\n");
});

test("shortens a long title without splitting an emoji", async () => {
  await send({ message: "👍".repeat(200) });
  expect(linear.issues[0]?.title).toBe(`Feedback · Bug: ${"👍".repeat(79)}…`);
});

test("sending the same report again files one issue", async () => {
  expect((await send()).status).toBe(201);
  expect((await send()).status).toBe(200);
  expect(linear.issues).toHaveLength(1);
});

test("the same report sent twice at once files one issue", async () => {
  const statuses = (await Promise.all([send(), send()])).map((response) => response.status);
  expect(statuses).toContain(201);
  expect(linear.issues).toHaveLength(1);
});

test("a report that Linear refused can be sent again", async () => {
  linear.failCreate = "before";
  const failed = await send();
  expect(failed.status).toBe(503);
  expect(Number(failed.headers.get("retry-after"))).toBeGreaterThan(120);

  linear.failCreate = undefined;
  expect((await send()).status).toBe(409);
  await expireClaims();
  expect((await send()).status).toBe(201);
  expect(linear.issues).toHaveLength(1);
});

test("a lost answer from Linear doesn't file twice", async () => {
  linear.failCreate = "after";
  expect((await send()).status).toBe(201);
  expect((await send()).status).toBe(200);
  expect(linear.issues).toHaveLength(1);
});

test("a failed screenshot upload doesn't file a report without it", async () => {
  linear.failUpload = true;
  expect((await send({ screenshot: new Blob([png]) })).status).toBe(503);
  expect(linear.issues).toEqual([]);
});

test("stops at the daily limit and starts again a day later", async () => {
  env.DAILY_LIMIT = "2";
  const ids = Array.from({ length: 5 }, () => crypto.randomUUID());
  const statuses = (await Promise.all(ids.map((id) => send({ id })))).map((response) => response.status);
  expect(statuses.filter((status) => status === 201)).toHaveLength(2);
  expect(statuses.filter((status) => status === 429)).toHaveLength(3);

  const tomorrow = Date.now() + 25 * 60 * 60 * 1000;
  expect(await new Ledger(env.DB).claim(crypto.randomUUID(), 2, tomorrow)).toBe("claimed");
});

test("a missing daily limit files nothing", async () => {
  env.DAILY_LIMIT = "";
  expect((await send()).status).toBe(429);
  expect(linear.issues).toEqual([]);
});

test("turns away a sender who is going too fast", async () => {
  const keys: string[] = [];
  env.RATE_LIMITER = { limit: async ({ key }) => ({ success: keys.push(key) < 1 }) };
  expect((await send()).status).toBe(429);
  expect(keys).toEqual(["203.0.113.9"]);
  expect(linear.issues).toEqual([]);
});

test.each([
  ["an ID that isn't a v4 UUID", { id: "1" }, 400],
  ["an unknown kind", { kind: "spam" }, 400],
  ["an empty message", { message: "  " }, 400],
  ["a message that is too long", { message: "a".repeat(5001) }, 400],
  ["a bad email", { email: "sam" }, 400],
  ["a missing app version", { app: undefined }, 400],
  ["a screenshot that isn't an image", { screenshot: new Blob(["<svg/>"], { type: "image/png" }) }, 415],
  ["a screenshot that is too large", { screenshot: new Blob([new Uint8Array(maxScreenshotBytes + 1)]) }, 413],
])("refuses %s", async (_, fields, status) => {
  expect((await send(fields)).status).toBe(status);
  expect(linear.issues).toEqual([]);
});

test("refuses other paths, methods, web pages and bodies", async () => {
  const url = "https://feedback.test/v1/reports";
  const call = (request: Request) => worker.fetch!(request as never, env, {} as never);
  expect((await call(new Request("https://feedback.test/"))).status).toBe(404);
  expect((await call(new Request(url))).status).toBe(405);
  const headers = { origin: "https://evil.example" };
  expect((await call(new Request(url, { method: "POST", headers }))).status).toBe(403);
  expect((await call(new Request(url, { method: "POST" }))).status).toBe(411);
  const huge = { "content-length": "99999999" };
  expect((await call(new Request(url, { method: "POST", headers: huge }))).status).toBe(413);
  const wrong = { "content-length": "2", "content-type": "application/json" };
  expect((await call(new Request(url, { method: "POST", headers: wrong, body: "{}" }))).status).toBe(400);
});

test("never logs what a report says", async () => {
  linear.failCreate = "before";
  await send({ message: "private words", email: "sam@example.com" });
  const logged = JSON.stringify(vi.mocked(console.error).mock.calls);
  expect(logged).toContain("Linear answered");
  expect(logged).not.toMatch(/private words|sam@/);
});

const defaults = {
  id: "3f0c1c52-7b1e-4c55-9d0e-0a4b8f6f2f11",
  kind: "bug",
  message: "The panel stays open",
  app: "Margin 1.0 (42)",
  system: "macOS 27.1",
  device: "Mac16,1, built-in display with notch",
};

async function send(fields: Record<string, string | Blob | undefined> = {}): Promise<Response> {
  const form = new FormData();
  for (const [name, value] of Object.entries({ ...defaults, ...fields })) {
    if (value !== undefined) form.append(name, value);
  }
  const encoded = new Response(form);
  const body = await encoded.arrayBuffer();
  const request = new Request("https://feedback.test/v1/reports", {
    method: "POST",
    headers: {
      "content-type": encoded.headers.get("content-type")!,
      "content-length": String(body.byteLength),
      "cf-connecting-ip": "203.0.113.9",
    },
    body,
  });
  return worker.fetch!(request as never, env, {} as never) as Promise<Response>;
}

/** Makes every unfinished claim old enough to be retried. */
async function expireClaims() {
  await env.DB.exec("UPDATE reports SET claimed_at = claimed_at - 180000 WHERE filed_at IS NULL");
}

class FakeLinear {
  issues: { id: string; title: string; description: string; labelIds: string[] }[] = [];
  uploads: object[] = [];
  /** Fail before the issue is made, or make it and then lose the answer. */
  failCreate?: "before" | "after";
  failUpload = false;

  fetch = async (url: string, init: RequestInit): Promise<Response> => {
    const headers = new Headers(init.headers);
    if (init.method === "PUT") {
      if (this.failUpload) return new Response(null, { status: 500 });
      const size = (init.body as Uint8Array).byteLength;
      this.uploads.push({ size, type: headers.get("content-type"), signed: headers.get("x-signed") });
      return new Response();
    }
    expect(url).toBe("https://api.linear.app/graphql");
    expect(headers.get("authorization")).toBe("test-key");

    const { query, variables } = JSON.parse(init.body as string);
    if (query.includes("fileUpload(")) {
      const uploadFile = {
        uploadUrl: "https://uploads.linear.app/put",
        assetUrl: "https://uploads.linear.app/asset",
        headers: [{ key: "x-signed", value: "yes" }],
      };
      return Response.json({ data: { fileUpload: { uploadFile } } });
    }
    if (query.includes("issueUpdate(")) {
      const found = this.issues.some((issue) => issue.id === variables.id);
      return found ? Response.json({ data: { issueUpdate: { success: true } } }) : refused();
    }
    if (this.failCreate === "before") return refused();
    if (this.issues.some((issue) => issue.id === variables.input.id)) return refused();
    this.issues.push(variables.input);
    if (this.failCreate === "after") throw new TypeError("connection lost");
    return Response.json({ data: { issueCreate: { success: true } } });
  };
}

function refused() {
  return Response.json({ errors: [{ message: "refused" }] }, { status: 400 });
}
