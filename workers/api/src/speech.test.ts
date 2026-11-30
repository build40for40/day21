import { env, exports } from "cloudflare:workers";
import { afterEach, describe, expect, it, vi } from "vitest";
import { MAX_SPEECH_CHARS, SPEECH_PER_IP_PER_MINUTE, handleSpeech, type SpeechEnv } from "./speech";
import { HANDLER_IDS } from "./prompts/personas";
import { newInstall } from "./testing";

const FAKE_KEY = "fake-elevenlabs-key";
const URL = "https://build40for40.com/day21/api/v1/speech";
const withKey: SpeechEnv = { ...env, ELEVENLABS_API_KEY: FAKE_KEY };
let ips = 0;

function speechRequest(body: unknown, { install = newInstall(), ip = `198.51.100.${++ips % 250}` }: { install?: string | null; ip?: string } = {}) {
  const headers = new Headers({ "Content-Type": "application/json", "CF-Connecting-IP": ip });
  if (install !== null) headers.set("X-Install-Id", install);
  return new Request(URL, { method: "POST", headers, body: typeof body === "string" ? body : JSON.stringify(body) });
}

/** Stands in for ElevenLabs. Any other fetch fails the test. */
function fakeElevenLabs(reply: () => Response | Promise<Response> = () => new Response(new Uint8Array([1, 0, 255, 127])) ) {
  const calls: { url: string; key: string | null; body: Record<string, unknown> }[] = [];
  vi.spyOn(globalThis, "fetch").mockImplementation(async (input, init) => {
    const request = new Request(input, init);
    if (!request.url.startsWith("https://api.elevenlabs.io/")) throw new Error(`Unexpected fetch: ${request.url}`);
    calls.push({ url: request.url, key: request.headers.get("xi-api-key"), body: await request.json() });
    return reply();
  });
  return calls;
}

async function failure(run: Promise<Response>): Promise<{ status: number; body: Record<string, unknown>; headers: Headers }> {
  const response = await run.catch((e) => e.toResponse() as Response);
  return { status: response.status, body: await response.json(), headers: response.headers };
}

afterEach(() => {
  vi.restoreAllMocks();
});

describe("POST /speech", () => {
  it("answers 503 through the router while the speech key isn't set, and checks the method", async () => {
    const calls = fakeElevenLabs();
    const response = await exports.default.fetch(speechRequest({ handler: "wren", text: "Agent. It's time." }));
    expect(response.status).toBe(503);
    expect(await response.json()).toMatchObject({ error: "speech_offline" });
    expect(calls).toHaveLength(0);

    const wrong = await exports.default.fetch(URL);
    expect(wrong.status).toBe(405);
    expect(wrong.headers.get("Allow")).toBe("POST");
  });

  it("speaks a line in the handler's own voice with the low latency model", async () => {
    const calls = fakeElevenLabs();
    const response = await handleSpeech(speechRequest({ handler: "wren", text: "  Agent. It's time.  " }), withKey);
    expect(response.status).toBe(200);
    expect(response.headers.get("X-Sample-Rate")).toBe("24000");
    expect([...new Uint8Array(await response.arrayBuffer())]).toEqual([1, 0, 255, 127]);
    expect(calls).toEqual([
      {
        url: "https://api.elevenlabs.io/v1/text-to-speech/BFd5oBc2DDna33pSi4Gf/stream?output_format=pcm_24000",
        key: FAKE_KEY,
        body: { text: "Agent. It's time.", model_id: "eleven_flash_v2_5" },
      },
    ]);
  });

  it("gives each handler a different voice and ignores a voice the client asks for", async () => {
    const calls = fakeElevenLabs();
    for (const handler of HANDLER_IDS) {
      await handleSpeech(speechRequest({ handler, text: "Hello.", voice_id: "someone-elses-voice" }), withKey);
    }
    const voices = calls.map((call) => call.url.split("/")[5]);
    expect(voices).toEqual(["BFd5oBc2DDna33pSi4Gf", "fnYMz3F5gMEDGMWcH1ex"]);
    expect(voices).not.toContain("someone-elses-voice");
  });

  it("strips audio tags before speaking", async () => {
    const calls = fakeElevenLabs();
    await handleSpeech(speechRequest({ handler: "hale", text: "[whispers] Agent! [laughs] Hale here." }), withKey);
    expect(calls[0].body.text).toBe("Agent! Hale here.");
  });

  it("rejects unknown handlers, empty or long text and bad bodies without calling out", async () => {
    const calls = fakeElevenLabs();
    const bad: [unknown, number, string][] = [
      [{ handler: "villain", text: "Hello." }, 400, "unknown_handler"],
      [{ handler: "tally", text: "Hello." }, 400, "unknown_handler"],
      [{ text: "Hello." }, 400, "unknown_handler"],
      [{ handler: "wren", text: "   " }, 400, "invalid_text"],
      [{ handler: "wren", text: "[sighs]" }, 400, "invalid_text"],
      [{ handler: "wren", text: 7 }, 400, "invalid_text"],
      [{ handler: "wren", text: "a".repeat(MAX_SPEECH_CHARS + 1) }, 400, "invalid_text"],
      [["wren"], 400, "invalid_body"],
      ["not json", 400, "invalid_json"],
      [{ handler: "wren", text: "a".repeat(5000) }, 413, "body_too_large"],
    ];
    for (const [body, status, code] of bad) {
      expect(await failure(handleSpeech(speechRequest(body), withKey))).toMatchObject({ status, body: { error: code } });
    }
    expect(calls).toHaveLength(0);
  });

  it("needs an install id", async () => {
    fakeElevenLabs();
    const result = await failure(handleSpeech(speechRequest({ handler: "wren", text: "Hello." }, { install: null }), withKey));
    expect(result).toMatchObject({ status: 400, body: { error: "install_id_required" } });
  });

  it("says 502 without leaking anything when ElevenLabs fails or can't be reached", async () => {
    fakeElevenLabs(() => Response.json({ detail: { status: "invalid_api_key", message: `bad key ${FAKE_KEY}` } }, { status: 401 }));
    const refused = await handleSpeech(speechRequest({ handler: "wren", text: "Hello." }), withKey);
    expect(refused.status).toBe(502);
    const text = await refused.text();
    expect(JSON.parse(text)).toMatchObject({ error: "speech_unreachable" });
    expect(text).not.toContain(FAKE_KEY);

    vi.restoreAllMocks();
    fakeElevenLabs(() => Promise.reject(new TypeError("network down")));
    const down = await handleSpeech(speechRequest({ handler: "wren", text: "Hello." }), withKey);
    expect(down.status).toBe(502);
  });

  it(`allows ${SPEECH_PER_IP_PER_MINUTE} sentences a minute from one IP, apart from the turn limits`, async () => {
    fakeElevenLabs();
    const ip = "198.51.100.251";
    for (let i = 0; i < SPEECH_PER_IP_PER_MINUTE; i++) {
      expect((await handleSpeech(speechRequest({ handler: "wren", text: "Hello." }, { ip }), withKey)).status).toBe(200);
    }
    const limited = await failure(handleSpeech(speechRequest({ handler: "wren", text: "Hello." }, { ip }), withKey));
    expect(limited).toMatchObject({ status: 429, body: { error: "rate_limited" } });
    expect(Number(limited.headers.get("Retry-After"))).toBeGreaterThan(0);

    const health = await exports.default.fetch("https://build40for40.com/day21/api/v1/health", { headers: { "CF-Connecting-IP": ip } });
    expect(health.status).toBe(200);
  });
});
