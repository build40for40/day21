# UI map

What the Day 21 app (soon Spectrum) actually puts in front of someone, in the order a real mission runs, so the brand gets designed around the product and not the other way round.

Read from the code on `main` at `ce8048d`: `apps/mobile/lib/ui/`, `lib/escalation/`, `lib/handlers/`, `lib/mission/ladder.dart` and `lib/main.dart`. Screenshots in `docs/ui-map/` are widget renders at 390 x 844 (some taller to show the whole scroll) using the test fakes and the fake SILVER KITE mission. One catch: the big filled buttons ("Call Mum", "Mission complete", "Brief the next one", "Hang up", "It's done", "Turn on notifications") use an 18pt semibold label that the test renderer can't resolve, so those labels show as blocks. Everything else is as the phone draws it, minus the system font (Roboto here).

Today's app look is Material 3 dark with a teal seed (`#2F6F5E`, Mum's colour) on `#0E1113`. It isn't Black Tie yet. Nothing below assumes it should stay teal.

## 1. Every surface, in mission order

### 1.1 First launch: straight to the brief

`HandlerPickerScreen` exists ("Choose your handler", one card per handler with an initial in a coloured circle, pack name and tagline) but with only Mum registered nobody sees it. First launch lands on the brief. The picker comes back when Tally, Bernie or Thistle ship, so the brand needs a handler card and a handler avatar that isn't just a letter in a circle.

### 1.2 Brief (`brief_screen.dart`) · [01-brief](ui-map/01-brief.png), [02-brief-error](ui-map/02-brief-error.png)

