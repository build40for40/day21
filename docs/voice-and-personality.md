# Day 21: handler personality and voice

Research for the handler characters and how they get a voice. Written Monday 30 November 2026. Everything web-sourced was fetched that day.

**How to read the labels:** `[V]` means verified today against the linked source or by reading the code. `[U]` means unverified: from memory, inferred, or not testable without an ElevenLabs key. `[R]` is a recommendation or creative proposal, not a fact.

## Recommendation

1. **Lead with the spy pack, and give it two handlers.** `[R]` Wren (a dry, calm woman in her late 40s) and Hale (a bright, slightly nervy man in his 30s). Same script slots, different energy. The player is always "Agent", never gendered, never described. That one choice makes it work for men, women and teens without writing separate content.
2. **Fast-follow order:** `[R]` ship AI (Tally), then football gaffer (Bernie), then fantasy quest (Thistle). Fold "sarcastic robot" into the ship AI as a deadpan register. A standalone sarcastic robot aims its jokes at the user, which is the one thing this audience can't have.
3. **What keeps it fun past week one:** `[R]` the handler is on your side, a bit fallible, and funny about the clock and the world, never about you. Lines get shorter as the deadline nears, not angrier. A big line pool, a fresh codename every mission and no line repeated inside a mission deal with repetition.
4. **Audience:** `[R]` family-safe writing for everyone (PG, no violence, no flirting, no swearing), but **today's build is for adults, 16+ at the youngest. No under-13s.** A lower-pressure teen mode is a later feature, with a privacy assessment first.
5. **Voices: use ElevenLabs Infinity voices or Voice Design, not Default voices.** `[V]` ElevenLabs Default voices (George, Alice, Lily and friends) **expire on 31 December 2026**, one month from today. Infinity voices are their named replacements, have an infinite notice period and published voice IDs. Candidate IDs for every handler are in section 4. `[U]` None have been auditioned, because listing or playing library voices needs a key.
6. **Architecture: hybrid.** `[R]` Pre-render a fixed pool of lines per handler at build time and bundle them (notification sounds, the ring, the call greeting, the debrief). For the live call, keep the Sous pipeline exactly as it is and swap one class: a `TextToSpeech` that asks the Worker for audio, with the Worker calling ElevenLabs Flash v2.5 and the key held as a Worker secret. On any error it falls back to the on-device voice. No websockets, no ElevenLabs agents product today.
7. **Cost:** `[V]` prices, `[R]` estimates. Pre-rendering all five handlers is a one-off of roughly $2 to $6. A typical live call costs about 6 cents of speech because we pay per character spoken, so a silent open line is free. ElevenLabs' own agents product bills $0.08 per connected minute, which punishes exactly the "stays on until it's done" design. A Starter plan ($6 a month) covers today.
8. **One thing in the plan sails too close:** `[R]` the definition notes mention "if you choose to accept it" and a self-destructing message. That is Mission: Impossible phrasing. Drop both.

## 1. Shape: which mode leads

### The call

| Order | Pack | Handler | Why here |
| --- | --- | --- | --- |
| Lead, today | Spy | Wren and Hale | It is where the idea came from, "mission", "handler", "dossier" and "stand down" are already the product's vocabulary, and the genre belongs to nobody |
| Fast-follow 1 | Ship AI | Tally | Biggest tonal contrast for the least writing. Covers both "sci-fi mode" and "robot mode" |
| Fast-follow 2 | Football | Bernie the gaffer | Very UK, great on stream, and football already has a clock that escalates: kick-off, second half, stoppage time |
| Fast-follow 3 | Fantasy quest | Thistle | The gentlest register. The natural base for a future teen mode |

Other modes worth a look later `[R]`: a nature documentary narrator (the user is the rare creature who finally does the thing), a 1930s radio serial announcer, a heist crew planner. All three are genre, not IP. Skip a drill sergeant: shouting at people is the opposite of the brief.

### What the precedents teach

- **Zombies, Run!** The writer chose the format because "an operator back at base talking to runners in the field" makes audio storytelling much easier `[V, via search summary of interviews]`. The operator, Sam, is an energetic, uncertain, geeky young man who does his best and stumbles sometimes, and fans fell for him far harder than the writer expected `[V, same sources]`. The player is "Runner Five", spoken to directly and never characterised `[V]`. Lessons `[R]`: the voice in your ear is a friend who needs you, not a boss. Fallibility is charm, which matches our "the handler's intel can be out of date" idea. Never describe the player, so everyone can be the hero. The stakes live in the fiction, so failing costs story, not self-worth.
- **Waze voice packs.** Same directions, different voice. `[U]` The team's own notes say a celebrity voice being pulled was a reason to stop using the app. Lessons `[R]`: packs can share one script skeleton, and a voice disappearing is a product risk. That is why section 4 cares so much about notice periods.
- **CARROT.** Its personality is a dial, from Professional through Friendly and Snarky up to Overkill, and Professional removes the snark entirely `[V, reviews]`. The developer built the character to bring people back `[V]`. Lesson `[R]`: make intensity a setting (Gentle, Standard, Full thriller) and make the cheek opt-in.
- **Duolingo.** The guilt-trip notifications get opens, and also get compared to texts from a toxic ex, with a widely repeated story of a child being sent a "quitter" line `[V, press coverage; no rigorous study found]`. Lesson `[R]`: guilt aimed at the person works until it sours. Our handler never mentions a past miss, never counts failures, never says "again".
- **Finch and Habitica.** Finch never punishes a missed day, the bird just waits. Habitica damages your character when you miss `[V, app reviews, some from competitors]`. Lesson `[R]`: for ADHD, punishment is the thing that makes people delete the app. "Stand down" with no penalty is the right call and should stay sacred.
- **GLaDOS and the hostile AI tradition.** `[U]` Loved because the writing is specific and short, with running gags. The hostility is the wrong model for a helper, but the craft carries over: specific beats generic, and a callback beats a new joke.
- **Mission control tropes.** `[U]` Calm voice, checklists, "go or no go", counting down. Calm under pressure reads as competence. The closer the deadline, the calmer and shorter the handler gets.

