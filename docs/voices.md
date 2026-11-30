# Handler voices

What's wired for the handlers' voices, what a human still has to do with an ElevenLabs key, and what the rest of the app needs to do to use it. The reasoning and sources are in `docs/voice-and-personality.md`.

**Nothing here has been heard.** No key was available when this was built, so no voice was auditioned, no audio was rendered and no call to ElevenLabs was made. Everything is tested against fakes.

## What's wired

| Piece | Where | State |
| --- | --- | --- |
| Voices, stings, greetings and line pools | `workers/api/src/voices.json` | Five handlers written. Wren and Hale are registered, Tally, Bernie and Thistle are not |
| The app's line pools | `apps/mobile/lib/handlers/handlers.dart` | Wren and Hale, 8 lines per rung, mirroring `voices.json` |
| Live speech | `POST /day21/api/v1/speech` in `workers/api/src/speech.ts` | Answers 503 `speech_offline` until the key is set |
| The handler's voice in the call | `lib/voice/cloud/worker_text_to_speech.dart` inside `lib/voice/fallback_text_to_speech.dart`, passed as `characterVoice` in `lib/main.dart` | Wired. Falls back to the phone's voice today, because of the 503 |
| Pre-rendered audio | `scripts/prerender-voices.mjs` | Dry run works. Nothing rendered, nothing bundled |
| Voiced notification channels | `bundledSounds` in `lib/escalation/alerts.dart` | Empty until the audio exists |

### One file, three readers

`workers/api/src/voices.json` is the source of truth.

- **The Worker** imports it in `src/voices.ts`. `/speech` uses it to turn a handler id into a voice id.
- **The pre-render script** reads it for the stings, the greetings and every line.
- **The app** keeps its pools as Dart constants in `handlers.dart`, because the picker and the alerts need them without loading anything. `test/handlers/handlers_test.dart` reads `voices.json` and fails if a pool differs, and `app.yml` runs when `voices.json` changes. So a line changes in both files or CI says so.

### The cast, as wired

The Worker uses the first candidate that has an id. Candidates are in the research's order of preference.

| Handler | Registered | Calls you | Voice used now | Other candidates |
| --- | --- | --- | --- | --- |
| Wren | Yes | Agent | Alicia `BFd5oBc2DDna33pSi4Gf` | Florence `22N9cF8z0o7y23njdyaY`, Harriet `aAsWcN5jdLdiYG7Hq0YL`, Voice Design |
| Hale | Yes | Agent | Finley `fnYMz3F5gMEDGMWcH1ex` | Eldrin `6WwXjDDEMyNmFG95zycZ`, Lawrence `ktkP7Nsj67dw2zcplQYt`, Voice Design |
| Tally | No | Captain | Elowen `dvbL7qkNGZY1IqPGZAjM`, a stand-in | Voice Design first, then Elara `WQP7cQUF5aAS6Axh5yaa` |
| Bernie | No | Skip | Wyatt `FrS6cKLB1wg4WYgPa9GW`, a stand-in and probably an American man | Voice Design first, then Baxter `jSuBIjxMKhqIfb0wCK1F` |
| Thistle | No | Traveller | Florence `22N9cF8z0o7y23njdyaY`, a stand-in | Voice Design first, then Callum `fs2OqxduwXgp9foh2xjK` |

Tally, Bernie and Thistle want a designed voice. Their `Voice Design` candidate is listed first with a null id, so pasting an id there is all it takes to switch.

### The speech route

`POST /day21/api/v1/speech` with `{"handler": "wren", "text": "Agent. It's time."}` and the usual `X-Install-Id` header.

