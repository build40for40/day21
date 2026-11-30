import { SELF } from "cloudflare:test";
import { env, exports } from "cloudflare:workers";
import { afterEach, describe, expect, it, vi } from "vitest";
import { dossierSchema, toDossier } from "./brief";
import worker from "./index";
import { PER_INSTALL_PER_DAY, PER_IP_PER_MINUTE } from "./limits";
import { HANDLER_IDS, PERSONAS } from "./prompts/personas";
import { BRIEF_RULES, CALL_RULES } from "./prompts/shared";
import { mockClaude, newInstall, readEvents } from "./testing";
import { toMessages, type TurnEvent } from "./turn";

const NOW = "2026-11-30T12:00:00.000Z";
let ips = 0;

function call(path: string, init: RequestInit & { install?: string | null; ip?: string } = {}) {
  const headers = new Headers(init.headers);
  if (init.install !== null) headers.set("X-Install-Id", init.install ?? newInstall());
  headers.set("CF-Connecting-IP", init.ip ?? `203.0.113.${++ips % 250}`);
  return exports.default.fetch(`https://build40for40.com/day21/api/v1${path}`, { ...init, headers });
}

const post = (path: string, body: unknown, init: { install?: string | null; ip?: string } = {}) =>
  call(path, { method: "POST", body: JSON.stringify(body), headers: { "Content-Type": "application/json" }, ...init });

const fakeDossier = {
  codename: "silver kite",
  objective: "Pick up Maya from Little Acorns nursery",
  deadline: "2026-11-30T16:00",
  last_safe_moment: "2026-11-30T15:30",
  trap: "Your gut says leave at 3:50. It's 3:30, the school run traffic is brutal.",
  summary: "Mum here. One small human, one hard window. The clock thinks it can win.",
  stakes: "Maya waits alone at the gate.",
  intel: "Front door is the main gate. Side entrance is the office buzzer. Cover story if you are late: ring the nursery and say you are on your way.",
};

const mission = {
  codename: "SILVER KITE",
  objective: "Pick up Maya from Little Acorns nursery",
  deadline: "2026-11-30T16:00:00.000Z",
  last_safe_moment: "2026-11-30T15:30:00.000Z",
  trap: "Leave at 3:30, not 3:50.",
  stakes: "Maya waits alone at the gate.",
  briefed_at: "2026-11-30T09:00:00.000Z",
};

afterEach(() => {
  vi.restoreAllMocks();
});

describe("landing page", () => {
  it("is served at /day21/ and leaves the API alone", async () => {
    const page = await SELF.fetch("https://build40for40.com/day21/");
    expect(page.status).toBe(200);
    expect(page.headers.get("Content-Type")).toContain("text/html");
    expect(await page.text()).toContain("<h1");
    expect((await SELF.fetch("https://build40for40.com/day21", { redirect: "manual" })).status).toBe(307);
    expect(await (await SELF.fetch("https://build40for40.com/day21/api/v1/health")).json()).toMatchObject({ ok: true });
  });
});

describe("api", () => {
  it("reports health", async () => {
    const response = await call("/health");
    expect(await response.json()).toEqual({ ok: true, handlers: true });
  });

  it("404s anything else and checks methods", async () => {
    expect((await call("/nope")).status).toBe(404);
    const wrong = await call("/missions/brief");
    expect(wrong.status).toBe(405);
    expect(wrong.headers.get("Allow")).toBe("POST");
  });

  it("answers 503 while the model key isn't set", async () => {
    const ctx = { waitUntil() {}, passThroughOnException() {} } as unknown as ExecutionContext;
    const request = new Request("https://build40for40.com/day21/api/v1/missions/brief", { method: "POST", body: "{}", headers: { "X-Install-Id": newInstall() } });
    const response = await worker.fetch(request as Parameters<typeof worker.fetch>[0], { ...env, ANTHROPIC_API_KEY: "" }, ctx);
    expect(response.status).toBe(503);
    expect(await response.json()).toMatchObject({ error: "handlers_offline" });
  });

  it("needs an install id", async () => {
    const response = await post("/missions/brief", { text: "x", handler: "mum", now: NOW }, { install: null });
    expect(response.status).toBe(400);
    expect(await response.json()).toMatchObject({ error: "install_id_required" });
  });
});

