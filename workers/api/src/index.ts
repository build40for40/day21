import { BriefError, parseBriefRequest, runBrief } from "./brief";
import { handleCall } from "./calls";
import { createClient } from "./claude";
import { BASE_PATH, HttpError, error, json, readJson } from "./http";
import { checkLimits, installId } from "./limits";
import { handleSpeech } from "./speech";
import { TurnError, parseTurnRequest, runTurn, sse, type TurnEvent } from "./turn";

export { Limiter } from "./limits";

const API_ROOT = "/day21/api";
const MAX_BODY = 64 * 1024;
const SSE_HEADERS = { "Content-Type": "text/event-stream; charset=utf-8", "Cache-Control": "no-cache, no-transform" };

export default {
  async fetch(request, env, ctx): Promise<Response> {
    const { pathname } = new URL(request.url);
    if (!pathname.startsWith(`${API_ROOT}/`) && pathname !== API_ROOT) return env.ASSETS.fetch(request);
    try {
      if (pathname === `${BASE_PATH}/health`) {
        if (request.method !== "GET") return methodNotAllowed("GET");
        return json({ ok: true, handlers: Boolean(env.ANTHROPIC_API_KEY?.trim()) });
      }
      if (pathname === `${BASE_PATH}/missions/brief`) {
        if (request.method !== "POST") return methodNotAllowed("POST");
        const key = await guard(env, request);
        const brief = parseBriefRequest(await readJson(request, MAX_BODY));
        try {
          return json({ dossier: await runBrief(createClient(key), brief) });
        } catch (e) {
          if (e instanceof BriefError) return error(422, "brief_unclear", { message: "The handler couldn't make a mission out of that. Say what and by when." });
          console.error("brief failed", e);
          return error(502, "handler_unreachable", { message: "Lost contact with the handler. Try again." });
        }
      }
      if (pathname === `${BASE_PATH}/missions/turn`) {
        if (request.method !== "POST") return methodNotAllowed("POST");
        const key = await guard(env, request);
        const turn = parseTurnRequest(await readJson(request, MAX_BODY));
        const { readable, writable } = new TransformStream<Uint8Array, Uint8Array>();
        const writer = writable.getWriter();
        const encoder = new TextEncoder();
        const emit = (event: TurnEvent) => void writer.write(encoder.encode(sse(event))).catch(() => {});
        const work = runTurn(createClient(key), turn, emit)
          .catch((e) => {
            console.error("turn failed", e);
            const message = e instanceof TurnError ? e.message : "Lost contact with the handler.";
            emit({ type: "error", code: "turn_failed", message });
          })
          .finally(() => writer.close().catch(() => {}));
        ctx.waitUntil(work);
        return new Response(readable, { headers: SSE_HEADERS });
      }
      if (pathname === `${BASE_PATH}/calls`) {
        if (request.method !== "POST") return methodNotAllowed("POST");
        return await handleCall(request, env);
      }
      if (pathname === `${BASE_PATH}/speech`) {
        if (request.method !== "POST") return methodNotAllowed("POST");
        return await handleSpeech(request, env);
      }
      return error(404, "not_found");
    } catch (e) {
      if (e instanceof HttpError) return e.toResponse();
      console.error("unhandled", e);
      return error(500, "internal_error");
    }
  },
} satisfies ExportedHandler<Env>;

function methodNotAllowed(allow: string): Response {
  return error(405, "method_not_allowed", undefined, { Allow: allow });
}

/** 503 until the model key is set, then the install id and the rate limits. Returns the key. */
async function guard(env: Env, request: Request): Promise<string> {
  const key = env.ANTHROPIC_API_KEY?.trim();
  if (!key) throw new HttpError(503, "handlers_offline", { message: "The handlers are off duty until the server has its model key." });
  await checkLimits(env, request, installId(request));
  return key;
}
