import { env, exports } from "cloudflare:workers";
import { afterEach, describe, expect, it, vi } from "vitest";
import { MAX_CALL_MINUTES, handleCall, type CallBrief } from "./calls";
import type { LiveKitEnv } from "./livekit";
import { CALL_RULES } from "./prompts/shared";
import { newInstall } from "./testing";

const URL = "https://build40for40.com/day21/api/v1/calls";
const live: LiveKitEnv = { ...env, LIVEKIT_URL: "wss://fake-project.livekit.example", LIVEKIT_API_KEY: "APIfake", LIVEKIT_API_SECRET: "fake-livekit-secret" };
let ips = 0;

const body = {
  handler: "mum",
  rung: "final_call",
  now: "2026-11-30T12:00:00.000Z",
  mission: {
    codename: "SILVER KITE",
    objective: "Fill the tank before the school run",
    deadline: "2026-11-30T16:00:00.000Z",
    last_safe_moment: "2026-11-30T15:30:00.000Z",
    trap: "The warning light has been on since Friday.",
    stakes: "The car stops on the bypass with the kids in it.",
    intel: "The supermarket pumps are quietest before three.",
    briefed_at: "2026-11-30T09:00:00.000Z",
  },
};

function callRequest(payload: unknown, { install = newInstall() }: { install?: string | null } = {}) {
  const headers = new Headers({ "Content-Type": "application/json", "CF-Connecting-IP": `198.51.100.${++ips % 250}` });
  if (install !== null) headers.set("X-Install-Id", install);
  return new Request(URL, { method: "POST", headers, body: JSON.stringify(payload) });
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
    expect(brief).toMatchObject({ v: 1, stack: "claude-elevenlabs", handler: "mum", rung: "final_call", max_minutes: MAX_CALL_MINUTES });
    expect(brief.instructions).toContain(CALL_RULES);
    expect(brief.instructions).toContain("SILVER KITE");
    expect(brief.instructions).toContain("The car stops on the bypass with the kids in it.");
    expect(brief.completion_tool.name).toBe("mission_accomplished");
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

  it("needs an install id and a real mission, and says when the line can't be opened", async () => {
    fakeLiveKit(() => new Response("down", { status: 503 }));
    expect(await failure(handleCall(callRequest(body, { install: null }), live))).toMatchObject({ status: 400, body: { error: "install_id_required" } });
    expect(await failure(handleCall(callRequest({ ...body, mission: {} }), live))).toMatchObject({ status: 400, body: { error: "invalid_turn" } });
    expect(await failure(handleCall(callRequest(body), live))).toMatchObject({ status: 502, body: { error: "call_unreachable" } });
  });
});
