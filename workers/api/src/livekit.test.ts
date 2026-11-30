import { afterEach, describe, expect, it, vi } from "vitest";
import { JOIN_TTL_SECONDS, LiveKitError, dispatchAgent, httpBase, joinToken, liveKitConfig, type LiveKitConfig, type LiveKitEnv } from "./livekit";

const config: LiveKitConfig = { url: "wss://fake-project.livekit.example", apiKey: "APIfake", apiSecret: "fake-livekit-secret" };
const NOW = new Date("2026-11-30T12:00:00.000Z");

function decode(part: string): Record<string, any> {
  return JSON.parse(atob(part.replace(/-/g, "+").replace(/_/g, "/")));
}

async function verifies(token: string, secret: string): Promise<boolean> {
  const [head, claims, signature] = token.split(".");
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["verify"]);
  const bytes = Uint8Array.from(atob(signature.replace(/-/g, "+").replace(/_/g, "/")), (c) => c.charCodeAt(0));
  return crypto.subtle.verify("HMAC", key, bytes, new TextEncoder().encode(`${head}.${claims}`));
}

afterEach(() => {
  vi.restoreAllMocks();
});

describe("liveKitConfig", () => {
  it("is null until all three values are set", () => {
    expect(liveKitConfig({ LIVEKIT_URL: config.url, LIVEKIT_API_KEY: config.apiKey } as LiveKitEnv)).toBeNull();
    expect(liveKitConfig({ LIVEKIT_URL: ` ${config.url} `, LIVEKIT_API_KEY: config.apiKey, LIVEKIT_API_SECRET: config.apiSecret } as LiveKitEnv)).toEqual(config);
  });
});

describe("joinToken", () => {
  it("signs a short-lived token for one room that can talk but not administer", async () => {
    const token = await joinToken(config, "day21-room", "agent-1", NOW);
    const [head, claims] = token.split(".").slice(0, 2).map(decode);
    expect(head).toEqual({ alg: "HS256", typ: "JWT" });
    expect(claims).toMatchObject({ iss: "APIfake", sub: "agent-1", exp: NOW.getTime() / 1000 + JOIN_TTL_SECONDS });
    expect(claims.video).toEqual({ room: "day21-room", roomJoin: true, canPublish: true, canSubscribe: true, canPublishData: true, canUpdateOwnMetadata: false });
    expect(await verifies(token, config.apiSecret)).toBe(true);
    expect(await verifies(token, "another-secret")).toBe(false);
  });
});

describe("dispatchAgent", () => {
  it("posts the room, agent and metadata to LiveKit over https with a room admin token", async () => {
    const seen: { url: string; auth: string; body: unknown }[] = [];
    vi.spyOn(globalThis, "fetch").mockImplementation(async (input, init) => {
      const request = new Request(input, init);
      seen.push({ url: request.url, auth: request.headers.get("Authorization") ?? "", body: await request.json() });
      return Response.json({ id: "AD_fake" });
    });
    await dispatchAgent(config, "day21-room", "day21-voice", '{"v":1}', NOW);
    expect(seen).toHaveLength(1);
    expect(seen[0].url).toBe("https://fake-project.livekit.example/twirp/livekit.AgentDispatchService/CreateDispatch");
    expect(seen[0].body).toEqual({ room: "day21-room", agent_name: "day21-voice", metadata: '{"v":1}' });
    const claims = decode(seen[0].auth.replace("Bearer ", "").split(".")[1]);
    expect(claims.video).toEqual({ room: "day21-room", roomAdmin: true });
  });

  it("throws a LiveKitError when LiveKit says no or can't be reached", async () => {
    vi.spyOn(globalThis, "fetch").mockResolvedValueOnce(new Response("nope", { status: 401 }));
    await expect(dispatchAgent(config, "r", "a", "{}")).rejects.toBeInstanceOf(LiveKitError);
    vi.spyOn(globalThis, "fetch").mockRejectedValueOnce(new TypeError("offline"));
    await expect(dispatchAgent(config, "r", "a", "{}")).rejects.toBeInstanceOf(LiveKitError);
  });
});

describe("httpBase", () => {
  it("turns the socket address into the API's", () => {
    expect(httpBase("wss://x.livekit.example/")).toBe("https://x.livekit.example");
    expect(httpBase("ws://localhost:7880")).toBe("http://localhost:7880");
  });
});