### Rules for a handler that stays fun `[R]`

1. **On your side, always.** The enemy is the clock, the shiny distraction and the trap. Never the user.
2. **Escalate by compression, not volume.** Check-ins are chatty. Nudges are two sentences. The final call opens with one instruction and one question.
3. **Name the distraction kindly.** "Something shinier has turned up, hasn't it? It'll keep." It describes what actually happens without blame.
4. **Fallible and a bit silly.** The handler has a biscuit, a kettle, a bad pencil. When its intel is stale it says so and makes it part of the story.
5. **Variety is budgeted, not hoped for.** At least 8 pre-rendered lines per rung per handler, no repeat within a mission, a new codename every mission, and the live call is improvised inside a persona prompt.
6. **A callback on the debrief.** One line that refers to something from this mission. That is the shareable moment.
7. **No streaks, no scores, no "you forgot".** Already decided. Keep it.

`[U]` The ADHD framing used here (interest, novelty and urgency drive attention more than importance does) is common clinical opinion, not something checked against research today.

## 2. Audience fit

**Recommendation `[R]`: a small cast, one register.**

- **Two handlers in the lead pack**, one woman and one man, with different energy (calm and dry, bright and keen). People pick the voice they want in their ear. That choice matters more than the genre for a lot of users.
- **The player is never gendered.** "Agent", "Captain", "Skip", "Traveller". No "sir", no "ma'am", no "mate", no "love".
- **Family-safe for every pack:** no weapons, death, enemies getting hurt, romance, flirting, swearing or alcohol. The spy pack is offices, files and biscuits, not guns. This costs nothing in funniness and means a teenager watching the stream, or a parent using it near kids, is fine.
- **A tone dial**, defaulting to Standard. Gentle removes the cheek and the call-back on hang-up.

### Children and teens

Under-13 use is a bad idea for today's build. Reasons:

- `[V]` ElevenLabs' terms (last updated 9 October 2026) say people under 18 may not use its services. `[U]` Our reading is that this binds the account holder, not someone who hears audio our Worker generated, but nobody qualified has confirmed that.
- `[V]` ElevenLabs' use policy forbids submitting recordings of anyone under 18 to create a voice model, and child-like voices can't be added to the Voice Library. So no kid-sounding handlers, cloned or shared.
- `[V]` Anthropic's guidance for products minors can use (dated 16 March 2026) expects age checks, extra safeguards, AI disclosure and compliance with rules such as COPPA.
- `[U]` The UK Children's Code applies to services likely to be accessed by under-18s and expects a privacy assessment, high-privacy defaults and no nudge techniques that push children against their interests. A product whose whole mechanic is escalating time pressure and a call that rings back needs that assessment before it is aimed at children. COPPA adds parental consent for under-13s in the US. Neither was re-read today. The Day 11 repo cites both.
- `[R]` Pressure level. The ladder is tuned for adults whose normal reminders fail. For a child the same ladder is a stress machine.
- `[R]` There is no sign-in and no parent in the loop, so there is no way to get consent or set limits.

`[V]` One thing already in our favour: Sous does speech recognition on the phone, so no voice audio leaves the device. Only text goes to the Worker.

**What a later teen mode needs `[R]`:** a parent or the teen sets the mission, the Gentle dial is the ceiling, no ring-back after hanging up, a shorter final window, the Thistle or Tally pack by default, a visible "this is an AI" label on the call screen, and a privacy assessment done first.

## 3. The cast

All names, ships and lines below are original proposals `[R]`. Slots in braces are filled by the app or by Claude. Lines are written to be spoken, so no dashes and no brackets.

### Spy pack: "The Night Desk"

A small, slightly underfunded office that runs exactly one agent: you.

#### Wren

- **Persona:** the calmest person in the building, who has seen every excuse and likes you anyway.
- **Voice:** woman, late 40s, southern English, low pitch, unhurried pace, warm with a dry edge, close to the mic.
- **Check-in**
  - "Morning, Agent. Operation {codename} is live. When can you slot it in? Give me a time and I'll hold you to it nicely."
  - "Wren here. Nothing's on fire. I'd just like {objective} in the diary before the day gets ideas."
- **Nudge**
  - "Agent, your slot's come and gone. No drama. The window's still open, it's just getting narrower."
  - "Quick word. Something shinier has turned up, hasn't it? It'll keep. {objective} won't."
- **Final call**
  - "Right, this is the bit where I ring you. {minutes} minutes to the last safe moment. I'm staying on the line. What's the first step?"
  - "Agent, it's Wren. Shoes on, keys in hand, and talk to me when you're moving."
- **Debrief:** "Operation {codename}, closed with {margin} to spare. Tidy work, Agent. I'm putting the kettle on."
- **Stand down:** "Stood down. No report to file, no questions asked. I'm here when the next one comes in."

#### Hale

- **Persona:** your biggest fan, new enough to still find all this exciting, honest when he's not sure.
- **Voice:** man, early 30s, London, mid to high pitch, quick pace that slows right down on the final call, bright and a little breathless.
- **Check-in**
  - "Agent! Hale on comms. Operation {codename} just landed on my desk and honestly it looks doable. When are we doing it?"
  - "Me again. I've got the file, a biscuit and a good feeling. Pick a time for {objective} and I'll watch the clock so you don't have to."
- **Nudge**
  - "So the slot we picked has sort of wandered off. Not a problem. New slot? I've got {time_left} to play with."
  - "Small update from the desk. The clock is doing that thing where it keeps going. {objective}. Ten minutes of your day. Go on."
- **Final call**
  - "Okay, this is me actually calling. {minutes} minutes to the last safe moment and I'm not hanging up until it's done. Where are you right now?"
  - "Agent, it's Hale. We're in the final window. Tell me the first thing you're doing and I'll count you in."