- Returns raw mono PCM at 24 kHz with an `X-Sample-Rate` header. The app assumes 16-bit signed little-endian, which ElevenLabs' docs don't spell out. If the voice comes out as noise, that assumption is the first thing to check.
- Uses `eleven_flash_v2_5` on the streaming endpoint, the same call the Day 11 prototype makes.
- Text is capped at 300 characters, and anything in square brackets is stripped.
- Only registered handlers are accepted. The voice id never comes from the client.
- Its limits are counted apart from the brief and turn limits, so a chatty call can't use up the Claude quota: 40 sentences a minute per IP and 300 per UK day per install. That is a cap on requests, at most 90,000 characters a day per install, not the character budget the research suggested, because the `Limiter` counts hits.
- Errors are JSON: 503 `speech_offline` with no key, 502 `speech_unreachable` when ElevenLabs fails, 429 `rate_limited` or `daily_cap`, 400 for a bad body. The app treats every one of them the same way and uses the phone's voice.
- Numbers are not normalised. The research suggested `apply_text_normalization`, but it wasn't confirmed to work with Flash, so the call rules keep telling Claude to write times in words instead.

### In the app

`FallbackTextToSpeech` gives the Worker 2.5 seconds per sentence. On an error or a slow answer it speaks that sentence with the phone's voice, and after three misses in a row it stops asking for the rest of the call. `VoiceLoop` is unchanged.

Expect the voice to change mid call when a sentence falls back. That is the trade for never going silent.

## Steps for a human with a key

1. **Get a paid ElevenLabs account.** Starter is enough. The free plan is non-commercial and can't use library voices through the API. Export the key in your shell as `ELEVENLABS_API_KEY`. Never commit it.

2. **Audition the candidates.** For each id in the table above, listen in the ElevenLabs app, or fetch a sample:

   ```sh
   curl -s "https://api.elevenlabs.io/v1/voices/BFd5oBc2DDna33pSi4Gf" -H "xi-api-key: $ELEVENLABS_API_KEY" \
     | jq '{name, category, preview_url, disable_at_unix}'
   ```

   A non-null `disable_at_unix` means the voice is being withdrawn. To change the pick, reorder `voice.candidates` in `voices.json` so the one you want comes first.

3. **Check notice periods.** The Infinity voices should have an infinite notice period. Harriet is a community voice and hers was never checked. Don't ship a community voice with no notice period. The search commands are in section 4 of the research doc.

4. **Run Voice Design for Tally, Bernie and Thistle** (and for Wren or Hale if no candidate fits). Each handler's `voice.designPrompt` in `voices.json` is ready to paste.

   ```sh
   jq -r '.handlers[] | select(.id == "tally") | .voice.designPrompt' workers/api/src/voices.json
   ```

   Send it to `POST /v1/text-to-voice/design` as `voice_description`, pick one of the three previews, save it with `POST /v1/text-to-voice`, then paste the new id into that handler's `Voice Design` candidate.

5. **Set the Worker secret.** Either add an `ELEVENLABS_API_KEY` org secret on GitHub, which the deploy workflow passes on, or set it by hand:

   ```sh
   cd workers/api
   pnpm wrangler secret put ELEVENLABS_API_KEY
   ```

   For local dev, copy `.dev.vars.example` to `.dev.vars` and fill it in.

6. **Deploy.** A change to `voices.json` deploys the Worker on merge to `main`.

7. **Pre-render.**

   ```sh
   node scripts/prerender-voices.mjs --dry-run     # what it would make, and the cost
   node scripts/prerender-voices.mjs               # Wren and Hale
   node scripts/prerender-voices.mjs --all         # the fast follows too
   ```

   It skips files that already exist unless you pass `--force`, so after changing a line or a voice, delete that file or force it. It defaults to `eleven_v4` through the Text to Dialogue endpoint. If the account can't use that, pass `--model eleven_v3`. If the jump between a pre-rendered line and the live Flash voice is jarring, pass `--model eleven_flash_v2_5`, which also halves the cost.

   The last dry run: 107 files and 7,023 characters for Wren and Hale, about $0.56 on v4. All five handlers come to 272 files and 18,009 characters, about $1.44. One take each.

8. **Listen to all of it**, then strip metadata if any file carries some (`exiftool -all= -overwrite_original <file>`) and commit the audio.

## What the script writes

| What | Where | Named |
| --- | --- | --- |
| Stings, one per handler per notified rung | `apps/mobile/android/app/src/main/res/raw/` | `<handler>_<rung>.mp3`, such as `wren_final_call.mp3` |
| Every line with no placeholder, plus the call greetings | `apps/mobile/assets/voice/<handler>/` | `<rung>_<number>.mp3`, such as `stand_down_03.mp3` |