- **For:** saying the one thing you can't miss in the next 24 hours, in your own words.
- **Elements:** app bar "Mum is listening". Headline "What needs doing in the next 24 hours?". Helper "The one thing you really can't miss. Say when it has to be done by if you know." A 3 to 6 line text field, 1000 characters, hint "Pick up Maya at 4. Fill the car up before the motorway tomorrow morning." One big button, "Brief Mum".
- **States:** empty (button live but does nothing), loading (spinner inside the button, maybe several seconds while Claude writes the dossier), error in red under the field ("Can't reach HQ. Check your signal and try again." offline, "HQ fumbled that one. Try again." otherwise, or the Worker's own message like "Say what and when."). Rate limited and no key come through as the generic error.
- **Under 2 seconds:** "Mum is listening, tell her the thing." It's the front door of the whole app and currently looks like a form.

### 1.3 Dossier (`dossier_screen.dart`) · [03-dossier](ui-map/03-dossier.png)

- **For:** the reveal. Turning a chore into a mission, and letting the user correct the two times before anything is scheduled.
- **Elements, top to bottom:** label CODENAME, the codename huge (`displaySmall`, two words in caps, e.g. SILVER KITE). A one line summary. OBJECTIVE in `titleLarge` (plain words, e.g. "Pick up Maya from Little Acorns"). Two tappable time tiles with a pencil icon: **Deadline** and **Last safe moment to start**, each as a relative UK time ("16:00" or "Tomorrow 07:30"), plus the viewer's local time underneath only if it differs. THE TRAP, THE STAKES, INTEL as label plus paragraph. Buttons "Accept mission" and "Rebrief".
- **States:** editing a time opens the system time picker titled "UK time". Error "The last safe moment can't be after the deadline." or "Couldn't start the mission: …". Missions saved before stakes and intel existed just skip those blocks.
- **Under 2 seconds:** the codename, then the last safe moment. The deadline matters less than the last safe moment, but today both tiles have equal weight.

### 1.4 Permissions card (on the mission screen) · [05-mission-alerts-off](ui-map/05-mission-alerts-off.png)

- **For:** the one failure that silently kills the product. If notifications are off, nothing fires.
- **Elements:** an `errorContainer` card at the very top of the mission screen. Either "Notifications are off, so Mum can't reach you. Nothing will fire for this mission." with "Turn on notifications", or "Do Not Disturb would silence the final call. Let Mum through." with "Let Mum through". If the system still refuses, a snackbar says "Still off. Open Settings, Apps, Day21, Notifications and switch them on." (the app name in that line needs the rename).
- **Under 2 seconds:** "Mum can't reach you, fix it here." This is a warning, not a telling off, so it shouldn't wear the same red as a failure.

### 1.5 The open mission (`mission_screen.dart`) · [04-mission](ui-map/04-mission.png), [06-mission-past-safe](ui-map/06-mission-past-safe.png)

The screen you live on for up to 24 hours, and the one you open every time a notification is tapped (except the final call).

- **For:** knowing how long you have before you must start, and getting one tap to the handler, done or out.
- **Elements:** app bar "Mum · SILVER KITE". Label "LAST SAFE MOMENT IN" then a **giant countdown** (`displayLarge`, bold, ticks every second: "3h 30m" over an hour, "18m 00s" under). A line "Start by 15:30. Deadline 16:00." Then OBJECTIVE, THE TRAP, THE STAKES, INTEL. A STATUS chip with the rung: "Briefed, all quiet", "Check-in sent", "Nudging", "Final mission call". Then "When can you slot this in?" (or "Slot: 14:00" once picked), the earpiece card (1.10), and three buttons: **Call Mum** (filled), **Mission complete** (tonal, with a check), **Stand down** (outlined).
- **States:**
  - Calm, before the last safe moment: countdown in the default ink.
  - Past the last safe moment: label flips to "DEADLINE IN", countdown turns `colorScheme.error` (a salmon red), line reads "Last safe moment has gone. Deadline 16:00." This is the only "hot" colour shift in the app, and it's the opposite of the tone rule (quieter, not angrier).
  - Expired: "Time's up", "The deadline was 16:00, 5 minutes ago. Mum has stopped chasing. Did it get done?". Call and slot buttons go; Mission complete and Stand down stay.
  - Slot picked: snackbar "Locked in for 14:00. It's in your calendar too." Picking a time after the last safe moment gets "That's after the last safe moment (15:30). Pick something earlier."
  - Offline: nothing changes, because the ladder is local. Only Call Mum needs the network.
- **Under 2 seconds:** the countdown number and the word "start". Everything below the fold is reference.
- **Spotted while mapping (not fixed, app code was out of scope):** the slot button still shows after the last safe moment has passed, when any slot would be refused. The rung chip is small and generic, so where you are on the ladder barely registers.

### 1.6 Mission complete prompt

Tapping Mission complete opens a dialog: "Mission complete?" / "Want to snap a proof photo for the report?" with "No photo" and "Take photo". Then the camera, then the debrief.

### 1.7 Notifications, one per rung (`alerts.dart`, `escalation.dart`)

All local, scheduled at brief time, fire offline and with the app closed. Every one has the same shape:

- **Title:** `Mum · SILVER KITE`
- **Body:** one line from Mum's pool for that rung, with `{objective}`, `{codename}`, `{time}` (last safe moment) and `{stakes}` filled in. No line repeats within a mission.
- **Small icon:** `@mipmap/ic_launcher`, the full colour launcher icon. Android draws small icons as a white silhouette, so today it'll be a white blob. No accent colour is set.

| Rung | When (from `ladder.dart`) | Android channel (seen in system settings) | Behaviour | Tap opens | Example line |
| --- | --- | --- | --- | --- | --- |
| Check-in | 30 min after the brief (or a quarter of the lead), only for missions over an hour with no slot | `Mum: check-ins` | High importance, reminder category, heads-up | Mission screen with the slot picker open | "Mum. Checking in on the op. Where are we, Agent? Done, or not yet?" |
| Slot | At the time they picked | `Mum: your slot` | Same as check-in | Mission screen | "Your slot, Agent. In and out. I'll be here." |
| Nudge | From 4 h before the last safe moment (or the slot), gap halving each time, at most 6, never under 5 min apart | `Mum: nudges` | Same, lines get shorter as heat climbs | Mission screen | "{objective}. {time}." then "One step. Now, Agent." |
| Final call | At the last safe moment, then up to twice more before the deadline (2 to 10 min apart) | `Mum: final mission calls` (`_dnd` suffix if allowed through Do Not Disturb) | Max importance, call category, **full screen intent**, alarm audio, ongoing, not auto cancelled | The call screen | "Agent. Pick up. This is the one." |
| Call back | 3 min after hanging up early (sooner near the deadline) | `Mum: call backs` | Same as final call | The call screen | "Mum again. We weren't quite finished, you and I." |

- **Heat:** every rung has a `heat` number that only goes up, but nothing visual uses it. The only escalation the user perceives is channel importance and shorter lines.
- **Sound:** default system sound until Mum's pre-rendered lines land in `res/raw` (`bundledSounds` is empty). Once they do, each channel plays her voice saying a short sting. That's the most branded thing in the notification and it's audio, not visual.
- **iOS:** no full screen takeover exists. Every rung, the final call included, is a time sensitive banner. The brand can't rely on the takeover being there.
- **Under 2 seconds:** who (Mum), which mission (codename), and that it's for you right now. The codename only works if the user remembers it means "pick up Maya", which is why lines also name the objective.

### 1.8 The incoming final call (lock screen takeover)

- **For:** the moment the product exists for. Your phone rings like a call, through Do Not Disturb if you allowed it, and the screen is taken over.
- **What's actually drawn:** on Android, the full screen intent launches the app, which reads the tap and pushes the call screen. There's no custom "ringing" screen with answer and decline: you land straight in the connected call. In the shade, it's an ongoing call style notification with no Answer or Decline actions.
- **Under 2 seconds:** "Mum is calling, this is the one." Today that's carried by the system ring and an "M" in a circle. This is the biggest gap between what the brand will promise and what the app shows.

### 1.9 The call (`call_screen.dart`) · [07-call-text](ui-map/07-call-text.png)

Also reached from "Call Mum" on the mission screen and from a call back.

- **For:** staying in your ear until it's done. You can't swipe it away; back means hang up.
- **Elements:** background is Mum's colour mixed 75% into black. Caller id label "SECURE LINE" spaced caps. A 44pt circle avatar with "M". "Mum" in `headlineMedium`. "SILVER KITE · 2m 14s" (codename and call duration). A status line. The last 6 transcript lines as bubbles (Mum's left in her colour at half alpha, yours right in white 12%). Two equal buttons at the bottom: **Hang up** (`Colors.red.shade700`, phone down icon) and **It's done** (`Colors.green.shade700`, check). Screen stays awake.
- **Status line, by state:**
  - Text mode: "Connecting", "Mum is talking", "Your turn. Type or tap a reply."
  - Voice mode: "Connecting", "Go ahead, Mum is listening", "Listening to you", "Mum is thinking", "Mum is talking".
  - Mic failed or no permission: "Mic trouble. Type instead." and the text bar appears.
  - Network or Worker failure: "Can't reach HQ. Check your signal and try again." or "Line trouble".
  - Complete: "Mission accomplished", Mum's last line plays out (up to 10 s), then the debrief.