- **Debrief:** "Operation {codename}, done! I never doubted you. I doubted the clock a bit. Brilliant work."
- **Stand down:** "Standing down, copy that. Honestly a good call. The file goes back in the drawer and nobody's cross."

### Ship AI pack: "The Kettle's On"

You are the captain of a small courier ship. Tally is the ship.

#### Tally

- **Persona:** a deadpan ship's mind that is very literal, quietly fond of its captain and proud of its pencil.
- **Voice:** gender-neutral, ageless adult, neutral English, mid pitch, very even pace, clean and precise with almost no rise and fall, a hint of a smile it would deny.
- **Check-in**
  - "Good morning, Captain. One item on the flight plan today: {objective}. When would you like to do it? I'll pencil it in. I have a very good pencil."
  - "Captain, a routine note from your ship. {objective} is still showing as not done. No alarm. I've merely raised an eyebrow, and I don't have eyebrows."
- **Nudge**
  - "Captain, the time you chose has passed. I have updated the plan and judged nobody. {time_left} remain."
  - "I notice you've found something more interesting. It does look interesting. It will also still exist in fifteen minutes. {objective} first?"
- **Final call**
  - "Captain, I'm opening a channel and keeping it open. {minutes} minutes to the last safe moment. Tell me when you're on your feet."
  - "This is Tally. Final window. I'll be brief. Stand up, {first_step}, and I'll handle the countdown."
- **Debrief:** "Flight plan complete. {objective}, done with {margin} in hand. Logged as a good day, Captain."
- **Stand down:** "Launch scrubbed, Captain. Scrubbing a launch is a decision, and a sensible one. Systems back to idle."

### Football pack: "Matchday"

One fixture a day. You're the captain. Bernie's on the touchline.

#### Bernie

- **Persona:** a gaffer who has never once blamed a player in public and isn't starting with you.
- **Voice:** woman, mid 50s, northern English, low and slightly gravelly, brisk pace, big warmth, sounds like she's outdoors and smiling.
- **Check-in**
  - "Morning, Skip. One fixture today: {objective}. What time's kick-off? You pick, I'll put it on the board."
  - "It's Bernie. Team talk's short. One job, {objective}, and you've got all day to play it. When do you fancy it?"
- **Nudge**
  - "Skip, kick-off's been and gone and you're still in the tunnel. Happens to the best. Out you come."
  - "We're into the second half now. Still nil nil, still all to play for. {objective}. One clean pass and it's done."
- **Final call**
  - "Stoppage time, Skip. {minutes} on the clock and I'm on the touchline with you till the whistle. Boots on. Talk to me."
  - "Right, I'm ringing because this is the big moment and you're my best player. What's your first touch?"
- **Debrief:** "Full time! {objective}, in the back of the net with {margin} to spare. Never in doubt. Oranges all round."
- **Stand down:** "Match postponed. No points dropped, no fine, no headlines. We go again when you're ready."

### Fantasy pack: "The Quest Board"

A village noticeboard with one quest on it. Thistle runs the board.

#### Thistle

- **Persona:** a twinkly hedge-witch who loses her own spectacles daily and thinks you're the best adventurer the village has.
- **Voice:** woman, 60s, West Country English, mid pitch, gentle unhurried pace, soft and crackly round the edges, conspiratorial.
- **Check-in**
  - "Good morrow, Traveller. A small quest has blown in under the door: {objective}. When shall we set out? Name the hour."
  - "Thistle here, dear. The quest is still pinned to the board. No dragons on it, I checked twice. When do you fancy it?"
- **Nudge**
  - "The hour we named has slipped past, as hours do. No matter. The road's still there. Shall we pick another?"
  - "Something sparkly caught your eye, didn't it? Happens to magpies and to the best adventurers. The sparkly thing will wait. {objective} first."
- **Final call**
  - "Traveller, I've lit the lantern and I'm walking with you now. {minutes} minutes till the gate shuts. Cloak on. What's the first step?"
  - "It's Thistle. This is the last stretch and I'm not leaving your side. Tell me when you're on your feet."
- **Debrief:** "Quest complete! {objective}, done before the gate closed. I'm writing it in the big book, in the good ink."
- **Stand down:** "Quest set down. A wise traveller knows when to rest the pack. The board will have another tomorrow."

### Things that sail close `[R]`

| Item | Risk | What to do |
| --- | --- | --- |
| "If you choose to accept it", self-destructing messages (both in the definition notes) | Mission: Impossible signature phrasing | Drop them. "Operation {codename} is live" does the job |
| The word "Control" as a handler name or title | The head of the service in le Carré's novels | Avoid as a name. Fine as an ordinary verb |
| Hale's keen, fallible operator energy | Same archetype as Sam in Zombies, Run! | Keep him at a desk in an office, never a radio operator at a settlement, never "raise the gates" |
| The ship name "The Kettle's On" | Wry ship names are a hallmark of Iain M. Banks's Culture books | Style only, not a copy. Fine. Don't reuse any actual Culture ship name |
| Tally quoting odds or percentages, or having a "humour setting" | Reads as the robots from Star Wars and Interstellar | Keep numbers to times only |
| Tally refusing an order in a soft voice | HAL | Tally never refuses. It has no control over anything |
| Bernie being relentlessly upbeat | Ted Lasso | She's British, dry and tactical. No "believe" |
| "Squeaky bum time" | Strongly tied to one real manager | Left out on purpose |
| Thistle saying "Hey, listen" | The fairy companion in Zelda | Never open a nudge that way |
| Wizard lines about being late or not passing | Tolkien | Thistle is a hedge-witch, not a wizard, and never says either |
| A ticking digital clock sound, a split screen, "the following takes place" | The show 24 | No clock sound effects in the audio set |
| Any voice prompt that names a real actor or character | Soundalike, plus ElevenLabs policy | Describe the voice. Never name a person |

Names were not checked against trade mark registers `[U]`.

## 4. ElevenLabs, checked against current docs

### Ways to get a voice

