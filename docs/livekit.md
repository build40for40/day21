# The live call over LiveKit

The mission call can run two ways. The original is still the default, and the LiveKit one sits behind a build flag until it has been tried on real phones.

| | `worker` (default) | `livekit` |
| --- | --- | --- |
| Ears | Moonshine on the phone (`sherpa_onnx`) | Whatever the stack uses, on the server |
| Brain | Claude, one `POST /missions/turn` per turn over SSE | The stack's model, in a LiveKit agent |
| Mouth | ElevenLabs a sentence at a time through `POST /speech`, phone voice as fallback | Streamed from the agent over WebRTC |
| Talking over the handler | Stop words only, half duplex | Real barge-in, with echo cancellation from WebRTC |
| Works with no earpiece download | Yes, as text | Yes, nothing to download |

## What was there before

There was never an ElevenLabs conversational SDK in the app. The call was a loop we built ourselves, so that's what the first adapter wraps:

- `MissionSession` holds the transcript and streams each handler turn from the Worker for a stage: `capture`, `check_in` or `final`.
- `VoiceLoop` opens the mic, feeds Moonshine, splits the streaming reply into sentences, has each one synthesised and plays them in order. Interrupting is by stop word ("hold on", "wait"), because the mic mostly hears the handler while it talks.
- The system prompt is built on the Worker for every turn in layers: `CORE`, the cast, the stage brief and the live facts. Each stage has one tool (`file_mission`, `end_call`, `close_mission`), and a call ends when the handler uses it. History is the list of lines the phone sends back each turn.

All of the prompt layers, the stage tools and the checks on what the handler files are reused as they are. Only the transport and the models are new.

## How a LiveKit call works

```
phone ── POST /day21/api/v1/calls ──▶ Worker ── CreateDispatch(room, agent, briefing) ──▶ LiveKit Cloud
  ▲                                     │                                                    │
  └──── { server_url, token } ◀─────────┘                                                    ▼
phone ◀══════════════ WebRTC audio, transcripts, agent state ══════════════▶ agents/voice (the handler)
```

1. The phone posts the stage and the open mission to `POST /calls`, the same fields as a turn without the transcript.
2. The Worker builds the full briefing (the same layers a turn gets), makes a fresh room name, asks LiveKit to send the agent into it with the briefing and the stage's tool as dispatch metadata, and returns a token for that room only. The token lasts ten minutes and can join, speak and listen, nothing else.
3. The phone joins with `livekit_client`. The agent joins, reads the briefing, picks its models and speaks first once the phone is in the room.
4. When the handler uses the stage's tool, the agent sends the raw input to the phone over the `day21.tool` RPC. The phone posts it to `POST /calls/tool`, which applies the same checks and clock sums a turn does and returns the same event (`mission`, `end_call` or `close`). The call screen acts on it exactly as it does on the original call. If the Worker refuses the input, the refusal goes back to the handler to fix and try again.
5. A capture call ends with the tool's `read_back`. A pipeline stack says it word for word, and a realtime model is handed it to say.
6. A check-in that hears it's done carries on as the `final` stage, as on the original call. Over LiveKit that's a second room with the final briefing, so there's a short reconnect before the closing script.

The phone asks the Worker, not the agent, because the phone holds the install id for the rate limits and the app's own clock, which the test panel can move.

The LiveKit keys and every model key stay on the server. The phone only ever holds the room token.

## Switching models

A **stack** is a named set of models. The table is `STACKS` in `agents/voice/src/stacks.ts`:

| Stack | Kind | Models | Keys it needs |
| --- | --- | --- | --- |
| `gemini-live` | Realtime, voice tied to the model | `gemini-3.8-live` on our own Google key when `GEMINI_API_KEY` is set, else `google/gemini-live` through LiveKit Inference | `GEMINI_API_KEY`, or none |
| `openai-realtime` | Realtime, voice tied to the model | `openai/gpt-realtime-2.1` through LiveKit Inference | None beyond LiveKit |
| `claude-elevenlabs` | Pipeline, Mum keeps her own voice | Deepgram Flux (Inference), Claude, ElevenLabs with the handler's voice from `voices.json` | `ANTHROPIC_API_KEY`, `ELEVENLABS_API_KEY` |

The stack is chosen per call, in this order:

