# Day21

Day 21 of 40 for 40, built live on Twitch on Monday 30 November 2026. The problem is "Forgotten fuel refills", from Alex. The app has no name yet, so the slug is `day21` everywhere until it does.

- **Form factor:** a Flutter phone app for Android and iOS. Setup, commands and CI are in `README.md`.
- **Layout:** a monorepo. The Flutter app lives in `apps/mobile/` (run Flutter commands from there). `workers/api` is the Cloudflare Worker the app talks to, served at build40for40.com/day21/api (run its scripts from there with pnpm). The same Worker serves the landing page at build40for40.com/day21/ as static files from `workers/api/landing/day21/`, in the Black Tie look (black, bone and one line of brass). The folder and the routes in `wrangler.jsonc` get renamed when the app has a name. `agents/voice` is the LiveKit agent that speaks as the handler on a live call, deployed to LiveKit Cloud from `agent.yml` on merges to `main`. CI workflows are filtered by path, so each runs only when its component changes.
- **JavaScript and TypeScript dependencies:** pnpm, as one workspace. `pnpm-workspace.yaml` lists the packages (`workers/*`, `agents/*`, `packages/*`), the only lockfile is the root `pnpm-lock.yaml`, and the pnpm version is pinned in the root `package.json`. Run `pnpm install` from the root and `pnpm --filter <package> add <dep>` to add a dependency. Never npm or yarn, and never a `package-lock.json`. A new dependency with an install script needs an entry under `allowBuilds` in `pnpm-workspace.yaml`.
- **Tracking:** the Superthread `day21` board and the "Day 21 - plan & brief" page (https://app.superthread.com/40for40/page-189-day-21-plan--brief).

Shared 40 for 40 context lives in `../AGENTS.md`.

## The problem

From the site, submitted by Alex:

> My wife regularly forgets to refuel her car. On several occasions already (more than 5!) she ran out of fuel and required rescuing including:
> - police towing off motorway
> - road services towing off bridge to a safe location to unblock one of 2 lanes and release build up traffic
> - getting into cab to buy canister and petrol at petrol stations to fill up to get to next petrol station
> - etc
>
> We already have 4 spare petrol canisters in the car and at home …
>
> Despite fuel gauge being in front of eyes and yellow lamp flashing - she still manages to forge to fill up petrol …
>
> Is there an effective and tech friendly way to have reminders apart from putting a yellow sticky note on windscreen reminding to check fuel?
>
> She has recently been diagnosed with ADHD.
> I know of other friends who have issues with their close ones forgetting doing household tasks etc…
> Resolution may also be helpful to others to expand this helper to other required tasks …

## From the definition chat

Taken from the Superthread page "Day 21 - definition":

- **It's more than a reminder.** Running out of fuel affects safety, and forgetting runs on a spectrum of severity.
- **When it happens:** when she's alone, at any point across roughly six chances to refuel. The warning light leaves about 100 km, and a quarter tank is the cue to act.
- **Why it happens:** a more interesting task grabs her attention in the moment and the earlier one gets dropped. The real "when" is whenever several tasks compete for attention.
- **The key question** is how to make the urgent task the most urgent one, without making it so urgent that she drops everything else.
- **It could go wider,** to other household tasks people forget.

## What we're building

Your to-do list becomes a mission. You brief an original handler on the one thing you can't miss in the next 24 hours, and the handler escalates as the deadline gets close: a check-in, then nudges, then a final mission call. In the final window the handler takes over the screen with a live voice call and stays in your ear until it's done. It's for the heavy end of ADHD, where normal reminders already fail, and it works for anything high stakes (fuel, school pickups, important papers), not just fuel.

## What's built (the MVP)

- **Handlers** (`apps/mobile/lib/handlers/`): one handler for now, **Mum**, head of the spy section (id `mum`, pack `spy`). Her character bible, episode structure, intel rules, escalation reasons, lines and the reference dog food episode are in `docs/mum.md`, the source of truth for her persona and lines. "Mum" is a callsign, not a family role. She calls the user "Agent", never gendered or described. With one handler there's no picker: first launch goes straight to the briefing. The pack structure stays, so future packs (coach, politics) add handlers, and the picker comes back once there's more than one. The fast follows are written in `voices.json` but not registered: Tally (ship AI, "Captain"), Bernie (football gaffer, "Skip") and Thistle (fantasy, "Traveller"). When they come back: Tally may make up ship's logs for fun but never a number about fuel, time, distance or anything the user could act on, and Bernie gets calmer near the whistle, never the hairdryer. Each handler has a pool of lines per rung (`LineRung`), and `LinePicker` never repeats one inside a mission while the pool lasts. Their call personas live in `workers/api/src/prompts/personas.ts`, matched by handler id.
- **Tone rules** for every persona prompt and line: the handler is on the user's side, a bit fallible, and funny about the clock, never about them. Handlers say yes plainly if asked whether they're an AI, then carry on in character. Escalation makes lines shorter and quieter, not angrier. Disappointment is brief, about the situation, and always followed by a way back. Every check-in gives a reason that gets heavier with the rung (story, then practical, then the real cost from the brief), names the task in plain words and ends with a clear ask. Mum reads the room: a terse agent gets a terse Mum. Intel is general knowledge only: never an invented phone number, link, price, policy or renewal date. Finishing early earns the pilot episode pride lines. Family safe, though today's build is for adults (16+), with no kids mode. Nothing borrowed from spy films or TV, and the two famous film phrases from the research stay out of copy, prompts and tests entirely. Every mission gets a fresh codename (the app sends recent ones with the brief).
- **Voices** (`docs/voices.md` has the steps): `workers/api/src/voices.json` is the one file for each handler's ElevenLabs voice (candidate ids in order of preference plus a Voice Design prompt), the short spoken stings for notification channels, the call greetings and the line pools, 8 per rung. Mum's voice is Harriet, Mature British Actress (`aAsWcN5jdLdiYG7Hq0YL`), kept there and never in a prompt, because the provider (ElevenLabs or Gemini) is still open. The pools in `lib/handlers/handlers.dart` mirror it and `test/handlers/handlers_test.dart` fails if they drift. `POST /day21/api/v1/speech` takes `{handler, text}`, picks the voice on the server and streams ElevenLabs Flash v2.5 as 24 kHz PCM, with its own limits and a 503 until `ELEVENLABS_API_KEY` is set. In the app `WorkerTextToSpeech` calls it one sentence at a time inside `FallbackTextToSpeech`, which drops to the phone's voice on any error or slow answer. `scripts/prerender-voices.mjs` renders every line without a placeholder to audio. Tally, Bernie and Thistle are written and voiced in `voices.json` but not registered in `HANDLER_IDS` or the picker. No voice has been auditioned yet.
- **Brief:** `POST /day21/api/v1/missions/brief` takes `{text, handler, now, recent_codenames}` and returns a dossier (codename, objective, deadline, last safe moment, trap, summary, stakes, intel). With no deadline, or one more than 24 hours away, the deadline is exactly 24 hours from now; shorter ones stay as given. `stakes` (what failing costs) feeds the final call, and `intel` (front door, side entrance, fallback and cover story) shows on the mission screen. Missions saved before those fields existed still load. Claude answers in UK wall clock times through a JSON schema; the Worker turns them into instants and keeps them inside the next 24 hours. The user can edit both times on the dossier screen.
- **Ladder** (`apps/mobile/lib/mission/ladder.dart`): a pure function of now, deadline, last safe moment and an optional slot. A check-in half an hour in (missions over an hour, no slot yet), nudges from the slot or from the final window (4 hours before the last safe moment, shrunk to three quarters of the lead for short missions) that halve the gap each time, then the final call at the last safe moment, repeated twice before the deadline.
- **Escalation** (`apps/mobile/lib/escalation/`): `alerts.dart` turns rungs into notification copy (pure) on one Android channel per handler per rung (`mum_final_call` and so on), because Android fixes a channel's sound and that's where each handler's pre-rendered voice goes. List a channel in `bundledSounds` once its `res/raw` file exists; its id gains `_voice` so Android makes a fresh channel with the sound. `escalation.dart` schedules them with `flutter_local_notifications` (alarm clock mode on Android with an inexact fallback, time sensitive on iOS, a full screen call style alert for the final call), cancels everything on complete or stand down, and books a call back when they hang up early. The check-in slot goes to the calendar with `add_2_calendar`.
- **The call** (`apps/mobile/lib/call/mission_session.dart`, `lib/voice/`): `MissionSession` is modelled on Sous's `CookingSession`; `POST /missions/turn` streams one handler turn over SSE with the persona, dossier, rung, intel age and the call so far, and a `mission_accomplished` tool ends it. The voice layer is Sous's (`AudioIO`, `SpeechToText`, `TextToSpeech`, sherpa-onnx Moonshine on the phone, the phone's own voice tuned per handler as the fallback for the `characterVoice` seam), with a call-shaped `VoiceLoop`: no wake word, stop words cut the handler off, silence makes the handler check in. Without the earpiece download (Moonshine tiny, about 30 MB) the call runs as text with quick replies.
- **The call over LiveKit** (`docs/livekit.md` has the whole design): behind `--dart-define=DAY21_VOICE=livekit`, off by default and not yet tried from the app on a phone. The call screen only knows `VoiceService` (`lib/voice/voice_service.dart`), with two providers: `WorkerVoiceService` (the original above) and `LiveKitVoiceService`. `POST /day21/api/v1/calls` builds the same briefing a turn gets, sends the agent into a fresh room with it as dispatch metadata and returns a ten minute token for that room, with a 503 until `LIVEKIT_URL`, `LIVEKIT_API_KEY` and `LIVEKIT_API_SECRET` are set. The agent picks a named stack per call from `agents/voice/src/stacks.ts`: `gemini-live` (our own `GEMINI_API_KEY` when set, else LiveKit Inference), `openai-realtime` (LiveKit Inference) or `claude-elevenlabs` (Deepgram Flux, Claude and Mum's ElevenLabs voice). The Worker's `VOICE_STACK` var is the switch (`claude-elevenlabs` for now), so changing models needs no new app. All three stacks have completed a real call from a script standing in for the phone. `CallMetrics` times both providers the same way and prints `day21.call_metrics` when a call ends.
- **Storage:** one JSON file on the phone (`MissionStore`): a random install id, the chosen handler, the open mission and the last 20 finished ones. No accounts.
- **Limits:** a `Limiter` Durable Object counts 30 requests a minute per IP and 200 per UK day per install (`X-Install-Id` header). Routes answer 503 until `ANTHROPIC_API_KEY` is set. `/speech` counts separately: 40 sentences a minute per IP and 300 per UK day per install.

## How this repo works

- **Keys stay on the server.** Model and API keys are Worker secrets (`.dev.vars` locally, Cloudflare secrets in production). Nothing secret ships in the app.
- **One API base.** Every route lives under `/day21/api/v1`. The app reads its base from `lib/config.dart`, which defaults to production and takes `--dart-define=API_BASE=...` for local dev.
- **Tests never reach the network.** The app's tests swap in `http`'s `MockClient` (`test/support/fake_api.dart` scripts the Worker) and fake the phone (`test/support/fakes.dart`); the Worker's run in the Workers runtime through `@cloudflare/vitest-plugin`, with Claude faked by `src/testing.ts`. App tests sit in `apps/mobile/test/`, mirroring `lib/`; Worker tests sit next to their source as `*.test.ts`.
- **CI tests everything and deploys the Worker, but doesn't build the app yet.** PRs and pushes to `main` run the Flutter analyze and tests (`app.yml`) and the Worker typecheck and tests (`api.yml`). Merging to `main` deploys the Worker from `api.yml` once its tests pass. The Flutter builds (`app-build.yml`, and the build jobs in `app.yml`) only run when started by hand.
- **App ID:** `com.build40for40.day21` on both platforms, a placeholder until the app has a name. Confirm it before any store submission.
- **Real hardware is checked on a phone.** Anything using the mic, notifications with the app closed, the full screen call or background work can only be proven on a device, so say in the PR what was tried on which phone. Phone screenshots that show someone's account never get committed.

## Decided

From the "Day 21 - plan & brief" page:

- **Form factor:** a Flutter phone app from the kit's `templates/mobile-app` (the Sous stack). **Android first,** because an APK installs without a store. iOS through TestFlight later, if the Apple Developer account is ready.
- **No Flutter web MVP.** Everything that makes this work is native: alarms with the app closed, the full screen call, the mic, the calendar, the camera.
- **No Twilio or WhatsApp.** The "call" is a live voice session in the app that takes over the screen like an incoming call.
- **No daily reset.** A mission starts when you brief it and lasts until its own deadline, at most 24 hours. One open at a time, and finishing one lets you brief the next straight away. No streaks, and **Stand down** ends a mission with no shame.
- **Escalation runs on the phone** as local notifications (check-in, nudges, final mission call), so it works offline and with the app closed.
- **Genre packs, all original:** spy first, with Mum as its one handler; more packs (coach, politics, and the written fast follows) add handlers later. No licensed IP and nothing commercial.

## Still open

- The name. Mum is the only handler; the fast follows aren't built yet.
- Whether Mum's voice comes from ElevenLabs or Gemini. The LiveKit stacks make this a setting: `claude-elevenlabs` keeps Harriet, the realtime stacks use the model's own voice.
- Whether the LiveKit call replaces the original. It needs a LiveKit Cloud project, the agent deployed and a benchmark on real phones first.
- Whether the final window is 4 hours by default.
- Whether TestFlight is realistic today.
- Whether rate limits are enough without sign-in.

## Rules

Use obviously fake people and data in fixtures and tests. Nothing about the real problem owner or their family goes in this repo.