| Option | What it is | Plan needed | Can it be pulled? | Notes |
| --- | --- | --- | --- | --- |
| Default voices | The old premade set (George, Alice, Lily, Daniel and so on) | `[V]` Only on accounts created before March 2026 | `[V]` **Yes, all of them, on 31 December 2026** | Do not build on these |
| Infinity voices | ElevenLabs' own voices built from licensed recordings, marked with an ∞ in the Voice Library | `[U]` Paid, since `[V]` Voice Library voices can't be used through the API on Free | `[V]` Infinite notice period, "will remain available" | The stable choice. Published replacement table with IDs |
| Voice Library (community) | Professional clones shared by their owners | `[V]` Paid plan for API use | `[V]` Yes. The owner sets a notice period from none up to 2 years. With none, you lose access immediately. With one, you keep access for that long if you had used or saved the voice | Check `notice_period` before choosing. `[V]` `disable_at_unix` on Get Voice shows a countdown once an owner pulls out |
| Voice Design | A new voice generated from a text description | `[U]` Works on Free in the app, but Free is non-commercial | `[U]` It sits in your own voice slots, so nobody else can pull it | `[V]` Three previews per prompt, charged once for the preview text. `[V]` Slots: Free 3, Starter 10, Creator 30. `[V]` ElevenLabs says quality varies and professional clones are more consistent |
| Instant Voice Clone | A clone from short samples, as little as 10 seconds | `[V]` "Available on most plans" | Yours | `[V]` Can't be shared to the library |
| Professional Voice Clone | A high-fidelity clone from 10 minutes or more of audio | `[V]` Creator ($22) or above | Yours | `[V]` A voice captcha checks the samples are your own voice |

**Rights and rules**

- `[V]` Free plan is non-commercial only. Paid plans allow commercial use, and you keep the rights to your output and may use it outside the service. Terms last updated 9 October 2026.
- `[V]` Cloning a living person needs their "explicit and informed consent or other valid authorization". Using "a person's voice or likeness without authorization" and infringing IP or publicity rights are prohibited. The policy does not mention fictional characters by name, but a soundalike of a famous character is an actor's voice plus someone's IP, so it is covered twice over.
- `[V]` You must disclose that people are talking to AI where the law requires it or where not saying so would materially mislead them. You may not strip ElevenLabs' watermarks or provenance signals.
- `[R]` A real person from the team could record a handler and clone their own voice with consent. That is allowed, it is a nice story for the stream, and it is not needed today.

### Candidate voices per handler

`[V]` Every voice ID below is copied from ElevenLabs' own "What are Default voices?" replacement table, read on 30 November 2026, except Harriet, which comes from the Day 11 repo. `[U]` **None were auditioned.** Gender and accent are inferred from the voice's name and from the Default voice it replaces (recalled from memory), and ElevenLabs says replacements are not one-to-one. Listen before committing.

| Handler | Candidate | voice_id | Why |
| --- | --- | --- | --- |
| Wren | Alicia, "Polished Global Anchor" | `BFd5oBc2DDna33pSi4Gf` | Infinity. Replaces Alice, the British woman in the old set. Composed and clear |
| Wren | Florence, "Atmospheric Storyteller" | `22N9cF8z0o7y23njdyaY` | Infinity. Replaces Lily, the other British woman. Likely warmer and lower-key |
| Wren | Harriet, "Mature British Actress" | `aAsWcN5jdLdiYG7Hq0YL` | Community professional voice the Day 11 prototype already uses with Flash v2.5. Notice period not checked |
| Hale | Finley, "Articulate Anchor" | `fnYMz3F5gMEDGMWcH1ex` | Infinity. Replaces Daniel, the British man. Clear and energetic |
| Hale | Eldrin, "Crisp British Baritone" | `6WwXjDDEMyNmFG95zycZ` | Infinity. British by name. Probably too deep for Hale, a good spare if the male handler should be the calm one |
| Hale | Lawrence, "Bright and Informative" | `ktkP7Nsj67dw2zcplQYt` | Infinity. Right energy. Accent probably American |
| Tally | Elowen, "Upbeat Modern Narrator" | `dvbL7qkNGZY1IqPGZAjM` | Infinity. Replaces River, the gender-neutral voice in the old set |
| Tally | Elara, "Crisp Pro Narrator" | `WQP7cQUF5aAS6Axh5yaa` | Infinity. Crisp and precise suits a ship |
| Tally | Voice Design | prompt below | Most likely the best fit, since nothing in the table is deadpan |
| Bernie | Voice Design | prompt below | No northern English woman in the Infinity table |
| Bernie | Wyatt, "Seasoned Mentor" | `FrS6cKLB1wg4WYgPa9GW` | Infinity. Use if the gaffer becomes an older man. Accent probably American |
| Bernie | Baxter, "Dry Calm Aussie" | `jSuBIjxMKhqIfb0wCK1F` | Infinity. An Australian coach is a fair alternative reading |
| Thistle | Voice Design | prompt below | No West Country voice in the table |
| Thistle | Florence, "Atmospheric Storyteller" | `22N9cF8z0o7y23njdyaY` | Infinity. Storyteller register. Only if Wren takes Alicia |
| Thistle | Callum, "Husky Trickster" | `fs2OqxduwXgp9foh2xjK` | Infinity. Use if Thistle becomes a mischievous male familiar |

**Finding more, once there is a key.** `[V]` `GET /v1/shared-voices` returned 401 "You must be logged in to use filters" without a key today, so the search below could not be run.

```sh
# Stable British women for Wren, most used first. Needs ELEVENLABS_API_KEY in the environment.
curl -s "https://api.elevenlabs.io/v1/shared-voices?language=en&accent=british&gender=female&age=middle_aged&min_notice_period_days=730&include_live_moderated=false&sort=usage_character_count_1y&page_size=20" \
  -H "xi-api-key: $ELEVENLABS_API_KEY" \
  | jq '.voices[] | {name, voice_id, public_owner_id, notice_period, free_users_allowed, category, descriptive, preview_url}'

# Check one voice before relying on it. A non-null disable_at_unix means it is being withdrawn.
curl -s "https://api.elevenlabs.io/v1/voices/<voice_id>" -H "xi-api-key: $ELEVENLABS_API_KEY" | jq '{name, category, disable_at_unix}'

# Save a library voice to the account.
curl -s -X POST "https://api.elevenlabs.io/v1/voices/add/<public_owner_id>/<voice_id>" \
  -H "xi-api-key: $ELEVENLABS_API_KEY" -H "Content-Type: application/json" -d '{"new_name":"Wren"}'
```

