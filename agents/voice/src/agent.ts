import { type JobContext, ServerOptions, cli, defineAgent, llm, voice } from "@livekit/agents";
import { fileURLToPath } from "node:url";
import { parseCallBrief } from "./call.ts";
import { Latency } from "./latency.ts";
import { resolveStack } from "./stacks.ts";

const AGENT_NAME = process.env.LIVEKIT_AGENT_NAME || "day21-voice";

/** The phone watches the agent's attributes for this to file the mission. */
const MISSION_ATTRIBUTE = "day21.mission";

function log(event: string, fields: Record<string, unknown>): void {
  console.log(JSON.stringify({ event: `day21.${event}`, ...fields }));
}

export default defineAgent({
  entry: async (ctx: JobContext) => {
    const startedAt = Date.now();
    const call = parseCallBrief(ctx.job.metadata);
    const { id: stackId, stack, fellBack } = resolveStack(call.stack, process.env);
    const base = { room: ctx.job.room?.name, stack: stackId, kind: stack.kind, rung: call.rung };
    if (fellBack) log("unknown_stack", { ...base, asked: call.stack });
    log("call_started", { ...base, models: stack.describe(process.env) });

    const latency = new Latency();
    const session = new voice.AgentSession(stack.build(process.env, call));

    const agent = new voice.Agent({
      instructions: call.instructions,
      tools: {
        [call.completionTool.name]: llm.tool({
          description: call.completionTool.description,
          execute: async () => {
            await ctx.room.localParticipant?.setAttributes({ [MISSION_ATTRIBUTE]: "accomplished" });
            log("tool", { ...base, name: call.completionTool.name });
            return "Filed. The call can end.";
          },
        }),
      },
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
    await ctx.waitForParticipant();
    session.generateReply({ instructions: call.opening });
  },
});

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  cli.runApp(new ServerOptions({ agent: fileURLToPath(import.meta.url), agentName: AGENT_NAME }));
}