- **Text mode** (no earpiece downloaded): quick reply chips "On my way", "Give me 5", "Driving", then a "Reply" field with a send icon.
- **Voice mode** (earpiece downloaded): no text bar. Your words in progress show as a quoted line above the buttons. Saying a stop word cuts Mum off, silence makes her check in. There's no visual sign of who's speaking beyond the status text.
- **Hang up:** snackbar "Mum will call back in a few minutes. It isn't done yet." and a call back is booked.
- **Under 2 seconds:** it's Mum, it's live, and the two exits: done or not now. What's missing: **the time left**. The call shows how long you've been on the phone, not how long until the deadline, which is the one number that matters during a final call.

### 1.10 The earpiece download (card on the mission screen)

- **For:** getting the on device speech model (Moonshine tiny, about 30 MB) so you can talk back.
- **Elements:** a plain card: "Get the earpiece so you can talk back on calls. Best on Wi-Fi." and "Download (30 MB)". While downloading, a linear progress bar. On failure, "Download failed. Try again." Disappears once ready.
- **Under 2 seconds:** "Optional, makes calls hands free." It's the one setup step, and it sits between the countdown and the Call button.

### 1.11 Stand down · [08-stand-down](ui-map/08-stand-down.png)

- **For:** ending a mission with no shame.
- **Elements:** dialog "Stand down?" / "The handler stops chasing this one. No shame, no score." with "Keep going" (text) and "Stand down" (filled, so the exit is the primary action). Then every alert is cancelled, a snackbar shows one of Mum's stand down lines ("Op closed. We regroup and go again."), and you're back on the brief screen.
- **Under 2 seconds:** "This is fine and it's over." Today the kindest copy in the app is shown for four seconds in a snackbar. It deserves a moment of its own.