`[V]` Parameters that exist: `gender`, `age`, `accent`, `language`, `search`, `use_cases`, `descriptives`, `category` (`professional`, `famous`, `high_quality`), `featured`, `min_notice_period_days`, `include_live_moderated`, `sort`. `[U]` The exact accepted values for `age`, `accent` and `use_cases` were not confirmed. If a filter returns nothing, use `search=` with words such as "british calm dry", "british young energetic", "androgynous calm", "northern english warm", "west country".

`[V]` Avoid voices with Live Moderation on for the call: ElevenLabs says it can add latency. `[R]` Never pick from `category=famous`.

### Voice Design prompts (the fallback, ready to paste)

`[V]` These follow ElevenLabs' recommended format, stay inside the 20 to 1000 character limit, avoid the word "accent" for intonation and avoid effect words such as echo or phone. Use `POST /v1/text-to-voice/design` with `voice_description`, pick one of the three previews, then `POST /v1/text-to-voice` with `voice_name` and the `generated_voice_id`.

**Wren**

```
Native English, southern British English. Female, 45 to 50. Studio quality.
Persona: unflappable intelligence desk officer. Emotion: calm, dry, quietly warm.
Low-pitched, smooth and slightly husky timbre, close and intimate. Unhurried, measured delivery with crisp consonants and a faint smile in the voice, as if nothing has ever surprised her.
```

**Hale**

```
Native English, London British English. Male, 28 to 33. Studio quality.
Persona: keen junior operations officer. Emotion: bright, eager, sincere.
Light, clear mid-to-high timbre with lots of energy. Quick, friendly delivery that occasionally trips over its own enthusiasm, then steadies. Sounds like he is rooting for you.
```

**Tally**

```
Native English, neutral British English. Gender neutral, soft and mid-pitched, adult of no particular age. Studio quality.
Persona: deadpan ship's computer. Emotion: composed, precise, faintly amused.
Clean, smooth timbre with very little pitch movement. Perfectly even pacing, every word placed carefully, with a barely audible warmth underneath. Never hurried, never robotic.
```

**Bernie**

```
Native English, northern British English from Yorkshire. Female, 52 to 58. Good quality.
Persona: veteran football manager. Emotion: warm, brisk, encouraging.
Low, slightly gravelly timbre with a big chest voice. Brisk, punchy delivery with a grin in it, like a team talk given outdoors by someone who believes in you.
```

**Thistle**

```
Native English, West Country British English from Somerset. Female, 62 to 70. Good quality.
Persona: kindly village hedge-witch. Emotion: twinkly, gentle, conspiratorial.
Soft, mellow timbre with a light crackle of age. Gentle, unhurried, sing-song delivery, leaning in as if sharing a secret, always on the edge of a chuckle.
```

### Models

| Job | Model | Why |
| --- | --- | --- |
| Live call | `eleven_flash_v2_5` | `[V]` About 100 ms median model latency in the docs (the pricing page says about 75 ms), $0.04 per 1,000 characters, works on the plain HTTP streaming endpoint, 40,000 character limit. `[V]` The Day 11 Worker already calls it this way |
| Pre-rendered lines | `eleven_v4` | `[V]` "Most emotive" model, $0.08 per 1,000 characters, audio tags such as `[whispers]`, `[sighs]`, `[laughs]`, `[excited]`, `[sarcastic]`. `[V]` The docs say it is available through the Text to Dialogue API (`POST /v1/text-to-dialogue`). `[U]` Whether `/v1/text-to-speech` also accepts it was not confirmed |
| Pre-render fallback | `eleven_v3` or `eleven_multilingual_v2` | `[V]` Both $0.08 per 1,000 characters. v3 works on the Text to Speech API with a 5,000 character limit. Multilingual v2 is the most stable |
| Later upgrade for the call | `eleven_v4_turbo` | `[V]` About 100 ms, $0.04 per 1,000, audio tags, but only through the Text to Dialogue websocket, one registered voice per connection, and a fixed 20 second inactivity timeout unless you send keep-alives. More plumbing than a one-day build wants |

Other facts worth knowing:

- `[V]` `eleven_turbo_v2_5` and `eleven_turbo_v2` are deprecated in favour of the Flash models.
- `[V]` Flash v2.5 does not normalise numbers by default. Either have Claude write times out in words or pass `apply_text_normalization: "on"`. Sous already has a `speakable` step for this.
- `[V]` Output formats include `pcm_16000`, `pcm_22050`, `pcm_24000` and several mp3 and opus rates. `pcm_44100` needs Pro. `[U]` The PCM is assumed to be 16-bit signed little-endian mono.
- `[V]` Audio tags are a v3 and v4 feature. `[U]` Flash is assumed to read them out or ignore them, so strip square brackets from live text.
- `[U]` The same voice ID will sound a little different on v4 and on Flash. If the jump between the pre-rendered greeting and the live call is jarring, pre-render with Flash as well. It halves the cost too.

### ElevenLabs agents versus Claude plus streaming speech

**Recommendation `[R]`: Claude text plus streaming speech. Not the agents product.**

- `[V]` The agent pipeline ("Speech Engine") costs $0.08 per connected minute, with LLM usage on top for the Realtime models. Our call is designed to stay open, mostly silent, until the job is done. A 30 minute open line is $2.40 on agents and a few cents on per-character billing.
- `[V]` The agent SDK list has Kotlin, Swift, React Native, JavaScript, React, Python and Unity. There is no Flutter SDK in the docs index.
- `[R]` It would replace the whole Sous voice loop (on-device speech recognition, echo cancellation, barge-in), which already works, with a new transport on build day.
- `[R]` Keeping Claude in our Worker means every sentence can be checked before it is spoken. That is the same reasoning the Day 11 architecture doc used.

