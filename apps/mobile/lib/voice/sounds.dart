import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'audio_io.dart';

/// The handler writes `[[click]]` between sentences to play a sound there.
/// The cue syntax and the clips are shared with the Worker and the voice
/// agent: `scripts/render-sounds.mjs` makes them.
final _cue = RegExp(r'\[\[([a-z]+)\]\]');

/// The start of a cue that is still streaming in.
final _openCue = RegExp(r'\[(?:\[[a-z]*\]?)?$');

/// A stretch of a handler line: words to speak, or a sound to play.
sealed class LinePart {
  const LinePart();
}

class Words extends LinePart {
  const Words(this.text);
  final String text;
}

class Sound extends LinePart {
  const Sound(this.id);
  final String id;
}

List<LinePart> splitCues(String text) {
  final parts = <LinePart>[];
  var at = 0;
  for (final match in _cue.allMatches(text)) {
    final words = text.substring(at, match.start).trim();
    if (words.isNotEmpty) parts.add(Words(words));
    parts.add(Sound(match[1]!));
    at = match.end;
  }
  final rest = text.substring(at).trim();
  if (rest.isNotEmpty) parts.add(Words(rest));
  return parts;
}

/// [text] as it's shown: cues are only for the ear, including one that is
/// still arriving at the end of a streaming line.
String stripCues(String text) => text
    .replaceAll(_cue, ' ')
    .replaceFirst(_openCue, '')
    .replaceAll(RegExp(r'\s{2,}'), ' ')
    .trim();

/// The clips in `assets/sounds/`, decoded once each.
class SoundBank {
  SoundBank({Future<ByteData> Function(String asset)? load})
    : _load = load ?? rootBundle.load;

  final Future<ByteData> Function(String asset) _load;
  final _cache = <String, Future<AudioChunk?>>{};

  /// Null for a sound the app doesn't have.
  Future<AudioChunk?> load(String id) => _cache[id] ??= _read(id);

  Future<AudioChunk?> _read(String id) async {
    if (!RegExp(r'^[a-z]+$').hasMatch(id)) return null;
    try {
      return chunkFromWav(await _load('assets/sounds/$id.wav'));
    } on Object {
      return null;
    }
  }
}

/// Reads a 16-bit mono PCM WAV file.
AudioChunk chunkFromWav(ByteData wav) {
  String tag(int at) =>
      String.fromCharCodes(wav.buffer.asUint8List(wav.offsetInBytes + at, 4));
  if (tag(0) != 'RIFF' || tag(8) != 'WAVE') {
    throw const FormatException('Not a WAV file');
  }
  var rate = 0;
  var at = 12;
  while (at + 8 <= wav.lengthInBytes) {
    final size = wav.getUint32(at + 4, Endian.little);
    if (tag(at) == 'fmt ') rate = wav.getUint32(at + 12, Endian.little);
    if (tag(at) == 'data') {
      final count = size ~/ 2;
      final samples = Float32List(count);
      for (var i = 0; i < count; i++) {
        samples[i] = wav.getInt16(at + 8 + i * 2, Endian.little) / 32768;
      }
      return AudioChunk(samples, rate);
    }
    at += 8 + size + size % 2;
  }
  throw const FormatException('The WAV file has no audio');
}
