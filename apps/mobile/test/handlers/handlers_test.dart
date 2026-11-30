import 'dart:convert';
import 'dart:io';

import 'package:day21/handlers/handler.dart';
import 'package:day21/handlers/handlers.dart';
import 'package:flutter_test/flutter_test.dart';

/// The file the Worker's `/speech` route and the pre-render script read.
final _voices =
    (jsonDecode(File('../../workers/api/src/voices.json').readAsStringSync())
            as Map<String, Object?>)['handlers']!
        as List;

Map<String, Object?> _voice(String id) =>
    _voices.cast<Map<String, Object?>>().singleWhere((v) => v['id'] == id);

void main() {
  test('every handler in the picker is registered with a voice', () {
    final registered = [
      for (final voice in _voices.cast<Map<String, Object?>>())
        if (voice['registered'] == true) voice['id'],
    ];
    expect(handlers.map((h) => h.id), registered);
  });

  test('line pools match the ones the pre-rendered audio is made from', () {
    for (final handler in handlers) {
      final voice = _voice(handler.id);
      expect(voice['name'], handler.name);
      expect(voice['callsPlayer'], agentName);
      final pools = voice['lines']! as Map<String, Object?>;
      expect(pools.keys, LineRung.values.map((rung) => rung.name));
      for (final rung in LineRung.values) {
        expect(
          handler.lines[rung],
          pools[rung.name],
          reason: '${handler.id} ${rung.name}',
        );
      }
    }
  });

  test('the ritual matches the one the Worker tells the handler about', () {
    for (final handler in handlers) {
      final ritual = _voice(handler.id)['ritual'] as Map<String, Object?>?;
      expect(handler.ritual?.open, ritual?['open'], reason: handler.id);
      expect(handler.ritual?.closing, ritual?['final'], reason: handler.id);
    }
  });

  test('the ritual secures the line before a briefing or check-in, clicks before the closing call, and leaves the switchboard alone', () {
    final ritual = mum.ritual!;
    expect(ritual.open, contains(ritual.forCall('check_in', firstCall: false)));
    expect(ritual.open, contains(ritual.forCall('capture', firstCall: false)));
    expect(ritual.forCall('capture', firstCall: true), isEmpty);
    expect(ritual.forCall('final', firstCall: false), '[[click]]');
  });

  test('has at least 8 lines a rung, each one fillable', () {
    for (final handler in handlers) {
      for (final rung in LineRung.values) {
        final pool = handler.lines[rung];
        expect(pool.length, greaterThanOrEqualTo(8), reason: rung.name);
        for (final line in pool) {
          final filled = fillLine(
            line,
            codename: 'SILVER KITE',
            objective: 'Post the fake form',
            time: '3:30pm',
          );
          expect(filled, isNot(contains('{')), reason: line);
        }
      }
    }
  });

  test('a mission hears 8 different nudges before any repeats', () {
    for (final handler in handlers) {
      final picker = LinePicker(handler.lines, 'fake-mission-1');
      final heard = [for (var i = 0; i < 8; i++) picker.next(LineRung.nudge)];
      expect(heard.toSet(), hasLength(8));
    }
  });
}