### Cost and architecture

**(a) Pre-rendered only.** Every handler line is an audio file. Zero running cost, works offline and with the app closed, perfectly on-brand, and it kills the live call, which is the product's best idea. Not enough alone.

**(b) Live streaming only.** Everything spoken goes through the Worker. Flexible, but notifications can't speak with the app closed, the ring and greeting wait on the network, and every line costs money.

**(c) Hybrid. Recommended `[R]`.**

- **Bundled audio** for the three ladder rungs, the incoming-call ring, the call greeting, the debrief and Stand down. `[V]` Android notifications can play a custom sound from `res/raw`, and `[V]` the sound belongs to the notification channel and is fixed when the channel is first created. So create one channel per handler per rung (three per handler), each with one short spoken sting such as "Agent, it's Wren." The varied line goes in the notification text and plays in full when the app opens. Use new channel IDs when the handler changes.
- **Live speech** only inside the call, sentence by sentence, through the Worker.
- **On-device voice** as the fallback whenever the Worker or ElevenLabs is slow, down, over budget or offline.

**Estimates.** `[V]` prices, `[R]` assumptions.

| Item | Assumption | Cost |
| --- | --- | --- |
| Pre-render one handler | 45 lines at about 110 characters, about 5,000 characters, on v4 | About $0.40 |
| Pre-render all five, three takes each | 75,000 characters | About $6, once |
| Typical call | 10 minutes, 12 handler turns of about 120 characters, greeting pre-rendered | 1,440 characters, about $0.06 |
| Chatty worst case | 30 minutes, 40 turns of 150 characters | 6,000 characters, about $0.24 |
| Per mission, typical | Half of missions end before the call | About $0.03 |
| 100 users for a month | One mission a day each, 3,000 missions | About $90 typical, about $720 if every mission were a worst-case call |
| Same on ElevenLabs agents | 1,500 calls of 10 connected minutes | About $120 plus LLM, and about $3,600 if lines stay open 30 minutes |

- `[V]` Starter is $6 a month (a $1 first month offer was showing today) with 75,000 characters on the expensive models or 150,000 on Flash-class. That is every pre-render plus roughly 100 typical calls. Plenty for a demo day.
- `[V]` Free gives 10,000 or 20,000 characters, non-commercial, and no library voices through the API. Not suitable.
- `[U]` Claude's cost per turn is extra and was not estimated here.
- `[R]` Guardrails in the Worker: a hard cap of 300 characters per speech request, a daily character budget per install, the existing per-IP rate limit, and a voice ID chosen by the Worker from the handler name so a client can never ask for an arbitrary voice.
- `[V]` Cloudflare AI Gateway lists ElevenLabs as a provider (it appears in the generated Worker types in the mobile template). `[U]` It could add caching and spend limits later. Not needed today.

**Android notes for whoever builds the ladder.** `[V]` Full-screen call notifications need the `USE_FULL_SCREEN_INTENT` permission and `showWhenLocked` plus `turnScreenOn` on the activity. Exact timing needs `SCHEDULE_EXACT_ALARM` or `USE_EXACT_ALARM`. Some phone makers kill scheduled notifications in the background. `[U]` Android 14 only grants full-screen intents by default to calling and alarm apps, so expect to send the user to a settings screen.

## 5. How it slots into the code

### How Sous speaks today `[V]`

Paths are relative to the kit folder.

- `day05-sous/apps/mobile/lib/voice/text_to_speech.dart` defines a three-method interface: `init()`, `synthesize(String text)` returning an `AudioChunk`, and `dispose()`.
- `AudioChunk` (in `voice/audio_io.dart`) is mono `Float32List` samples plus a sample rate.
- `voice/local/platform_text_to_speech.dart` is the default engine. It uses `flutter_tts` (Google's voice on Android, Apple's on iOS), renders each sentence to a WAV file, decodes it and returns the samples. It prefers an `en-GB` voice. There is one voice, chosen by the phone. Nothing can make four distinct characters.
- `voice/local/sherpa_text_to_speech.dart` is an optional on-device neural voice, currently silent because of a dependency issue noted in `voice/voice.dart`.
- `voice/voice_loop.dart` splits Claude's streamed reply into sentences, calls `synthesize` for each in order, queues the results and plays them through `AudioIO`. It handles barge-in by bumping a generation counter and stopping playback. It knows nothing about which engine it has.
- `voice/voice.dart` is "the one place engines are chosen". `enum VoiceEngine { local }` carries a comment that a cloud engine plugs in here without touching `VoiceLoop`.
- `voice/local/platform_audio_io.dart` plays each chunk by writing a small WAV and handing it to `audioplayers`, in a play-and-record session with echo cancellation.
- Speech recognition and the wake word run on the phone through sherpa-onnx. No audio goes to the Worker.
- `api/brain_client.dart` posts a turn to `/sessions/{id}/turns` with `Accept: text/event-stream` and yields typed events. `cooking/cooking_session.dart` turns those into state and a `replyText` stream the voice loop listens to.
- The Worker (`day05-sous/workers/brain/src/index.ts`) streams Claude's text only. Its secrets are `ANTHROPIC_API_KEY` and `WORKOS_API_KEY`. No speech is made server-side.
- `templates/mobile-app` has none of this. It is a hello-world app and a Worker with one `/greeting` route and `ANTHROPIC_API_KEY` in its example vars. The voice layer has to be copied from Sous.

### The smallest change `[R]`