describe("POST /missions/brief", () => {
  it("turns a brief into a dossier with UK times as instants", async () => {
    const claude = mockClaude({ content: [{ type: "text", text: JSON.stringify(fakeDossier) }] });
    const response = await post("/missions/brief", { text: "pick up Maya at 4", handler: "mum", now: NOW, recent_codenames: ["COPPER FINCH"] });
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({
      dossier: { ...fakeDossier, codename: "SILVER KITE", deadline: "2026-11-30T16:00:00.000Z", last_safe_moment: "2026-11-30T15:30:00.000Z" },
    });
    const request = claude.requests[0];
    expect(request).toMatchObject({ model: "claude-sonnet-5-5", output_config: { format: { type: "json_schema" } } });
    expect(JSON.stringify(request.system)).toContain("Mum");
    expect(request.output_config.format.schema.required).toEqual(expect.arrayContaining(["stakes", "intel"]));
    expect(request.messages[0].content).toContain("Monday 30 November, 12:00");
    expect(request.messages[0].content).toContain("pick up Maya at 4");
    expect(request.messages[0].content).toContain("don't reuse any: COPPER FINCH");
  });

  it("rejects an unknown handler and empty text", async () => {
    expect((await post("/missions/brief", { text: "x", handler: "nobody", now: NOW })).status).toBe(400);
    expect((await post("/missions/brief", { text: "  ", handler: "mum", now: NOW })).status).toBe(400);
    expect((await post("/missions/brief", { text: "x", handler: "mum", now: "teatime" })).status).toBe(400);
  });

  it("says 422 when Claude's dossier doesn't fit", async () => {
    mockClaude({ content: [{ type: "text", text: "not json" }] });
    const response = await post("/missions/brief", { text: "something", handler: "mum", now: NOW });
    expect(response.status).toBe(422);
  });

  it("says 502 when Claude is down", async () => {
    mockClaude({ status: 500, message: "boom" }, { status: 500, message: "boom" });
    const response = await post("/missions/brief", { text: "something", handler: "mum", now: NOW });
    expect(response.status).toBe(502);
  });
});

describe("toDossier", () => {
  const now = new Date(NOW);

  it("keeps the deadline inside 24 hours and the last safe moment before it", () => {
    const dossier = toDossier({ ...fakeDossier, deadline: "2026-12-05T09:00", last_safe_moment: "2026-12-06T09:00" }, now);
    expect(dossier.deadline).toBe("2026-12-01T12:00:00.000Z");
    expect(dossier.last_safe_moment).toBe(dossier.deadline);
  });

  it("never puts the last safe moment in the past", () => {
    const dossier = toDossier({ ...fakeDossier, last_safe_moment: "2026-11-30T08:00" }, now);
    expect(dossier.last_safe_moment).toBe(NOW);
  });

  it("keeps a short deadline exactly as given", () => {
    const dossier = toDossier({ ...fakeDossier, deadline: "2026-11-30T12:15", last_safe_moment: "2026-11-30T12:05" }, now);
    expect(dossier.deadline).toBe("2026-11-30T12:15:00.000Z");
    expect(dossier.last_safe_moment).toBe("2026-11-30T12:05:00.000Z");
  });

  it("carries the stakes and intel, and copes when they're missing", () => {
    expect(toDossier(fakeDossier, now)).toMatchObject({ stakes: fakeDossier.stakes, intel: fakeDossier.intel });
    const { stakes: _s, intel: _i, ...older } = fakeDossier;
    expect(toDossier(older, now)).toMatchObject({ stakes: "", intel: "" });
  });

  it("asks Claude for every field", () => {
    expect(dossierSchema.required).toEqual(["codename", "objective", "deadline", "last_safe_moment", "trap", "summary", "stakes", "intel"]);
  });
});