- A sting's name is the channel's `baseId` in `alerts.dart` (`wren_check_in`, `wren_slot`, `wren_nudge`, `wren_final_call`, `wren_call_back`). Android finds a raw resource by name without the extension, so mp3 is fine.
- `<number>` is the line's position in its pool in `voices.json`, starting at 01. Lines with `{codename}`, `{objective}` or `{time}` are skipped, so the numbers have gaps. Reordering a pool changes which file is which: add new lines at the end.
- Every pool has at least three lines with no placeholder. Debriefs, stand downs and call greetings have none at all, so all of those can be rendered.

## What the app still has to do

**Notification channels.** One channel per handler per rung already exists in `alerts.dart`. Once the stings are in `res/raw`, add their names to `bundledSounds` (the script prints the list). Each channel's id then gains `_voice`, so Android makes a fresh channel with the sound, since a channel's sound can't change after it is created. The old silent channels stay in the phone's settings until something deletes them. The sting is a few words ("Agent. It's time."), and the varied line is the notification text.

**iOS.** Notification sounds there must be aiff, wav or caf and under 30 seconds. The script only writes mp3, so iOS keeps the default sound for now.

**The call greeting.** `callGreeting` in `voices.json` holds 8 opening lines per handler, written to be the first thing said when the call is answered. Nothing plays them yet: the call opens with a silent turn to Claude. To use them, list `assets/voice/<handler>/` in `pubspec.yaml`, decode one `call_greeting_NN.mp3` and play it through `AudioIO` when the call connects, then pass that line to the first turn as something the handler already said.

**Spoken debrief and stand down.** Every debrief and stand down line can be rendered. To play one, map the line `LinePicker` chose back to its position in the pool and play `assets/voice/<handler>/debrief_NN.mp3`.

**Saying it's an AI.** The research asks for one plain line where the handler is picked ("The handlers are AI voices. They're characters, not people.") and a small "AI voice" label on the call screen. Neither is built. The call rules already tell a handler to say yes plainly if asked.

**Registering a fast follow.** Add a `Handler` to `handlers.dart` with the pools copied from `voices.json`, add its id and persona to `personas.ts`, and set `registered` to true. Two things to settle first: the app calls everyone "Agent" (`agentName`, and the call rules say the same), while Tally says "Captain", Bernie "Skip" and Thistle "Traveller". And `Persona.pack` is typed as `"spy"` only.

## Persona notes

`personas.ts` and `shared.ts` were edited lightly rather than replaced:

- **Wren** gained her world from the research: the Night Desk, the kettle, the sticking cabinet, the good stapler, and no gadgets, chases or weapons.
- **Hale** gained his desk, the wobbly chair and the green pen, says when he isn't sure, and slows down on the final call instead of speeding up.
- **Call rules** gained one line: never tell someone who is driving to hurry, say one short thing at a time and offer to go quiet. The rule about saying yes plainly when asked whether you're an AI was already there.

Suggestions not made:

- **Use the pools as examples.** Putting three or four of a handler's own lines for the current rung into the turn prompt is the cheapest way to hold a voice. `voices.ts` already exports them.
- **Check before speaking.** `/speech` caps length and strips brackets, but nothing drops a sentence that breaks the rules. The research wanted an output check between Claude and the voice.
- **When the fast follows get personas:** Tally never refuses anything, never quotes odds or percentages, and never states a number about fuel, time or distance that the player didn't give. Bernie gets shorter and never shouts, with no real clubs, players or managers' catchphrases. Thistle is a hedge-witch, not a wizard, with no monsters and nobody getting hurt.

## Not verified

- How any voice sounds, including whether Alicia and Finley fit Wren and Hale, and each voice's gender and accent.
- That Infinity voices work through the API on a Starter plan.
- That `eleven_v4` is accepted on the endpoint the script uses, and the request shape for Text to Dialogue.
- The PCM sample format, and real latency from a phone through the Worker.
- How Flash reads numbers and symbols.
- That Android plays these mp3 files as channel sounds on a real phone.
- Names were not checked against trade mark registers.
