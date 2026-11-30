import { env, exports } from "cloudflare:workers";
import { afterEach, describe, expect, it, vi } from "vitest";
import { DEMO_CALL_MINUTES, MAX_CALL_MINUTES, handleCall, handleCallTool, type CallBrief } from "./calls";
import type { LiveKitEnv } from "./livekit";
import { CORE } from "./prompts/shared";
import { STAGE_BRIEFS, endCall, fileMission } from "./prompts/stages";
import { DEMO_CALLS_PER_IP } from "./limits";
import { newInstall } from "./testing";
import { handlerVoice } from "./voices";

const URL = "https://build40for40.com/day21/api/v1/calls";
const live: LiveKitEnv = { ...env, LIVEKIT_URL: "wss://fake-project.livekit.example", LIVEKIT_API_KEY: "APIfake", LIVEKIT_API_SECRET: "fake-livekit-secret" };
let ips = 0;

const body = {
  handler: "mum",
  stage: "check_in",
  now: "2026-11-30T12:00:00.000Z",
  purpose: "Ask whether the car is at the pump yet.",
  mission: {
    title: "SILVER KITE",
    goal: "Fill the tank before the school run",
    deadline: "2026-11-30T16:00:00.000Z",
    stakes: "The car stops on the bypass with the kids in it.",
    intel: "The supermarket pumps are quietest before three.",
    briefed_at: "2026-11-30T09:00:00.000Z",
    check_ins: [],
    notes: [],
  },
};

function callRequest(payload: unknown, { install = newInstall(), path = "", ip = `198.51.100.${++ips % 250}` }: { install?: string | null; path?: string; ip?: string } = {}) {
  const headers = new Headers({ "Content-Type": "application/json", "CF-Connecting-IP": ip });
  if (install !== null) headers.set("X-Install-Id", install);
  return new Request(URL + path, { method: "POST", headers, body: JSON.stringify(payload) });
}

/** Stands in for LiveKit's dispatch API. Any other fetch fails the test. */
function fakeLiveKit(reply: () => Response = () => Response.json({ id: "AD_fake" })) {
  const dispatches: { room: string; agent_name: string; brief: CallBrief }[] = [];
  vi.spyOn(globalThis, "fetch").mockImplementation(async (input, init) => {
    const request = new Request(input, init);
    if (!request.url.startsWith("https://fake-project.livekit.example/twirp/")) throw new Error(`Unexpected fetch: ${request.url}`);
    const sent = (await request.json()) as { room: string; agent_name: string; metadata: string };
    dispatches.push({ room: sent.room, agent_name: sent.agent_name, brief: JSON.parse(sent.metadata) });
    return reply();
  });
  return dispatches;
}

async function failure(run: Promise<Response>): Promise<{ status: number; body: Record<string, unknown> }> {
  const response = await run.catch((e) => e.toResponse() as Response);
  return { status: response.status, body: await response.json() };
}

afterEach(() => {
  vi.restoreAllMocks();
});

