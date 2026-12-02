import { env } from "cloudflare:workers";
import { afterEach, describe, expect, it, vi } from "vitest";
import { handleCall, handleCallTool, type CallBrief } from "./calls";
import { DAILY_CALL_MINUTES } from "./daily";
import type { Item, Today } from "./day23";
import type { LiveKitEnv } from "./livekit";
import { CORE } from "./prompts/shared";
import { STAGE_BRIEFS } from "./prompts/stages";
import { DAILY_BRIEF, DAILY_CORE, DAILY_EXAMPLE, dailyInstructions, tickItem } from "./prompts/daily";
import { spy } from "./prompts/themes/spy";
import { newInstall } from "./testing";

const URL = "https://build40for40.com/day21/api/v1/calls";
const DAY23 = "https://day23.fake.example/api/v1";
const live: LiveKitEnv = {
  ...env,
  LIVEKIT_URL: "wss://fake-project.livekit.example",
  LIVEKIT_API_KEY: "APIfake",
  LIVEKIT_API_SECRET: "fake-livekit-secret",
  DAY23_API: DAY23,
};
const NOW = "2026-12-02T10:05:00.000Z";
let ips = 0;

function item(id: string, title: string, card: Item["card"], time: string | null, done = false): Item {
  return { id, title, card, time, note: null, done, doneAt: done ? "2026-12-02T08:10:00.000Z" : null, doneBy: done ? "tap" : null };
}

const medicine = item("i1", "Morning tablets", "medicine", "08:00", true);
const water = item("i2", "Glass of water", "water", "10:00");
const lunch = item("i3", "Soup for lunch", "food", "12:30");
const pills = item("i4", "Evening tablets", "medicine", "18:00");
const today: Today = { date: "2026-12-02", now: water, items: [medicine, water, lunch, pills] };

function post(payload: unknown, path = "") {
  const headers = new Headers({ "Content-Type": "application/json", "CF-Connecting-IP": `198.51.100.${++ips % 250}`, "X-Install-Id": newInstall() });
  return new Request(URL + path, { method: "POST", headers, body: JSON.stringify(payload) });
}

/** Stands in for LiveKit's dispatch API and the Day 23 list. Any other fetch fails the test. */
function fakes({ list = () => Response.json(today), tap = (_: unknown) => Response.json({ ticked: water, next: lunch }) } = {}) {
  const dispatches: CallBrief[] = [];
  const taps: { path: string; body: unknown }[] = [];
  const reads: string[] = [];
  vi.spyOn(globalThis, "fetch").mockImplementation(async (input, init) => {
    const request = new Request(input, init);
    if (request.url.startsWith("https://fake-project.livekit.example/twirp/")) {
      dispatches.push(JSON.parse(((await request.json()) as { metadata: string }).metadata));
      return Response.json({ id: "AD_fake" });
    }
    if (request.url.startsWith(`${DAY23}/lists/`) && request.url.endsWith("/today")) {
      reads.push(request.url);
      return list();
    }
    if (request.url.startsWith(`${DAY23}/lists/`) && request.url.endsWith("/tap")) {
      const body = await request.json();
      taps.push({ path: request.url, body });
      return tap(body);
    }
    throw new Error(`Unexpected fetch: ${request.url}`);
  });
  return { dispatches, taps, reads };
}

async function failure(run: Promise<Response>): Promise<{ status: number; body: Record<string, unknown> }> {
  const response = await run.catch((e) => e.toResponse() as Response);
  return { status: response.status, body: await response.json() };
}

afterEach(() => {
  vi.restoreAllMocks();
});

describe("the daily guide's prompts", () => {
  it("say the next thing on today's list, the rest of the day and what's done, with each card", () => {
    const prompt = dailyInstructions(today, new Date(NOW));
    expect(prompt).toContain("The next thing on today's list: Glass of water [card: water, at 10:00]");
    expect(prompt).toContain("- Soup for lunch [card: food, at 12:30]");
    expect(prompt).toContain("- Evening tablets [card: medicine, at 18:00] (only a tap of the card ticks this)");
    expect(prompt).toContain("Already done today:\n- Morning tablets [card: medicine]");
    expect(prompt).toContain("Wednesday 2 December, 10:05");
  });

  it("tell her it's all done when nothing is left", () => {
    const prompt = dailyInstructions({ date: today.date, now: null, items: [medicine] }, new Date(NOW));
    expect(prompt).toContain("Everything on today's list is already done");
  });

  it("never let her tick medicine", () => {
    const card = (tickItem.input_schema.properties as Record<string, { enum: string[] }>).card;
    expect(card.enum).not.toContain("medicine");
    expect(card.enum).toContain("water");
    expect(DAILY_BRIEF).toContain("Medicine is never ticked by you");
  });

  it("keep Spectrum's fiction out, and stay out of Spectrum's prompts", () => {
    const daily = [DAILY_CORE, DAILY_BRIEF, DAILY_EXAMPLE].join("\n");
    for (const word of ["Agent", "mission", "Mission", "HQ", "handler", "[["]) expect(daily).not.toContain(word);
    const spectrum = [CORE, ...Object.values(STAGE_BRIEFS), JSON.stringify(spy)].join("\n");
    for (const word of ["tick_item", "today's list", "stroke"]) expect(spectrum).not.toContain(word);
  });
});