### 1.12 Debrief (`debrief_screen.dart`) · [09-debrief](ui-map/09-debrief.png)

- **For:** the reward. The only screen built to feel good.
- **Elements:** label MISSION REPORT, codename huge and bold, "Status: accomplished", OBJECTIVE, TIME TAKEN ("2 hours 14 minutes", or "under a minute") with "Done at 15:12", a card "FROM MUM" with her line in italics in quotes, an optional PROOF photo, and "Brief the next one".
- **Under 2 seconds:** "Done, and she's proud of you." Early finishes get the pilot episode pride lines ("Early. You did it early…").

### 1.13 Snackbars

Everything transient goes through one snackbar: slot locked in, hang up, stand down line, permission still off. Default Material grey. It's carrying a lot of the voice.

## 2. Brand moments, ranked

1. **The incoming final call.** Full screen, through Do Not Disturb, Mum's voice. This is what the product is, what people will film, and what nothing else on their phone does. Needs: a ringing state before connect, a real caller id treatment for Mum, a call style notification with Answer and Decline, and the time left on screen.
2. **The countdown to the last safe moment.** The real hero metaphor is a time, not a level. "Last safe moment" is the idea the app invented: not when it's due, but the last point you can start and still make it. One huge number, ticking, is the product's face on every open.
3. **The codename reveal on the dossier.** Turns "school pickup" into SILVER KITE. The moment the user buys the game. It's also the title of every notification afterwards, so it has to be legible as a word mark.
4. **The notification line.** Small, system styled, and seen most often. The brand here is voice (Mum's lines and her recorded sting), a monochrome glyph and one accent colour. That's all Android allows.
5. **The mission report.** The reward and the shareable thing. Codename, time taken, one line from Mum. Screenshot friendly by design.
6. **Stand down.** The no shame exit. A quiet, kind, final card, not a snackbar.
7. **The brief.** First impression and the most repeated screen after the mission. Should feel like talking to Mum, not filling in a form.

**What wrongly assumes fuel** (the app is for any high stakes task):

- Landing page: the hero dial is a fuel gauge with E and F, the og description says "The villain is a fuel light", the sample readout objective is "Fill the tank", the first "Now showing" mission is "Fill the tank before the light comes on", and the favicon is a gauge.
- App: the brief hint's second example is "Fill the car up before the motorway tomorrow morning". One car example out of two is fine as long as the first stays non car. The quick reply "Driving" assumes a car, though it's also a fair "I can't type" answer.
- Mum's lines, prompts, notification copy and the ladder: nothing fuel specific. Good.

## 3. What the brand system must cover

### Type roles

| Role | Where | Needs |
| --- | --- | --- |
| Countdown | Mission screen, and the call screen once it shows time left | Huge, numeric, **tabular figures** so it doesn't jitter every second, readable at arm's length. Must hold "23h 59m" and "4m 07s" at 390px. |
| Codename | Dossier, mission app bar, call, debrief, every notification title | Two words in caps, display weight, works at 40pt and at 16pt in an app bar. |
| Times | "Start by 15:30", time tiles, slot | Clock numerals, clear at headline size, room for a local time second line. |
| Label | OBJECTIVE, THE TRAP, STATUS, SECURE LINE | Small spaced caps, one accent colour. The app already leans on this heavily. |
| Objective | Dossier, mission, debrief | The task in plain words, the most important sentence. Large, regular weight, not shouty. |
| Body | Trap, stakes, intel, dialogs | Long readable paragraphs, 16 to 17px, never light weight on a phone. |
| Transcript | Call bubbles | Readable while walking or glancing in a car: 17px+, high contrast, regular weight. Handler and agent clearly told apart without relying on colour alone. |
| Handler quote | Debrief, stand down | One line with character, italics or a distinct voice style. |

Notifications use the system font. Nothing in the type system reaches them.

### Colour roles

- **Ground and ink:** background, surface, ink, muted. Black Tie's near black and bone map straight on.
- **One accent:** labels, focus, the primary button, the notification accent colour. Brass works.
- **Handler colour:** each handler gets one (Mum is teal today). It tints the call background, the avatar and the debrief card. The brand must decide whether handler colours stay inside Black Tie or replace the accent on handler surfaces.
- **Rung roles that get quieter, not hotter:** calm (briefed, check-in), active (nudge, slot), final (final call, past the last safe moment), done, stood down. The tone rule says escalation is shorter and quieter, so the final state should be stripped back and focused (less on screen, bigger number, one colour), not red. The current red countdown after the last safe moment and the red Hang up button both break this.
- **Warning, not error:** a role for "Mum can't reach you" that isn't the failure red.
- **Call actions:** Hang up and It's done are stock Material red and green. They need brand versions that still read as decline and accept, and "Hang up" shouldn't feel like the dangerous choice when it just books a call back.

### Components

Handler avatar (beyond a letter in a circle), handler card for the future picker, label, codename lockup, countdown, time tile with edit affordance, rung or status indicator (where you are on the ladder, using heat), primary, secondary and quiet buttons, warning card, earpiece download card with progress, dialog, snackbar, call screen (ringing, connected, voice speaking, voice listening, text mode, failed, accomplished), transcript bubble pair, quick reply chip, reply field, debrief card, proof photo frame, and app icon plus a **monochrome notification glyph**.

### Motion

- The countdown ticking every second (keep it calm: no pulsing, no flashing).
- Codename reveal on the dossier.
- The call: ringing, connecting, and a voice activity sign for who's talking (the landing page's brass waveform is a good fit here).
- Rung change (quietly).
- Mission accomplished into the report.
- Respect reduced motion. The users are often overloaded already.

