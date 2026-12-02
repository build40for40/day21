import { type JobContext, ServerOptions, cli, defineAgent, llm, voice } from "@livekit/agents";
import { fileURLToPath } from "node:url";
import { parseCallBrief } from "./call.ts";
import { Latency } from "./latency.ts";
import { soundStream, cuesIn, stripCues, withSounds } from "./sounds.ts";
import { resolveStack } from "./stacks.ts";

const AGENT_NAME = process.env.LIVEKIT_AGENT_NAME || "day21-voice";

/** The phone answers this RPC with what the stage's tool call came to: see `POST /calls/tool` on the Worker. */
const TOOL_RPC = "day21.tool";
/** The phone answers with this code when the tool's input needs fixing. */
const TOOL_INVALID = 2422;

function log(event: string, fields: Record<string, unknown>): void {
  console.log(JSON.stringify({ event: `day21.${event}`, ...fields }));
}

/** Plays the handler's sound cues where they fall in what it says. Only a pipeline stack's speech comes through here. */
class HandlerAgent extends voice.Agent {
  override async ttsNode(...[text, settings]: Parameters<voice.Agent["ttsNode"]>) {
    return withSounds(text, (words) => voice.Agent.default.ttsNode(this, words, settings));
  }
}

export default defineAgent({
  entry: async (ctx: JobContext) => {
    const startedAt = Date.now();
    const call = parseCallBrief(ctx.job.metadata);
    const { id: stackId, stack, fellBack } = resolveStack(call.stack, process.env);
    const base = { room: ctx.job.room?.name, stack: stackId, kind: stack.kind, stage: call.stage };
    if (fellBack) log("unknown_stack", { ...base, asked: call.stack });
    log("call_started", { ...base, models: stack.describe(process.env) });

    const latency = new Latency();
    const session = new voice.AgentSession(stack.build(process.env, call));

    let caller: Awaited<ReturnType<JobContext["waitForParticipant"]>> | undefined;
    const agent = new HandlerAgent({
      instructions: call.instructions,
      tools: Object.fromEntries(
        call.tools.map((tool) => [
          tool.name,
          llm.tool({
            description: tool.description,
            parameters: tool.inputSchema,
            execute: async (input: Record<string, unknown>, { ctx: run }) => {
              run.disallowInterruptions();
              let answer: string;
              try {
                answer = await ctx.room.localParticipant!.performRpc({
                  destinationIdentity: caller!.identity,
                  method: TOOL_RPC,
                  payload: JSON.stringify({ name: tool.name, input }),
                });
              } catch (e) {
                const code = (e as { code?: number }).code;
                log("tool_refused", { ...base, name: tool.name, code });
                if (code === TOOL_INVALID) throw new llm.ToolError(`${(e as Error).message} Fix the input and call ${tool.name} again.`);
                throw new llm.ToolError("The app couldn't take that just now. Tell them there's a fault on the line and ask them to say it once more.");
              }
              log("tool", { ...base, name: tool.name });
              // A tool that doesn't end the turn (the daily guide's tick_item)
              // gives the handler what the phone answered, and the call goes on.
              if (!tool.ends) return answer;
              // Capture's read-back is what they hear: a pipeline says it word for
              // word, and a realtime model is handed it to say.
              const readBack = typeof input.read_back === "string" ? input.read_back.trim() : "";
              if (readBack && stack.kind === "realtime") return `Filed. Now say this to them, word for word, and nothing else: ${stripCues(readBack)}`;
              if (readBack) session.say(readBack, { allowInterruptions: false });
              throw new voice.StopResponse();
            },
          }),
        ]),
      ),
    });

    let userStoppedAt: number | null = null;
    let bargedInAt: number | null = null;
    let agentState: string = "initializing";
    let interruptions = 0;
    let errors = 0;
    let firstAudioMs: number | null = null;

    session.on(voice.AgentSessionEventTypes.UserStateChanged, (ev) => {
      if (ev.newState === "speaking") {
        userStoppedAt = null;
        if (agentState === "speaking") bargedInAt = ev.speechTimestamp ?? ev.createdAt;
      } else if (ev.oldState === "speaking") {
        userStoppedAt = ev.speechTimestamp ?? ev.createdAt;
      }
    });
    session.on(voice.AgentSessionEventTypes.AgentStateChanged, (ev) => {
      agentState = ev.newState;
      if (ev.newState === "speaking") {
        if (firstAudioMs === null) firstAudioMs = ev.createdAt - startedAt;
        if (userStoppedAt !== null) latency.add("response_ms", ev.createdAt - userStoppedAt);
        userStoppedAt = null;
      } else if (ev.oldState === "speaking" && bargedInAt !== null) {
        interruptions++;
        latency.add("interruption_ms", ev.createdAt - bargedInAt);
        bargedInAt = null;
      }
    });
    session.on(voice.AgentSessionEventTypes.MetricsCollected, ({ metrics }) => {
      if (metrics.type === "realtime_model_metrics" || metrics.type === "llm_metrics") latency.add("model_ttft_ms", metrics.ttftMs);
      if (metrics.type === "tts_metrics") latency.add("tts_ttfb_ms", metrics.ttfbMs);
      if (metrics.type === "eou_metrics") latency.add("end_of_utterance_ms", metrics.endOfUtteranceDelayMs);
    });
    session.on(voice.AgentSessionEventTypes.Error, (ev) => {
      errors++;
      const cause = (ev.error as { error?: unknown }).error;
      log("error", { ...base, type: ev.error.type, error: cause instanceof Error ? cause.message : String(cause ?? ev.error.type) });
    });

    const cap = setTimeout(() => ctx.shutdown("max_duration"), call.maxMinutes * 60_000);
    ctx.addShutdownCallback(async () => {
      clearTimeout(cap);
      log("call_ended", {
        ...base,
        models: stack.describe(process.env),
        minutes: Math.round((Date.now() - startedAt) / 600) / 100,
        first_audio_ms: firstAudioMs,
        latency: latency.summary(),
        interruptions,
        errors,
        usage: session.usage,
      });
    });

    await session.start({ agent, room: ctx.room });
    await ctx.connect();
    ctx.room.localParticipant?.registerRpcMethod("interrupt", async () => {
      await session.interrupt();
      return "ok";
    });
    caller = await ctx.waitForParticipant();
    // The line is secured before the handler speaks. A realtime model speaks
    // in its own voice, so it gets the sounds alone.
    if (stack.kind === "realtime") {
      for (const id of cuesIn(call.ritual)) session.say("", { audio: soundStream(id), addToChatCtx: false, allowInterruptions: false });
    } else if (call.ritual) {
      session.say(call.ritual, { addToChatCtx: false, allowInterruptions: false });
    }
    session.generateReply({ userInput: call.opening });
  },
});

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  cli.runApp(new ServerOptions({ agent: fileURLToPath(import.meta.url), agentName: AGENT_NAME }));
}
