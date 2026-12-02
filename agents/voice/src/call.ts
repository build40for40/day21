/** What the Worker's `POST /calls` sends with the dispatch. Mirrors `CallBrief` in `workers/api/src/calls.ts`. */
export interface CallBrief {
  stack: string;
  handler: string;
  /** `capture`, `check_in` or `final`. */
  stage: string;
  instructions: string;
  opening: string;
  /** Played before the handler speaks, with `[[sound]]` cues. Empty for none. */
  ritual: string;
  /** The stage's one tool, with its JSON Schema as the Worker wrote it. */
  tool: CallTool;
  /**
   * Every tool on the call. Usually just `tool`, which ends the handler's turn.
   * The daily guide also has `tick_item`, which doesn't: what the phone answers
   * goes back to the handler as the tool's result.
   */
  tools: (CallTool & { ends: boolean })[];
  elevenlabsVoiceId: string | null;
  maxMinutes: number;
}

export interface CallTool {
  name: string;
  description: string;
  inputSchema: Record<string, unknown>;
}

const DEFAULT_MAX_MINUTES = 45;

function toolFrom(raw: unknown): CallTool | null {
  const tool = raw as Record<string, unknown> | undefined;
  const schema = tool?.input_schema;
  if (typeof tool?.name !== "string" || typeof tool.description !== "string" || typeof schema !== "object" || schema === null) return null;
  return { name: tool.name, description: tool.description, inputSchema: schema as Record<string, unknown> };
}

export function parseCallBrief(metadata: string): CallBrief {
  let raw: unknown;
  try {
    raw = JSON.parse(metadata);
  } catch {
    throw new Error("The dispatch metadata isn't JSON.");
  }
  if (typeof raw !== "object" || raw === null) throw new Error("The dispatch metadata isn't an object.");
  const input = raw as Record<string, unknown>;
  const text = (key: string): string => {
    const value = input[key];
    if (typeof value !== "string" || !value.trim()) throw new Error(`The dispatch metadata has no ${key}.`);
    return value;
  };
  const tool = toolFrom(input.tool);
  if (!tool) throw new Error("The dispatch metadata has no tool.");
  const listed = Array.isArray(input.tools)
    ? input.tools.flatMap((raw) => {
        const parsed = toolFrom(raw);
        return parsed ? [{ ...parsed, ends: (raw as Record<string, unknown>).ends !== false }] : [];
      })
    : [];
  const minutes = input.max_minutes;
  return {
    stack: typeof input.stack === "string" ? input.stack : "",
    handler: text("handler"),
    stage: text("stage"),
    instructions: text("instructions"),
    opening: text("opening"),
    ritual: typeof input.ritual === "string" ? input.ritual : "",
    tool,
    tools: listed.length ? listed : [{ ...tool, ends: true }],
    elevenlabsVoiceId: typeof input.elevenlabs_voice_id === "string" && input.elevenlabs_voice_id ? input.elevenlabs_voice_id : null,
    maxMinutes: typeof minutes === "number" && minutes > 0 ? minutes : DEFAULT_MAX_MINUTES,
  };
}