describe("POST /missions/turn", () => {
  it("streams the handler's line with the persona, dossier, rung and intel age", async () => {
    const claude = mockClaude({ content: [{ type: "text", text: "Agent, Mum here. Intel is three hours old. Shoes on?" }] });
    const response = await post("/missions/turn", { handler: "mum", rung: "final_call", now: NOW, mission, messages: [] });
    expect(response.headers.get("Content-Type")).toContain("text/event-stream");
    const events = await readEvents<TurnEvent>(response);
    const text = events.flatMap((e) => (e.type === "text" ? [e.delta] : [])).join("");
    expect(text).toBe("Agent, Mum here. Intel is three hours old. Shoes on?");
    expect(events.at(-1)).toEqual({ type: "done" });

    const request = claude.requests[0];
    expect(request).toMatchObject({ model: "claude-sonnet-5-5", stream: true, tools: [{ name: "mission_accomplished" }] });
    const system = JSON.stringify(request.system);
    expect(system).toContain("Mum");
    expect(system).toContain("SILVER KITE");
    expect(system).toContain("3 hours ago");
    expect(system).toContain(PERSONAS.mum.heat.final_call);
    expect(system).toContain("The real cost to say in plain words: Maya waits alone at the gate.");
    expect(system).toContain("how old the intel is");
    expect(request.messages).toEqual([{ role: "user", content: "[The call connects. You speak first.]" }]);
  });

  it("says complete when the handler calls mission_accomplished", async () => {
    mockClaude({ content: [{ type: "text", text: "Touchdown! Filed." }, { type: "tool_use", name: "mission_accomplished", input: {} }] });
    const messages = [
      { role: "handler", text: "Status?" },
      { role: "agent", text: "Got her, she's in the car" },
    ];
    const events = await readEvents<TurnEvent>(await post("/missions/turn", { handler: "mum", rung: "final_call", now: NOW, mission, messages }));
    expect(events.map((e) => e.type)).toEqual(["text", "text", "complete", "done"]);
  });

  it("sends an error event when Claude fails mid call", async () => {
    mockClaude({ status: 400, message: "nope" });
    const events = await readEvents<TurnEvent>(await post("/missions/turn", { handler: "mum", rung: "nudge", now: NOW, mission, messages: [] }));
    expect(events).toEqual([{ type: "error", code: "turn_failed", message: "Lost contact with the handler." }]);
  });

  it("rejects bad turns", async () => {
    expect((await post("/missions/turn", { handler: "mum", rung: "panic", now: NOW, mission, messages: [] })).status).toBe(400);
    expect((await post("/missions/turn", { handler: "mum", rung: "nudge", now: NOW, mission: {}, messages: [] })).status).toBe(400);
    expect((await post("/missions/turn", { handler: "mum", rung: "nudge", now: NOW, mission, messages: [{ role: "boss", text: "hi" }] })).status).toBe(400);
  });
});

describe("toMessages", () => {
  it("alternates, starts with the agent and asks for a check when they go quiet", () => {
    expect(
      toMessages({
        messages: [
          { role: "handler", text: "Mum here." },
          { role: "agent", text: "Hi" },
          { role: "agent", text: "I'm in the car" },
          { role: "handler", text: "Good. Engine on?" },
        ],
        silent: true,
      }),
    ).toEqual([
      { role: "user", content: "[The call connects. You speak first.]" },
      { role: "assistant", content: "Mum here." },
      { role: "user", content: "Hi\nI'm in the car" },
      { role: "assistant", content: "Good. Engine on?" },
      { role: "user", content: "[The agent has gone quiet for a while. Check they're still with you and give one next step.]" },
    ]);
  });
});

describe("limits", () => {
  it(`allows ${PER_IP_PER_MINUTE} requests a minute from one IP`, async () => {
    const statuses: number[] = [];
    for (let i = 0; i <= PER_IP_PER_MINUTE; i++) statuses.push((await post("/missions/brief", {}, { ip: "198.51.100.7" })).status);
    expect(statuses.slice(0, PER_IP_PER_MINUTE).every((s) => s === 400)).toBe(true);
    expect(statuses.at(-1)).toBe(429);
  });

  it(`caps one install at ${PER_INSTALL_PER_DAY} requests a UK day`, async () => {
    const install = newInstall();
    for (let i = 0; i < PER_INSTALL_PER_DAY; i++) await post("/missions/brief", {}, { install });
    const response = await post("/missions/brief", {}, { install });
    expect(response.status).toBe(429);
    expect(await response.json()).toMatchObject({ error: "daily_cap" });
  });
});

describe("personas", () => {
  it("has one handler, Mum, in the spy pack", () => {
    expect(HANDLER_IDS).toEqual(["mum"]);
    expect(Object.values(PERSONAS).map((p) => [p.name, p.pack])).toEqual([["Mum", "spy"]]);
    expect(PERSONAS.mum.persona).not.toMatch(/aAsWcN5jdLdiYG7Hq0YL|Harriet|ElevenLabs/);
  });

  it("follows the Mum rules: disappointment with a way back, reasons, reading the room and safe intel", () => {
    expect(CALL_RULES).not.toContain("no disappointment");
    expect(CALL_RULES).toContain("Disappointment is brief, about the situation, and always followed by a way back");
    expect(CALL_RULES).toContain("Read the room");
    expect(CALL_RULES).toMatch(/Never invent a phone number, a link, a price, a policy or a renewal date/);
    expect(CALL_RULES).toContain("Finishing early");
    expect(BRIEF_RULES).toContain("it's exactly 24 hours from now");
    expect(BRIEF_RULES).toMatch(/stakes: .*intel: /s);
  });

  it("calls everyone Agent, gets shorter not angrier, and owns up to being an AI", () => {
    for (const rules of [CALL_RULES, BRIEF_RULES]) {
      expect(rules).toContain('"Agent"');
      expect(rules).toMatch(/funny about the clock, never about/);
    }
    expect(CALL_RULES).toContain("shorter and quieter, not angrier");
    expect(CALL_RULES).toContain("If asked whether you're an AI, say yes plainly");
  });
});