describe("POST /calls", () => {
  it("answers 503 through the router while the LiveKit keys aren't set, and checks the method", async () => {
    const dispatches = fakeLiveKit();
    const response = await exports.default.fetch(callRequest(body));
    expect(response.status).toBe(503);
    expect(await response.json()).toMatchObject({ error: "calls_offline" });
    expect(dispatches).toHaveLength(0);
    expect((await exports.default.fetch(URL)).status).toBe(405);
  });

  it("sends the agent into a fresh room with the whole briefing and returns a token for that room", async () => {
    const dispatches = fakeLiveKit();
    const response = await handleCall(callRequest(body), live);
    expect(response.status).toBe(200);
    const out = (await response.json()) as { server_url: string; participant_token: string; room: string; stack: string };
    expect(out.server_url).toBe("wss://fake-project.livekit.example");
    expect(out.stack).toBe("claude-elevenlabs");

    expect(dispatches).toHaveLength(1);
    const { room, agent_name, brief } = dispatches[0];
    expect(room).toBe(out.room);
    expect(agent_name).toBe("day21-voice");
    expect(brief).toMatchObject({ v: 3, stack: "claude-elevenlabs", handler: "mum", stage: "check_in", max_minutes: MAX_CALL_MINUTES });
    for (const layer of [CORE, STAGE_BRIEFS.check_in, "SILVER KITE", "The car stops on the bypass with the kids in it.", "Ask whether the car is at the pump yet."]) {
      expect(brief.instructions).toContain(layer);
    }
    expect(brief.tool).toEqual({ name: endCall.name, description: endCall.description, input_schema: endCall.input_schema });
    expect(brief.elevenlabs_voice_id).toBeTruthy();

    const claims = JSON.parse(atob(out.participant_token.split(".")[1].replace(/-/g, "+").replace(/_/g, "/")));
    expect(claims.video).toMatchObject({ room, roomJoin: true });
    expect(claims.video.roomAdmin).toBeUndefined();
  });

  it("takes the stack from the request, then the Worker's setting", async () => {
    const dispatches = fakeLiveKit();
    await handleCall(callRequest({ ...body, stack: "gemini-live" }), live);
    await handleCall(callRequest(body), { ...live, VOICE_STACK: "openai-realtime" });
    expect(dispatches.map((d) => d.brief.stack)).toEqual(["gemini-live", "openai-realtime"]);
    expect(await failure(handleCall(callRequest({ ...body, stack: "Not A Stack!" }), live))).toMatchObject({ status: 400, body: { error: "invalid_call" } });
  });

  it("secures the line before the handler speaks, in the handler's voice where the stack can, and sounds only where it can't", async () => {
    const dispatches = fakeLiveKit();
    await handleCall(callRequest(body), live);
    await handleCall(callRequest({ ...body, stack: "gemini-live" }), live);
    const [pipeline, realtime] = dispatches.map((d) => d.brief);
    expect(handlerVoice("mum")?.ritual?.open).toContain(pipeline.ritual);
    expect(pipeline.instructions).toContain("As the line connected, the app played them this");
    expect(pipeline.instructions).toContain("# Sounds on the line\n\nYou can play a sound");
    expect(realtime.ritual).toBe("[[scrambler]]");
    expect(realtime.instructions).toContain("This line can't play sounds");
  });

  it("plays no ritual on the first ever briefing, which starts at the switchboard, and a click on the closing call", async () => {
    const dispatches = fakeLiveKit();
    await handleCall(callRequest({ handler: "mum", stage: "capture", now: body.now, first_call: true }), live);
    await handleCall(callRequest({ ...body, stage: "final" }), live);
    expect(dispatches.map((d) => d.brief.ritual)).toEqual(["", "[[click]]"]);
  });

  it("needs an install id and a real mission, and says when the line can't be opened", async () => {
    fakeLiveKit(() => new Response("down", { status: 503 }));
    expect(await failure(handleCall(callRequest(body, { install: null }), live))).toMatchObject({ status: 400, body: { error: "install_id_required" } });
    expect(await failure(handleCall(callRequest({ ...body, mission: {} }), live))).toMatchObject({ status: 400, body: { error: "invalid_turn" } });
    expect(await failure(handleCall(callRequest({ ...body, stage: "brief" }), live))).toMatchObject({ status: 400, body: { error: "invalid_turn" } });
    expect(await failure(handleCall(callRequest(body), live))).toMatchObject({ status: 502, body: { error: "call_unreachable" } });
  });

  it("briefs a capture call with no mission, and hands over the filing tool", async () => {
    const dispatches = fakeLiveKit();
    await handleCall(callRequest({ handler: "mum", stage: "capture", now: body.now, first_call: true, recent_titles: ["BRASS OTTER"] }), live);
    const { brief } = dispatches[0];
    expect(brief.stage).toBe("capture");
    expect(brief.tool.name).toBe(fileMission.name);
    expect(brief.instructions).toContain(STAGE_BRIEFS.capture);
    expect(brief.instructions).toContain("BRASS OTTER");
  });

  it("gives the landing page demo a short briefing on the Worker's stack, under its own daily caps", async () => {
    const dispatches = fakeLiveKit();
    const demo = { handler: "mum", stage: "capture", now: body.now, demo: true };
    expect(await failure(handleCall(callRequest({ ...body, demo: true }), live))).toMatchObject({ status: 400, body: { error: "invalid_call" } });
    expect(await failure(handleCall(callRequest(demo), { ...live, DEMO_CALLS_PER_DAY: "0" }))).toMatchObject({ status: 503, body: { error: "demo_off" } });

    for (let i = 0; i < DEMO_CALLS_PER_IP; i++) {
      expect((await handleCall(callRequest({ ...demo, stack: "gemini-live" }, { ip: "203.0.113.7" }), live)).status).toBe(200);
    }
    expect(dispatches[0].brief).toMatchObject({ stage: "capture", stack: "claude-elevenlabs", max_minutes: DEMO_CALL_MINUTES });
    expect(await failure(handleCall(callRequest(demo, { ip: "203.0.113.7" }), live))).toMatchObject({ status: 429, body: { error: "demo_used" } });

    const capped = { ...live, DEMO_CALLS_PER_DAY: String(DEMO_CALLS_PER_IP + 1) };
    expect((await handleCall(callRequest(demo, { ip: "203.0.113.8" }), capped)).status).toBe(200);
    expect(await failure(handleCall(callRequest(demo, { ip: "203.0.113.9" }), capped))).toMatchObject({ status: 429, body: { error: "demo_full" } });
    expect((await handleCall(callRequest(body, { ip: "203.0.113.9" }), capped)).status).toBe(200);
  });
});