### Android notification constraints

- Small icon is a single colour silhouette on transparency. Colour comes only from the optional accent colour.
- Title and body are plain text in the system font. Styling is limited to the accent, a large icon (could be Mum's avatar) and a big picture.
- **Sound is fixed per channel when the channel is created.** That's why there's a channel per rung and why voiced channels get a new `_voice` id. Pick the stings before release, because changing them later means new channel ids.
- Channel names and descriptions show up in system settings ("Mum: final mission calls"), so they're brand copy too.
- Full screen intent only takes over the screen when the phone is locked or idle. Unlocked and in use, it shows as a heads up. Android 14+ requires the user to grant full screen intents.
- iOS has no full screen takeover for local notifications. The final call is a time sensitive banner, so the voice sting and the first line carry it there.

## 4. The landing page hero and fonts

**The fuel gauge.** It's a lovely object and the wrong hero. Fuel was Alex's example, not the product. The app never shows a gauge, a level or a car. What it shows is a number counting down to the last safe moment, a codename and an incoming call. A gauge also says "you're running low", which is a state the user is in, when the product is about the one moment you must act. Ironically the gauge already contains the right idea: its label reads LAST SAFE MOMENT 17:45. Keep that and lose the E and F. A dial that's a clock face sweeping to the last safe moment, or simply the incoming call screen on a phone, would show what the app does. The og line "The villain is a fuel light" and the "Fill the tank" samples go with it. While in there: the page links a Discord ("The Discord hears first") but 40 for 40 has no Discord.

**Anton.** Fits codenames and the poster headline: two word caps titles are exactly what it's for, and SILVER KITE in Anton would look right. It's risky for the countdown: it's very condensed and tall, its numerals aren't built for a ticking display (check for tabular figures before using it there), and it gets cramped in an app bar at 16pt. It has one weight, so it can't do the quiet escalation the tone rules want. And it carries the page's rough displacement filter, which is a poster effect with no equivalent in the app. Verdict: a display face for codenames and marketing headlines only, not the app's numerals.

**Jost.** Clean and geometric, fine for labels and body. The page leans on its 300 weight for spaced caps headings and the gauge letters, which is too thin for the app's real jobs: reading a transcript bubble while walking, or the objective in one glance. On a phone use 400 and up, and give the countdown and times a face with proper tabular numerals (or Jost's own figures if they're tabular, worth checking).

**Overall:** Black Tie's palette (near black, bone, one brass line) suits the app better than its current teal, especially the "quieter, not angrier" escalation: brass as the one accent works for calm and focus without ever going red. The brand should start from the call screen and the countdown, not from a dial.