1. The `stack` field of the `POST /calls` body. A dev build sends it with `--dart-define=DAY21_VOICE_STACK=claude-elevenlabs`.
2. The Worker's `VOICE_STACK` var in `wrangler.jsonc`, set to `claude-elevenlabs` for now so Mum keeps her own voice. This is the switch for everyone: change it, deploy the Worker, and the next call uses the new models. No new app and no agent deploy.
3. The agent's own `VOICE_STACK`, then `claude-elevenlabs`. A name the agent doesn't know falls back here and logs `day21.unknown_stack`.

Models inside a stack are env vars on the agent: `GEMINI_LIVE_MODEL`, `GEMINI_LIVE_VOICE`, `OPENAI_REALTIME_MODEL`, `OPENAI_REALTIME_VOICE`, `PIPELINE_STT`, `CLAUDE_MODEL` and `ELEVENLABS_MODEL`.

**To add a stack,** add an entry to `STACKS` and deploy the agent. A model that LiveKit Inference serves is a one line entry with its model string. One that needs a provider plugin (the way Claude and ElevenLabs do) also needs the plugin added with `pnpm --filter @day21/voice-agent add` and its key set as an agent secret. A provider that only has a Python plugin can run as a second agent under another name: point the Worker's `LIVEKIT_AGENT_NAME` at it and have it read the same dispatch metadata (`CallBrief` in `workers/api/src/calls.ts`).

## In the app

`lib/voice/voice_service.dart` is the one thing the call screen knows about. It covers connecting and hanging up, mute, typed replies, interrupting, the connection and who is speaking, the transcript, audio levels, tool events and errors.

- `WorkerVoiceService` wraps the original `MissionSession` and `VoiceLoop`.
- `LiveKitVoiceService` wraps `livekit_client`'s `Session`. Echo cancellation, noise suppression and gain control are on, the speaker is preferred unless a headset is connected, and the mic opens before the room connects so the first words aren't lost.

`Services.callFor` picks one. Build with `--dart-define=DAY21_VOICE=livekit` for LiveKit; anything else is the original.

## On the landing page

The landing page at build40for40.com/spectrum/ has a live briefing call with Mum, so anyone can try her without installing the app. It's plain JavaScript (`workers/api/landing/spectrum/call.js`), not a Flutter web build: the app's phone-only parts (Moonshine, local alarms, the mission store) don't run in a browser, and the call only needs a LiveKit room, which `livekit-client` gives the page for one script tag.

- **Call Mum now** loads `livekit-client` from jsdelivr, pinned with an integrity hash, only when it's tapped, so the page stays light for everyone who doesn't.
- It asks for the mic, then posts `{handler: "mum", stage: "capture", now, demo: true}` to `POST /calls` with a random install id kept in local storage. The page and the API are the same Worker, so there's no CORS.
- The call draws inside the hero's phone: the transcript from `lk.transcription`, who's speaking from the agent's `lk.agent.state`, a text box that sends on `lk.chat`, and a mute button. With the mic refused it's typing only.
- When Mum files, the `day21.tool` RPC goes to `POST /calls/tool` exactly as the app's does. The page waits for her read-back, hangs up and shows the mission file with the times she'd ring, plus a nudge to get the app.

A demo call is a briefing only, on the Worker's `VOICE_STACK` whatever the page asks for, and the agent hangs up after `DEMO_CALL_MINUTES` (4). The page hangs up at four minutes as well.

## Setting it up

Tried on 30 November 2026 against a real LiveKit Cloud project, with the Worker and the agent running on a laptop and a script standing in for the phone. `claude-elevenlabs` and `gemini-live` each ran a capture call (opener, questions, `file_mission` checked by the Worker, read-back spoken) and a check-in ending in `end_call`. `openai-realtime` was tried before the three stages landed and not since. An interrupt stopped the handler within half a second. From a typed message to the handler starting to speak took about a second on each: `gemini-live` and `openai-realtime` through LiveKit Inference, and `claude-elevenlabs` with Claude Haiku. Real microphone audio and the Flutter app itself haven't been tried yet, so there are no end of speech or barge-in timings.

To turn it on:

1. Create a LiveKit Cloud project and sign the CLI in: `lk cloud auth`.
2. Give the Worker its keys: `LIVEKIT_URL`, `LIVEKIT_API_KEY` and `LIVEKIT_API_SECRET` as GitHub org secrets (the deploy passes them on), or with `pnpm wrangler secret put` from `workers/api`. Until they're set `POST /calls` answers 503 `calls_offline`.
3. Create the agent once from `agents/voice` with `lk agent create`, and commit the `livekit.toml` it writes (it holds the agent and project ids, no secrets). After that, merging to `main` deploys it: `agent.yml` runs `lk agent deploy` with the same three LiveKit secrets and passes `GEMINI_API_KEY`, `ANTHROPIC_API_KEY` and `ELEVENLABS_API_KEY` on as agent secrets when those org secrets exist. Until the LiveKit secrets and `livekit.toml` are there, the deploy is skipped with a notice. LiveKit Cloud supplies the agent's own LiveKit keys.
4. Build the app with `--dart-define=DAY21_VOICE=livekit`.

