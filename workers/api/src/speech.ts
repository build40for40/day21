import { HttpError, error, isPlainObject, readJson, text } from "./http";
import { installId } from "./limits";
import { londonWall } from "./time";
import { handlerVoice, voiceIdFor } from "./voices";

export type SpeechEnv = Env & { ELEVENLABS_API_KEY?: string };

/** One sentence at a time: the call speaks sentence by sentence. */
export const MAX_SPEECH_CHARS = 300;
/** Sentences one IP address may have spoken each minute. */
export const SPEECH_PER_IP_PER_MINUTE = 40;
/** Sentences one install may have spoken each UK day, at most 90,000 characters. */
export const SPEECH_PER_INSTALL_PER_DAY = 300;

export const SPEECH_MODEL = "eleven_flash_v2_5";
export const SPEECH_SAMPLE_RATE = 24000;
const MAX_BODY = 4 * 1024;
const UPSTREAM_TIMEOUT_MS = 8000;

/**
 * POST /speech: `{handler, text}` in, raw mono PCM out (assumed 16-bit signed
 * little-endian, which ElevenLabs' docs don't spell out). The voice is picked
 * here from the handler, so a client can't ask for an arbitrary one.
 */
export async function handleSpeech(request: Request, env: SpeechEnv): Promise<Response> {
  const key = env.ELEVENLABS_API_KEY?.trim();
  if (!key) throw new HttpError(503, "speech_offline", { message: "The handlers' voices are off until the server has its speech key. Use the phone's voice." });
  await checkSpeechLimits(env, request, installId(request));

  const body = await readJson(request, MAX_BODY);
  if (!isPlainObject(body)) throw new HttpError(400, "invalid_body");
  const handler = handlerVoice(body.handler);
  const voiceId = handler?.registered && voiceIdFor(handler);
  if (!voiceId) throw new HttpError(400, "unknown_handler");
  const line = speakable(text(body, "text", MAX_SPEECH_CHARS, "invalid_text"));
  if (!line) throw new HttpError(400, "invalid_text", { message: "text had nothing to say." });

  let upstream: Response;
  try {
    upstream = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${voiceId}/stream?output_format=pcm_${SPEECH_SAMPLE_RATE}`, {
      method: "POST",
      headers: { "xi-api-key": key, "Content-Type": "application/json" },
      body: JSON.stringify({ text: line, model_id: SPEECH_MODEL }),
      signal: AbortSignal.timeout(UPSTREAM_TIMEOUT_MS),
    });
  } catch (e) {
    console.error("speech unreachable", e instanceof Error ? e.name : "error");
    return unreachable();
  }
  if (!upstream.ok || !upstream.body) {
    console.error("speech failed", upstream.status);
    await upstream.body?.cancel();
    return unreachable();
  }
  return new Response(upstream.body, {
    headers: { "Content-Type": "application/octet-stream", "X-Sample-Rate": String(SPEECH_SAMPLE_RATE), "Cache-Control": "no-store" },
  });
}

function unreachable(): Response {
  return error(502, "speech_unreachable", { message: "Couldn't reach the handler's voice. Use the phone's voice." });
}

/** Drops square-bracket audio tags, which the live model would read out or ignore. */
function speakable(line: string): string {
  return line
    .replace(/\[[^\]]*\]/g, " ")
    .replace(/\s+/g, " ")
    .trim();
}

async function checkSpeechLimits(env: Env, request: Request, install: string, now = new Date()): Promise<void> {
  const ip = request.headers.get("CF-Connecting-IP") ?? "unknown";
  const minute = Math.floor(now.getTime() / 60_000);
  const perIp = await env.LIMITER.getByName(`speech-ip:${ip}`).hit(`m:${minute}`, SPEECH_PER_IP_PER_MINUTE, 60 - now.getUTCSeconds());
  if (!perIp.ok) throw new HttpError(429, "rate_limited", { message: "Too much talking. Use the phone's voice for a minute." }, { "Retry-After": String(perIp.retryAfter) });

  const day = londonWall(now).slice(0, 10);
  const perInstall = await env.LIMITER.getByName(`speech-install:${install}`).hit(`d:${day}`, SPEECH_PER_INSTALL_PER_DAY, 3600);
  if (!perInstall.ok) throw new HttpError(429, "daily_cap", { message: "That's today's quota of handler voice. The phone's voice takes over." }, { "Retry-After": "3600" });
}
