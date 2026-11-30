import 'dart:math';

import 'package:flutter/painting.dart';

/// The moments a handler has lines for. Each one gets its own notification
/// channel per handler, because Android fixes a channel's sound and that is
/// where the handler's pre-rendered voice will go.
enum LineRung { checkIn, slot, nudge, finalCall, callBack, debrief, standDown }

/// How a handler sounds through the phone's own text to speech, the fallback
/// when the Worker's character voice can't be reached.
class HandlerVoice {
  const HandlerVoice({
    this.language = 'en-GB',
    this.rate = 0.5,
    this.pitch = 1.0,
  });

  final String language;

  /// flutter_tts's scale, where 0.5 is each platform's normal pace.
  final double rate;

  /// 1.0 is the voice's own pitch.
  final double pitch;
}

/// What a handler says in notifications. Each rung has a pool, and a
/// mission never repeats a line while its pool lasts. Lines can use
/// `{codename}`, `{objective}` and `{time}` (the last safe moment, UK time).
///
/// Tone, for every line: the handler is on the user's side, a bit
/// fallible, and funny about the clock, never about them. Escalation makes
/// lines shorter, not angrier. The user is always "Agent".
class HandlerLines {
  const HandlerLines(this.pools);

  final Map<LineRung, List<String>> pools;

  List<String> operator [](LineRung rung) => pools[rung] ?? const [];
}

/// What plays as the line connects, before the handler says a word: one of
/// [open] on a briefing or check-in, and [closing] on the closing call. The
/// first ever briefing has none, because it starts at the switchboard. Cues
/// like `[[scrambler]]` play as sounds.
class HandlerRitual {
  const HandlerRitual({required this.open, required this.closing});

  final List<String> open;
  final String closing;

  /// The ritual for a call at [stage], or empty for none.
  String forCall(String stage, {required bool firstCall, Random? random}) {
    if (stage == 'final') return closing;
    if ((stage == 'capture' && firstCall) || open.isEmpty) return '';
    return open[(random ?? Random()).nextInt(open.length)];
  }
}

/// One handler: a character within a genre pack, with a voice, a look and
/// a pool of lines for every rung.
class Handler {
  const Handler({
    required this.id,
    required this.name,
    required this.pack,
    required this.packName,
    required this.tagline,
    required this.callLabel,
    required this.color,
    required this.voice,
    required this.lines,
    this.ritual,
  });

  /// Matches a persona in the Worker's `src/prompts/themes/` and the
  /// voice the Worker's `/speech` route maps it to.
  final String id;
  final String name;

  /// The genre pack this handler belongs to, `spy` first.
  final String pack;
  final String packName;
  final String tagline;

  /// Shown on the incoming call screen, like a caller id.
  final String callLabel;
  final Color color;

  /// The on-device fallback voice.
  final HandlerVoice voice;
  final HandlerLines lines;
  final HandlerRitual? ritual;
}

/// What the user is always called, whoever the handler is. Never gendered.
const agentName = 'Agent';

/// [line] with its `{placeholders}` filled in.
String fillLine(
  String line, {
  required String codename,
  required String objective,
  required String time,
  String stakes = '',
}) => line
    .replaceAll('{codename}', codename)
    .replaceAll('{objective}', objective)
    .replaceAll('{time}', time)
    .replaceAll(
      '{stakes}',
      stakes.isEmpty ? 'This one matters' : _clause(stakes),
    );

/// [stakes] as a clause between full stops: no trailing full stop, so
/// "{stakes}." doesn't come out as two.
String _clause(String stakes) =>
    stakes.trim().replaceAll(RegExp(r'[.!]+$'), '');

/// Hands out lines from each pool without repeating any inside one mission
/// until the pool runs out. The order is shuffled by [seed] (the mission
/// id), so two missions don't open the same way, and it's the same every
/// time the ladder is rescheduled for one mission.
class LinePicker {
  LinePicker(this.lines, String seed) : _seed = _hash(seed);

  final HandlerLines lines;
  final int _seed;
  final _used = <LineRung, int>{};

  String next(LineRung rung) {
    final pool = lines[rung];
    if (pool.isEmpty) return '';
    final n = _used[rung] ?? 0;
    _used[rung] = n + 1;
    final order = _order(pool.length, _seed + rung.index);
    return pool[order[n % pool.length]];
  }

  static List<int> _order(int length, int seed) {
    final order = List.generate(length, (i) => i);
    var state = seed & 0x7fffffff;
    for (var i = length - 1; i > 0; i--) {
      state = (state * 1103515245 + 12345) & 0x7fffffff;
      final j = state % (i + 1);
      final t = order[i];
      order[i] = order[j];
      order[j] = t;
    }
    return order;
  }

  static int _hash(String text) {
    var h = 0x811c9dc5;
    for (final unit in text.codeUnits) {
      h = ((h ^ unit) * 0x01000193) & 0x7fffffff;
    }
    return h;
  }
}
