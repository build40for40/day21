# Day21

Day 21 of 40 for 40: brief a handler, out loud, on the one thing you can't miss in the next 24 hours. They ring you on a schedule they set, and close the mission out at the deadline. A Flutter app for iOS and Android, plus the Cloudflare Worker it talks to.

## Layout

```
apps/mobile/          Flutter app: the briefing call, mission screen, alarms, check-in calls, debrief
  lib/handlers/       handlers and their line pools (Mum, see docs/mum.md)
  lib/mission/        mission model, UK time, JSON store
  lib/escalation/     the mission's alarms and scheduling them
  lib/call/           MissionSession: one live call with the handler
  lib/voice/          VoiceService and its two providers: the original Worker call and LiveKit (see docs/livekit.md)
  lib/ui/             screens
workers/api/          Worker at build40for40.com/day21/api/v1: missions/turn (SSE, three stages), calls (LiveKit), speech, health; evals/ for the prompts
workers/api/landing/  The landing page, served by the same Worker at build40for40.com/spectrum/
  src/prompts/        shared call rules and the handler personas
  src/voices.json     each handler's voice, stings and line pools
agents/voice/         The LiveKit agent that speaks as the handler on a live call, and its table of voice stacks
scripts/              prerender-voices.mjs: handler lines to audio, by hand (see docs/voices.md)
pnpm-workspace.yaml   pnpm workspace: one lockfile for every JS and TS package
.github/workflows/    CI, filtered by path
```

## Setup

```sh
brew install pnpm                      # version pinned in package.json
brew install --cask flutter            # version pinned in apps/mobile/pubspec.yaml
(cd apps/mobile && flutter pub get)
pnpm install                           # every JS and TS package, from the repo root
cp workers/api/.dev.vars.example workers/api/.dev.vars
```

iOS builds need full Xcode (plus CocoaPods); Android builds need Android Studio or the Android SDK with Java 17. Without either, `flutter test` still runs, and the `App build` workflow can build both platforms when started by hand.

## Run it locally

Start the Worker, then point the app at it:

```sh
cd workers/api && pnpm dev                                                # :8787
cd apps/mobile && flutter run --dart-define=API_BASE=http://localhost:8787/day21/api/v1
```

- **iOS simulator:** `localhost` reaches the Mac.
- **Android emulator:** use `10.0.2.2` instead of `localhost`.
- **A real phone on the same Wi-Fi:** run `pnpm dev --ip 0.0.0.0` and use the Mac's LAN address.

Without `API_BASE` the app talks to production.

## Commands

```sh
# apps/mobile
flutter run                       # run on a connected device or simulator
flutter test                      # widget tests
flutter analyze                   # lint
dart format .                     # format (CI fails on unformatted code)

# workers/api
pnpm test                         # vitest in the Workers runtime
pnpm evals                        # the prompt evals: real calls to Claude, needs ANTHROPIC_API_KEY in .dev.vars
pnpm typecheck
pnpm dev                          # local Worker on :8787
pnpm types                        # regenerate worker-configuration.d.ts after changing wrangler.jsonc
pnpm wrangler <args>              # wrangler as the 40for40 profile
```

## CI

CI runs tests, deploys the Worker and publishes an Android build to GitHub Releases on every merge to `main` that touches the app.

- `app.yml` runs on PRs and pushes to `main` that touch `apps/mobile/`: format check, analyze and tests. Its Android debug build and iOS build without codesigning only run when the workflow is started by hand.
- `app-build.yml` runs on pushes to `main` that touch `apps/mobile/`, and by hand: tests, then a release APK and AAB kept as workflow artifacts for 30 days. On `main`, the APK is signed with the release keystore and published as a GitHub Release tagged `v<version>-<run>` (the version from `pubspec.yaml`, the run number as the build number). Without the `ANDROID_KEYSTORE_*` secrets it signs with debug keys and skips the release. The unsigned iOS `Runner.app` only builds when started by hand.
- `agent.yml` runs on PRs and pushes to `main` that touch `agents/voice/` or the pnpm workspace files: typecheck and tests, then on `main` only, `lk agent deploy` to LiveKit Cloud once the LiveKit secrets and `agents/voice/livekit.toml` exist (see docs/livekit.md).
- `api.yml` runs on PRs and pushes to `main` that touch `workers/api/` or the pnpm workspace files: typecheck and tests, then on `main` only, a deploy of `workers/api` once they pass.

## Deploy

Merging to `main` deploys the Worker through the shared `build40for40/actions` deploy step, after its tests pass. It needs the `CLOUDFLARE_API_TOKEN` org secret, and passes `ANTHROPIC_API_KEY`, `ELEVENLABS_API_KEY` and the three `LIVEKIT_*` keys to the Worker as secrets when those org secrets exist. Without the token the workflow still tests and skips the deploy. PRs never deploy.

## Getting it on phones

- **Android:** download the APK from the latest GitHub Release on a phone and install it (allow installs from unknown sources). Every release is signed with the same key, so a new one installs over the old one and keeps the saved missions.
- **Release keystore:** made once and kept outside the repo, as four repo secrets: `ANDROID_KEYSTORE_BASE64` (`base64 -i release.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD`. Losing it means testers uninstall once to move to a new key. Locally, `flutter build apk --release` signs with debug keys unless `ANDROID_KEYSTORE_PATH` and the other three are set.
- **iOS:** the unsigned build only proves it compiles; it can't be installed. Signing and store upload aren't wired yet.