`GEMINI_API_KEY` is a Gemini API key, which needs no project id. A project id only matters for Gemini through Vertex AI, which signs in with a service account instead, and the agent doesn't use it.

To run it all on a laptop, put the three `LIVEKIT_*` values (and any model keys) in a `.env` at the repo root, then:

- **Agent:** from `agents/voice`, `node --env-file=../../.env src/agent.ts dev`.
- **Worker:** copy the `LIVEKIT_*` lines into `workers/api/.dev.vars` and run `pnpm dev`. `wrangler dev` only loads the secrets named under `secrets.required` in `wrangler.jsonc`, so add the three names there while testing or `POST /calls` stays at 503. Don't commit that until the org secrets exist: a deploy fails when a required secret is missing.

**Claude's thinking is switched off on the way out.** With a tool defined, Claude Haiku thinks before it answers unless told not to, which cost about three seconds a turn on the first live run. The Anthropic plugin has no option for it, so `stacks.ts` gives the plugin a client whose requests get the same thinking rule the Worker uses (`thinkingFor`). If the plugin grows a thinking option, use that and drop the wrapper. The plugin also pins an old `@anthropic-ai/sdk` (0.33), which is why the agent depends on that exact version.

## Measuring it

Both providers are timed the same way on the phone by `CallMetrics`, from what the call screen sees. When a call ends the app prints one line:

```
day21.call_metrics {"provider":"livekit","seconds":94,"connect_ms":812,"first_audio_ms":1630,"response_ms":{"count":9,"p50":540,"p95":910},"interruption_ms":{"count":2,"p50":180,"p95":240},"errors":0,"reconnections":0}
```

- `connect_ms`: opening the line to it being up. `first_audio_ms`: to the handler's first word.
- `response_ms`: them going quiet to the handler starting to speak.
- `interruption_ms`: them talking over the handler to the handler stopping.

Read it with `flutter logs`. Run the same mission on the same phone and network with and without `DAY21_VOICE=livekit` to compare. One caveat: the original only knows they've stopped talking once Moonshine's endpointing fires, so its `response_ms` starts later than LiveKit's and flatters it a little.

The agent logs the server's view as JSON lines, read with `lk agent logs`: `day21.call_started`, `day21.tool`, `day21.tool_refused`, `day21.error`, and `day21.call_ended` with the stack, the minutes, `response_ms`, `interruption_ms`, model time to first token and TTS time to first byte as p50 and p95, plus the session's token and character usage. Cost per minute is that usage at each provider's price, divided by `minutes`, plus LiveKit's own agent and Inference minutes.

## Limits

- `POST /calls` counts against the same limits as every other route: 30 a minute per IP and 200 a day per install.
- The agent ends a call after 45 minutes (`MAX_CALL_MINUTES` in `calls.ts`), so a line left open can't bill for ever.
- Landing page demo calls also count against 5 a UK day per IP (`DEMO_CALLS_PER_IP`) and the Worker's `DEMO_CALLS_PER_DAY` var for every visitor together (100 for now). Set it to `0` and deploy to close the demo, which then answers 503 `demo_off`.
- None of this stops someone who skips the page and calls `POST /calls` without `demo`. The install id is whatever the caller sends, so the per install cap is soft. Turnstile on the demo, or app attestation for the app, is what would harden it.

## Still to check on real phones

- Mic permission refused: the call should drop to typing. That path is untested.
- Bluetooth headsets, and moving between Wi-Fi and mobile data mid call.
- The call with the screen locked and the app in the background. iOS has the audio background mode. Android has no foreground service for the mic yet, and the original call has the same gap.
- Whether each model uses its stage's tool as reliably as on the original call. The evals in `workers/api/evals` only cover the Worker's turns. Claude Haiku sometimes says a line before `file_mission` where the brief asks for the tool alone, which is harmless on a live call but worth comparing with Sonnet (`CLAUDE_MODEL`), the model the prompts were tuned on.
- The iOS microphone prompt says speech is turned into text on the phone. That stops being true on a LiveKit call and needs new wording before this ships to anyone.
