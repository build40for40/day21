import { env } from "cloudflare:workers";
import { vi } from "vitest";

export type ClaudeBlock = { type: "text"; text: string } | { type: "tool_use"; id?: string; name: string; input: unknown };

/** One scripted Messages API response: a streamed reply, or an HTTP error. */
export type ClaudeReply = { content: ClaudeBlock[]; stop_reason?: "end_turn" | "tool_use" | "refusal" } | { status: number; message: string };

export interface ClaudeMock {
  /** The JSON bodies sent to the Messages API, in order. */
  requests: Record<string, any>[];
  replies: ClaudeReply[];
}

const ANTHROPIC_MESSAGES_URL = "https://api.anthropic.com/v1/messages";
let claudeMock: ClaudeMock | null = null;

/** Stands in for the Claude Messages API, answering each request with the next scripted reply as a stream. Any other fetch fails the test. */
export function mockClaude(...replies: ClaudeReply[]): ClaudeMock {
  if (!vi.isMockFunction(globalThis.fetch)) {
    vi.spyOn(globalThis, "fetch").mockImplementation(async (input, init) => {
      const request = new Request(input, init);
      if (request.url.startsWith(ANTHROPIC_MESSAGES_URL) && claudeMock) return claudeResponse(claudeMock, request);
      throw new Error(`Unexpected fetch: ${request.method} ${request.url}`);
    });
  }
  claudeMock = { requests: [], replies };
  return claudeMock;
}

async function claudeResponse(mock: ClaudeMock, request: Request): Promise<Response> {
  const key = request.headers.get("x-api-key") ?? request.headers.get("Authorization")?.replace(/^Bearer /, "");
  if (key !== env.ANTHROPIC_API_KEY) return Response.json(apiError("authentication_error", "bad key"), { status: 401 });
  mock.requests.push(await request.json());
  const reply = mock.replies.shift();
  if (!reply) return Response.json(apiError("invalid_request_error", "No scripted reply left"), { status: 400 });
  if ("status" in reply) return Response.json(apiError("api_error", reply.message), { status: reply.status });

  const events: [string, unknown][] = [
    ["message_start", { type: "message_start", message: { id: "msg_fake", type: "message", role: "assistant", model: "claude-fake", content: [], stop_reason: null, stop_sequence: null, usage: { input_tokens: 10, output_tokens: 1 } } }],
  ];
  reply.content.forEach((block, index) => {
    if (block.type === "text") {
      events.push(["content_block_start", { type: "content_block_start", index, content_block: { type: "text", text: "" } }]);
      const middle = Math.ceil(block.text.length / 2);
      for (const text of [block.text.slice(0, middle), block.text.slice(middle)]) {
        if (text) events.push(["content_block_delta", { type: "content_block_delta", index, delta: { type: "text_delta", text } }]);
      }
    } else {
      events.push(["content_block_start", { type: "content_block_start", index, content_block: { type: "tool_use", id: block.id ?? `toolu_fake_${index}`, name: block.name, input: {} } }]);
      events.push(["content_block_delta", { type: "content_block_delta", index, delta: { type: "input_json_delta", partial_json: JSON.stringify(block.input) } }]);
    }
    events.push(["content_block_stop", { type: "content_block_stop", index }]);
  });
  const stop_reason = reply.stop_reason ?? (reply.content.some((b) => b.type === "tool_use") ? "tool_use" : "end_turn");
  events.push(["message_delta", { type: "message_delta", delta: { stop_reason, stop_sequence: null }, usage: { output_tokens: 20 } }]);
  events.push(["message_stop", { type: "message_stop" }]);
  const body = events.map(([event, data]) => `event: ${event}\ndata: ${JSON.stringify(data)}\n\n`).join("");
  return new Response(body, { headers: { "Content-Type": "text/event-stream" } });
}

function apiError(type: string, message: string) {
  return { type: "error", error: { type, message } };
}

/** Reads a server-sent event stream into its events' data. */
export async function readEvents<T = unknown>(response: Response): Promise<T[]> {
  const text = await response.text();
  return text
    .split("\n\n")
    .filter(Boolean)
    .map((chunk) => {
      const [eventLine, dataLine] = chunk.split("\n");
      const data = JSON.parse(dataLine.replace(/^data: /, "")) as { type: string };
      if (eventLine !== `event: ${data.type}`) throw new Error(`Event name ${eventLine} doesn't match ${data.type}`);
      return data as T;
    });
}

let installs = 0;

/** A fresh install id, so each test gets its own daily cap. */
export function newInstall(): string {
  return `test-install-${Date.now().toString(36)}-${++installs}`.padEnd(16, "0");
}