describe("POST /calls/tool", () => {
  const tool = (payload: unknown, init?: { install?: string | null }) => handleCallTool(callRequest(payload, { ...init, path: "/tool" }), env);

  it("turns each stage's tool input into the event a turn would stream", async () => {
    const filed = await tool({
      stage: "capture",
      now: body.now,
      input: { title: "silver kite", goal: "Fill the tank", deadline_day: "today", deadline_time: "16:00", stakes: "", intel: "", check_ins: [{ day: "today", time: "14:00", line: "Pick up.", purpose: "Ask." }], read_back: "Agent." },
    });
    expect(await filed.json()).toEqual({
      event: { type: "mission", mission: { title: "SILVER KITE", goal: "Fill the tank", deadline: "2026-11-30T16:00:00.000Z", stakes: "", intel: "", check_ins: [{ at: "2026-11-30T14:00:00.000Z", line: "Pick up.", purpose: "Ask." }] } },
    });

    const ended = await tool({ stage: "check_in", now: body.now, deadline: body.mission.deadline, input: { outcome: "continuing", note: "At the pump.", next_check_in_day: "today", next_check_in_time: "12:30" } });
    expect(await ended.json()).toEqual({ event: { type: "end_call", outcome: "continuing", note: "At the pump.", next_check_in: "2026-11-30T12:30:00.000Z" } });

    const closed = await tool({ stage: "final", now: body.now, input: { outcome: "success", debrief: "Tank full, Agent." } });
    expect(await closed.json()).toEqual({ event: { type: "close", outcome: "success", debrief: "Tank full, Agent." } });
  });

  it("answers 422 for input the handler should fix, and 400 for a request that's wrong", async () => {
    expect(await failure(tool({ stage: "final", now: body.now, input: { outcome: "draw" } }))).toMatchObject({ status: 422, body: { error: "tool_invalid" } });
    expect(await failure(tool({ stage: "check_in", now: body.now, input: { outcome: "done" } }))).toMatchObject({ status: 400, body: { error: "invalid_tool" } });
    expect(await failure(tool({ stage: "brief", now: body.now, input: {} }))).toMatchObject({ status: 400, body: { error: "invalid_tool" } });
    expect(await failure(tool({ stage: "final", now: body.now, input: {} }, { install: null }))).toMatchObject({ status: 400, body: { error: "install_id_required" } });
  });

  it("is reachable through the router", async () => {
    const response = await exports.default.fetch(callRequest({ stage: "final", now: body.now, input: { outcome: "failure", debrief: "The clock won." } }, { path: "/tool" }));
    expect(await response.json()).toMatchObject({ event: { type: "close", outcome: "failure" } });
  });
});
