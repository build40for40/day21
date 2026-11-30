# Day21

Day 21 of 40 for 40: brief a handler on the one thing you can't miss in the next 24 hours, and they escalate until it's done. A Flutter app for iOS and Android, plus the Cloudflare Worker it talks to.

## Layout

```
apps/mobile/          Flutter app: pick a handler, brief, mission screen, escalation, the call, debrief
  lib/handlers/       handlers and their line pools: Juniper, Hale, ORLA, Gaffer Moss, Old Bramble
  lib/mission/        mission model, the pure escalation ladder, UK time, JSON store
  lib/escalation/     notification copy and scheduling, calendar slot
  lib/call/           MissionSession: one live call with the handler
  lib/voice/          Sous's voice layer and a call-shaped VoiceLoop
  lib/ui/             screens
workers/api/          Worker at build40for40.com/day21/api/v1: missions/brief, missions/turn (SSE), health
  src/prompts/        shared call rules and the handler personas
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

iOS builds need full Xcode (plus CocoaPods); Android builds need Android Studio or the Android SDK with Java 17. Without either, `flutter test` still runs and CI builds both platforms.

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
pnpm typecheck
pnpm dev                          # local Worker on :8787
pnpm types                        # regenerate worker-configuration.d.ts after changing wrangler.jsonc
pnpm wrangler <args>              # wrangler as the 40for40 profile
```

## CI

- `app.yml` runs on PRs and pushes to `main` that touch `apps/mobile/`: format check, analyze, tests, then an Android debug build and an iOS build without codesigning.
- `app-build.yml` runs on merges to `main` that touch `apps/mobile/` (or manually): release APK and AAB plus an unsigned iOS `Runner.app`, kept as workflow artifacts for 30 days. The build number is the run number.
- `api.yml` runs on PRs and pushes to `main` that touch `workers/api/` or the pnpm lockfile: typecheck and tests.
- `api-deploy.yml` deploys `workers/api` on pushes to `main` that touch it (or manually).

## Deploy

Merging to `main` deploys the Worker. It needs the `CLOUDFLARE_API_TOKEN` org secret, and passes `ANTHROPIC_API_KEY` to the Worker as a secret when that org secret exists. Without the token the workflow still tests and skips the deploy.

## Getting it on phones

- **Android:** open the latest `App build` run, download `day21-android-<run>`, and install `app-release.apk` (allow installs from unknown sources). Release builds are signed with debug keys for now.
- **iOS:** the unsigned build only proves it compiles; it can't be installed. Signing and store upload aren't wired yet.
