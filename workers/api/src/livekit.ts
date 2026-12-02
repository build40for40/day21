export interface LiveKitConfig {
  /** The project's `wss://` address, which the phone connects to. */
  url: string;
  apiKey: string;
  apiSecret: string;
}

export type LiveKitEnv = Omit<Env, "LIVEKIT_AGENT_NAME" | "VOICE_STACK" | "DEMO_CALLS_PER_DAY" | "DAY23_API"> & {
  DAY23_API?: string;
  LIVEKIT_URL?: string;
  LIVEKIT_API_KEY?: string;
  LIVEKIT_API_SECRET?: string;
  LIVEKIT_AGENT_NAME?: string;
  VOICE_STACK?: string;
  DEMO_CALLS_PER_DAY?: string;
};

/** How long the phone has to join with its token. The call itself can run longer. */
export const JOIN_TTL_SECONDS = 600;
const SERVER_TTL_SECONDS = 60;
const DISPATCH_TIMEOUT_MS = 8000;

export class LiveKitError extends Error {}

export function liveKitConfig(env: LiveKitEnv): LiveKitConfig | null {
  const url = env.LIVEKIT_URL?.trim();
  const apiKey = env.LIVEKIT_API_KEY?.trim();
  const apiSecret = env.LIVEKIT_API_SECRET?.trim();
  return url && apiKey && apiSecret ? { url, apiKey, apiSecret } : null;
}

/** A token that lets one phone join one room and talk, and nothing else. */
export function joinToken(config: LiveKitConfig, room: string, identity: string, now = new Date()): Promise<string> {
  return sign(config, identity, JOIN_TTL_SECONDS, now, {
    room,
    roomJoin: true,
    canPublish: true,
    canSubscribe: true,
    canPublishData: true,
    canUpdateOwnMetadata: false,
  });
}

/** Asks LiveKit to send the named agent into [room], which is created if it isn't there. */
export async function dispatchAgent(config: LiveKitConfig, room: string, agentName: string, metadata: string, now = new Date()): Promise<void> {
  const token = await sign(config, "day21-api", SERVER_TTL_SECONDS, now, { room, roomAdmin: true });
  let response: Response;
  try {
    response = await fetch(`${httpBase(config.url)}/twirp/livekit.AgentDispatchService/CreateDispatch`, {
      method: "POST",
      headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
      body: JSON.stringify({ room, agent_name: agentName, metadata }),
      signal: AbortSignal.timeout(DISPATCH_TIMEOUT_MS),
    });
  } catch (e) {
    throw new LiveKitError(`dispatch unreachable: ${e instanceof Error ? e.name : "error"}`);
  }
  if (!response.ok) {
    await response.body?.cancel();
    throw new LiveKitError(`dispatch failed: ${response.status}`);
  }
  await response.body?.cancel();
}

export function httpBase(url: string): string {
  return url.replace(/^ws(s?):\/\//, "http$1://").replace(/\/+$/, "");
}

async function sign(config: LiveKitConfig, subject: string, ttlSeconds: number, now: Date, video: Record<string, unknown>): Promise<string> {
  const issued = Math.floor(now.getTime() / 1000);
  const head = base64Url(JSON.stringify({ alg: "HS256", typ: "JWT" }));
  const claims = base64Url(JSON.stringify({ iss: config.apiKey, sub: subject, nbf: issued - 10, exp: issued + ttlSeconds, video }));
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(config.apiSecret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const signature = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(`${head}.${claims}`));
  return `${head}.${claims}.${base64Url(new Uint8Array(signature))}`;
}

function base64Url(input: string | Uint8Array): string {
  const bytes = typeof input === "string" ? new TextEncoder().encode(input) : input;
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