describe("POST /calls with stage daily", () => {
  it("reads today's list and sends Mum in with it, her voice, and both tools", async () => {
    const { dispatches, reads } = fakes();
    const response = await handleCall(post({ stage: "daily", list: "fake-list-1", now: NOW, stack: "gemini-live" }), live);
    expect(response.status).toBe(200);
    expect(await response.json()).toMatchObject({ server_url: live.LIVEKIT_URL, stack: "claude-elevenlabs", next: { id: "i2" } });
    expect(reads).toEqual([`${DAY23}/lists/fake-list-1/today`]);

    const [brief] = dispatches;
    expect(brief).toMatchObject({ v: 3, handler: "mum", stage: "daily", ritual: "", max_minutes: DAILY_CALL_MINUTES });
    expect(brief.elevenlabs_voice_id).toBeTruthy();
    expect(brief.instructions).toContain(DAILY_CORE);
    expect(brief.instructions).toContain("Glass of water");
    expect(brief.instructions).not.toContain(CORE);
    expect(brief.tool.name).toBe("end_call");
    expect(brief.tools?.map((t) => [t.name, t.ends])).toEqual([
      ["tick_item", false],
      ["end_call", true],
    ]);
  });

  it("needs a list id, and says when the list can't be found or read", async () => {
    fakes({ list: () => Response.json({ error: "not_found" }, { status: 404 }) });
    expect(await failure(handleCall(post({ stage: "daily", now: NOW }), live))).toMatchObject({ status: 400, body: { error: "invalid_call" } });
    expect(await failure(handleCall(post({ stage: "daily", list: "../etc", now: NOW }), live))).toMatchObject({ status: 400, body: { error: "invalid_call" } });
    expect(await failure(handleCall(post({ stage: "daily", list: "fake-list-1", now: NOW }), live))).toMatchObject({ status: 404, body: { error: "list_not_found" } });
    vi.restoreAllMocks();
    fakes({ list: () => new Response("down", { status: 500 }) });
    expect(await failure(handleCall(post({ stage: "daily", list: "fake-list-1", now: NOW }), live))).toMatchObject({ status: 502, body: { error: "list_unreachable" } });
  });
});

describe("POST /calls/tool with stage daily", () => {
  const tool = (payload: unknown) => handleCallTool(post(payload, "/tool"), live);

  it("ticks the card on Day 23 as Mum, and tells her what's next", async () => {
    const { taps } = fakes();
    const response = await tool({ stage: "daily", list: "fake-list-1", name: "tick_item", input: { card: "water" } });
    const { event } = (await response.json()) as { event: { type: string; say: string; next: Item } };
    expect(taps).toEqual([{ path: `${DAY23}/lists/fake-list-1/tap`, body: { card: "water", by: "mum" } }]);
    expect(event).toMatchObject({ type: "tick", ticked: { id: "i2" }, next: { id: "i3" } });
    expect(event.say).toContain("Ticked: Glass of water.");
    expect(event.say).toContain("Next on the list: Soup for lunch, at 12:30.");
  });

  it("says the day is done after the last tick, and flags medicine when it's next", async () => {
    fakes({ tap: () => Response.json({ ticked: lunch, next: null }) });
    const done = (await (await tool({ stage: "daily", list: "fake-list-1", name: "tick_item", input: { card: "food" } })).json()) as { event: { say: string } };
    expect(done.event.say).toContain("everything is done");
    vi.restoreAllMocks();
    fakes({ tap: () => Response.json({ ticked: lunch, next: pills }) });
    const next = (await (await tool({ stage: "daily", list: "fake-list-1", name: "tick_item", input: { card: "food" } })).json()) as { event: { say: string } };
    expect(next.event.say).toContain("tap the medicine card");
  });

  it("never ticks medicine: refused before Day 23, and a 409 from Day 23 is handled the same way", async () => {
    const { taps } = fakes({ tap: () => Response.json({ error: "medicine_needs_tap" }, { status: 409 }) });
    const refused = await tool({ stage: "daily", list: "fake-list-1", name: "tick_item", input: { card: "medicine" } });
    expect(await refused.json()).toMatchObject({ event: { type: "tick_refused", card: "medicine", reason: "medicine_needs_tap" } });
    expect(taps).toHaveLength(0);

    const conflict = await tool({ stage: "daily", list: "fake-list-1", name: "tick_item", input: { card: "other" } });
    expect(await conflict.json()).toMatchObject({ event: { type: "tick_refused", reason: "medicine_needs_tap" } });
    expect(taps).toHaveLength(1);
  });

  it("ends the call, and answers 422 for a card that isn't one", async () => {
    fakes();
    expect(await (await tool({ stage: "daily", list: "fake-list-1", name: "end_call", input: { reason: "later" } })).json()).toEqual({ event: { type: "daily_end", reason: "later" } });
    expect(await failure(tool({ stage: "daily", list: "fake-list-1", name: "tick_item", input: { card: "kettle" } }))).toMatchObject({ status: 422, body: { error: "tool_invalid" } });
    expect(await failure(tool({ stage: "daily", name: "tick_item", input: { card: "water" } }))).toMatchObject({ status: 400, body: { error: "invalid_tool" } });
  });
});
