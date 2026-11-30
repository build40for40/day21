import 'dart:io';
import 'dart:typed_data';

import 'package:day21/voice/sounds.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('splits a line around its sound cues', () {
    final parts = splitCues('Hold the line. [[scrambler]] Agent, this is Mum.');
    expect(
      parts.map(
        (p) => switch (p) {
          Words(:final text) => text,
          Sound(:final id) => '<$id>',
        },
      ),
      ['Hold the line.', '<scrambler>', 'Agent, this is Mum.'],
    );
  });

  test('shows a line without its cues, even one still arriving', () {
    expect(stripCues('Mum out. [[click]]'), 'Mum out.');
    expect(stripCues('Hold the line. [[scr'), 'Hold the line.');
    expect(stripCues('Plain words [sic] stay'), 'Plain words [sic] stay');
  });

  test('every sound a theme can ask for is bundled, and decodes', () async {
    final bank = SoundBank(
      load: (asset) async =>
          ByteData.sublistView(await File(asset).readAsBytes()),
    );
    for (final id in ['click', 'scrambler', 'static', 'chime']) {
      final chunk = await bank.load(id);
      expect(chunk?.sampleRate, 24000, reason: id);
      expect(chunk!.samples, isNotEmpty);
      expect(chunk.samples.every((s) => s.abs() <= 1), isTrue);
    }
    expect(await bank.load('nonsense'), isNull);
  });
}
