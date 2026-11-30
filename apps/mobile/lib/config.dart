/// Where the app finds the api Worker. Production by default; point it at
/// `npm run dev` with `--dart-define=API_BASE=http://<host>:8787/day21/api/v1`.
final apiBase = Uri.parse(
  const String.fromEnvironment(
    'API_BASE',
    defaultValue: 'https://build40for40.com/day21/api/v1',
  ),
);

/// Which provider carries the mission call. `worker` is the original: speech
/// recognised on the phone and one Worker turn at a time. `livekit` is a live
/// room with the voice agent: `--dart-define=DAY21_VOICE=livekit`.
const voiceProvider = String.fromEnvironment(
  'DAY21_VOICE',
  defaultValue: 'worker',
);

/// Asks the Worker for particular models on a LiveKit call, such as
/// `gemini-live`, `openai-realtime` or `claude-elevenlabs`. Empty leaves it
/// to the Worker's own setting: `--dart-define=DAY21_VOICE_STACK=...`.
const voiceStack = String.fromEnvironment('DAY21_VOICE_STACK');