1. **Worker: one new route.** `POST /day21/api/v1/speech` with `{ "handler": "wren", "text": "..." }`. It looks up the voice ID from the handler name, checks the length and the daily budget, then calls `https://api.elevenlabs.io/v1/text-to-speech/{voice_id}/stream?output_format=pcm_24000` with `model_id: "eleven_flash_v2_5"` and the `xi-api-key` header from `env.ELEVENLABS_API_KEY`, and pipes the body straight back. `day11-glisten/prototype/worker/src/session.ts` has this exact call to copy. With no key set, return 503 so the app falls back.
2. **App: one new engine.** `voice/cloud/worker_text_to_speech.dart`, a class that implements `TextToSpeech`. `synthesize` posts the sentence to the route above, reads the bytes, converts 16-bit PCM to floats and returns `AudioChunk(samples, 24000)`. That rate matches the existing chime.
3. **App: one fallback wrapper.** `voice/fallback_text_to_speech.dart`, also a `TextToSpeech`, holding the cloud engine and `PlatformTextToSpeech`. It tries the cloud engine with a short timeout (about 2.5 seconds) and uses the platform voice on any error. After a few failures in a row it stops trying for the rest of the call.
4. **App: wire it in.** Add a `cloud` value to `VoiceEngine` (or a new `SpeechVoice`) in `voice/voice.dart` and build the wrapper in `Voice.fromConfig`. `VoiceLoop` does not change.
5. **Pre-rendered lines.** A small script reads each pack's lines, calls ElevenLabs once per line and writes mp3 files to the app's assets and to `android/app/src/main/res/raw/` for the notification stings. Run it by hand with the key in the environment and commit the audio, not the key. The call greeting plays from assets through the same `AudioIO`, so the handler speaks the instant the call is answered while the first live turn is being fetched.

Each new file gets a test beside it, the way Sous does it (`voice/cloud/worker_text_to_speech_test.dart`, with the HTTP client faked).

Why per-sentence HTTP is enough: `VoiceLoop` already synthesises one sentence at a time and queues the audio, so each request is short and the first sentence starts playing while the second is rendering. `[U]` Expect a few hundred milliseconds per sentence end to end. Not measured.

### ElevenLabs elsewhere in the kit `[V]`

- **Used in:** `day11-glisten` only. `prototype/server.ts` and `prototype/worker/src/session.ts` call the streaming endpoint with Flash v2.5 and `pcm_24000`. `docs/architecture.md` and `docs/agent-prompt-and-harness.md` record the voice choice (Harriet) and the same "text from the model, check it, then speak it" design recommended here.
- **Key variable name:** `ELEVENLABS_API_KEY`. It appears in `day11-glisten/.env.example` and `day11-glisten/prototype/worker/.dev.vars.example`, both with empty values. The Day 11 prototype README says it is set as a Worker secret.
- **No real key file found.** None of the non-example `.env` or `.dev.vars` files in the kit contains a variable with ELEVEN, TTS, VOICE or SPEECH in its name. Only variable names were read, never values. `[U]` Whether a key exists as a Cloudflare secret or in someone's password manager could not be checked.
- **Not used in:** `day05-sous` or `templates/mobile-app`. The only hit in the template is the AI Gateway provider list in generated types.

## 6. IP and safety guardrails

### Original characters

**Do**

- Use genre furniture nobody owns: desks, files, codenames, flight plans, fixtures, quest boards.
- Give each handler their own small world and running gags (the biscuit, the pencil, the oranges, the good ink).
- Describe voices by age, pitch, pace and texture.
- Keep one written character sheet per handler so new lines stay in voice.

**Don't**

- Don't use a name, catchphrase, sound effect or visual from an existing franchise, including as a joke or "tribute". The table in section 3 lists the nearest traps.
- Don't prompt Voice Design, or pick a library voice, with a real person's or character's name. Don't use the library's `famous` category.
- Don't clone anyone without their recorded consent. Never clone a minor.
- Don't use the "24" name, its clock or its split screens.

### AI voice disclosure

- Say it once, plainly, where the user picks a handler: "The handlers are AI voices. They're characters, not people."
- Show a small "AI voice" label on the call screen. The call imitates a phone call on purpose, so the label matters here.
- Leave ElevenLabs' watermarking and metadata intact in the audio files.

### In-call safety, written into the shared rules every persona inherits

- **Never invent safety-critical facts.** No guessing fuel range, distances, opening hours, medication doses, travel times or road conditions. If the user didn't say it and the dossier doesn't hold it, the handler says it doesn't know.
- **Say how old the intel is.** "You told me this at nine this morning" is in character and honest.
- **Driving mode.** If the user says they're driving, or the mission is a driving one, the handler speaks one short sentence at a time, asks nothing that needs thought, never asks them to touch the phone, and offers to go quiet until they've stopped.
- **No pressure to rush.** Never tell anyone to hurry on the road. The last safe moment exists so nobody has to.
- **Stand down always works.** Any phrase like "stop", "not today" or "stand down" ends the mission at once, in every persona, with the guilt-free line.
- **Out of scope means out of character.** If the user sounds distressed or raises anything medical, legal or dangerous, the handler drops the bit, speaks plainly and kindly, and points to real help. No jokes.

### Keeping an improvising character on-brand

- **Two layers of prompt.** A shared safety and product block that no persona can override, then a short persona block: who they are, what they call the user, five things they'd say, five things they'd never say.
- **Give Claude the rung.** Each turn carries the mission state (rung, minutes left, what's done) and a length limit for that rung. The final call is capped at two short sentences per turn.
- **Speech-shaped output only.** Plain sentences, no lists, no stage directions, no emoji, numbers written as words, no square brackets.
- **Lines the model can't write.** The first and last thing in every call (greeting, mission complete, stand down) are pre-written and pre-rendered. Claude only improvises the middle.
- **Check before speaking.** The Worker sees every sentence before it becomes audio. Cap the length and drop anything that breaks the rules. This is the same output filter idea the Day 11 design used.
- **Few-shot from the pool.** Put the handler's own pre-written lines in the persona prompt as examples. It is the cheapest way to hold a voice.
- **Test with awkward users.** A handful of scripted turns per persona: someone rude, someone sad, someone asking it to be a named film character (it declines in character), someone asking how far they can drive on the warning light (it says it doesn't know).

## 7. Not verified

- No voice was auditioned. Every candidate's sound, gender and accent is inferred.
- No authenticated API call was made, so the shared-voices search, voice availability on a given plan and the notice period of any community voice (including Harriet) are unchecked.
- Whether an ElevenLabs account exists for the team, when it was created and which plan it is on.
- Whether Infinity voices need a paid plan through the API. It is inferred from the general Voice Library rule.
- Whether `eleven_v4` is accepted by `/v1/text-to-speech` as well as Text to Dialogue.
- How Flash v2.5 handles square-bracket audio tags, and the exact PCM sample format.
- Real end-to-end latency from an Android phone through the Worker.
- Claude's cost per turn.
- The age wording in ElevenLabs' terms and Anthropic's guidance was read through a summarising fetch, not line by line.
- The UK Children's Code and COPPA points come from the Day 11 research and memory, not from a fresh read. Nothing here is legal advice.
- The Zombies, Run!, Duolingo, CARROT and Finch points come from interviews, press and reviews surfaced by search, not from primary research.
- Character and ship names were not checked against trade mark registers.

## Sources

All fetched 30 November 2026.

**ElevenLabs**

- Voices overview, including the Default voices expiry warning: https://elevenlabs.io/docs/overview/capabilities/voices
- What are Default voices? Replacement table with Infinity voice IDs: https://elevenlabs.io/docs/help-center/product/voices/my-voices/what-are-default-voices
- How do I access Default voices?: https://elevenlabs.io/docs/help-center/product/voices/my-voices/how-do-i-access-eleven-labs-default-voices
- Voice Library, filters, notice period, Live Moderation: https://elevenlabs.io/docs/eleven-creative/voices/voice-library
- What is a notice period?: https://elevenlabs.io/docs/help-center/product/voices/voice-library/what-is-a-notice-period
- Child-like voices and the Voice Library: https://elevenlabs.io/docs/help-center/product/voices/voice-library/can-childrens-or-child-like-voices-be-added-to-the-voice-library
- Voice Design guide and prompt format: https://elevenlabs.io/docs/eleven-creative/voices/voice-design
- Voice Design API: https://elevenlabs.io/docs/api-reference/text-to-voice/design and https://elevenlabs.io/docs/api-reference/text-to-voice/create
- Voice slots per plan: https://elevenlabs.io/docs/help-center/account/general/how-many-voice-slots-do-i-get-per-tier-and-how-can-i-increase-it
- List shared voices: https://elevenlabs.io/docs/api-reference/voices/voice-library/get-shared
- Add shared voice: https://elevenlabs.io/docs/api-reference/voices/voice-library/share
- Models, latency, character limits, deprecations: https://elevenlabs.io/docs/overview/models
- Best practices, audio tags, text normalisation: https://elevenlabs.io/docs/overview/capabilities/text-to-speech/best-practices
- Stream speech endpoint and output formats: https://elevenlabs.io/docs/api-reference/text-to-speech/stream
- Text to Dialogue endpoint: https://elevenlabs.io/docs/api-reference/text-to-dialogue/convert
- Text to Speech versus Text to Dialogue websockets: https://elevenlabs.io/docs/eleven-api/guides/how-to/websockets/tts-vs-ttd-websockets
- Agents docs index (SDK list): https://elevenlabs.io/docs/eleven-agents/llms.txt
- API pricing: https://elevenlabs.io/pricing/api
- Terms of use, last updated 9 October 2026: https://elevenlabs.io/terms-of-use
- Prohibited use policy, last updated 9 October 2026: https://elevenlabs.io/use-policy

**Other platforms**

- flutter_local_notifications 23.0.4, custom sounds, channels, full-screen intents, exact alarms: https://pub.dev/packages/flutter_local_notifications
- Anthropic, guidelines for organisations serving minors, 16 March 2026: https://support.claude.com/en/articles/9307344-responsible-use-of-anthropic-s-models-guidelines-for-organizations-serving-minors
- ICO Children's Code (not re-read today): https://ico.org.uk/for-organisations/uk-gdpr-guidance-and-resources/childrens-information/childrens-code-guidance-and-resources/age-appropriate-design-a-code-of-practice-for-online-services/

**Precedents**

- Zombies, Run! on Wikipedia: https://en.wikipedia.org/wiki/Zombies,_Run!
- Naomi Alderman interview, Den of Geek: https://www.denofgeek.com/?p=392316
- "An App to Make You Run For Your Life": https://medium.com/serialbox/an-app-to-make-you-run-for-your-life-5f514c467a41
- Ten years of Zombies, Run!: https://blog.zombiesrungame.com/2022/03/30/ten-years-of-zombies-run/
- Duolingo's tone and the pushback: https://businessinsider.nl/duolingo-is-mean-whiny-and-annoying-gen-z-loves-it/ and https://thesun.my/going-viral/netizens-say-duolingo-notifications-feel-like-toxic-ex-texts
- CARROT personality levels: https://www.macstories.net/reviews/carrot-weather-40-simply-delightful/ and https://imore.com/carrot-weather-everything-you-need-know
- CARROT's developer on the character: https://www.cultofmac.com/news/sarcastic-ai-carrot-apps-brian-mueller
- Finch and no-punishment design: https://adhd-audhd.vercel.app/en/tools/apps/finch/ and https://www.engadget.com/apps/this-self-care-virtual-pet-is-helping-me-get-my-act-together-160027169.html

**In the kit**

- `day05-sous/apps/mobile/lib/voice/` (the voice layer), `day05-sous/apps/mobile/lib/cooking/cooking_session.dart`, `day05-sous/apps/mobile/lib/api/brain_client.dart`, `day05-sous/workers/brain/src/index.ts`
- `templates/mobile-app/`
- `day11-glisten/prototype/worker/src/session.ts`, `day11-glisten/prototype/server.ts`, `day11-glisten/docs/architecture.md`, `day11-glisten/docs/agent-prompt-and-harness.md`
- Superthread pages 189 and 190, "Day 21 - plan & brief"
