import 'dart:async';
import 'dart:convert';

import 'package:day21/api/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// One scripted handler turn: what the handler says, and whether it files
/// the mission as done. A [status] other than 200 fails the turn.
class ScriptedTurn {
  const ScriptedTurn(this.text, {this.complete = false, this.status = 200});

  final String text;
  final bool complete;
  final int status;
}

/// The Worker, faked: answers briefs with a fixed dossier and turns from a
/// script, and records every request body.
class FakeWorker {
  FakeWorker({this.turns = const [], this.dossier, this.briefStatus = 200});

  final List<ScriptedTurn> turns;
  final Map<String, Object?>? dossier;
  final int briefStatus;
  final requests = <Map<String, Object?>>[];
  var _turn = 0;

  ApiClient get api => ApiClient(
    base: Uri.parse('https://build40for40.com/day21/api/v1'),
    installId: () => 'fake-install-0001',
    client: MockClient(_handle),
  );

  Future<http.Response> _handle(http.Request request) async {
    final body = jsonDecode(request.body) as Map<String, Object?>;
    requests.add(body);
    if (request.url.path.endsWith('/missions/brief')) {
      if (briefStatus != 200) {
        return http.Response(
          jsonEncode({
            'error': 'brief_unclear',
            'message': 'Say what and when.',
          }),
          briefStatus,
        );
      }
      return http.Response(jsonEncode({'dossier': dossier}), 200);
    }
    final turn = _turn < turns.length
        ? turns[_turn++]
        : const ScriptedTurn('Still here.');
    if (turn.status != 200) {
      return http.Response(jsonEncode({'error': 'rate_limited'}), turn.status);
    }
    final events = [
      for (final word in turn.text.split(' '))
        {'type': 'text', 'delta': '$word '},
      if (turn.complete) {'type': 'complete'},
      {'type': 'done'},
    ];
    return http.Response(
      [
        for (final e in events)
          'event: ${e['type']}\ndata: ${jsonEncode(e)}\n\n',
      ].join(),
      200,
    );
  }
}

const fakeDossierJson = {
  'codename': 'SILVER KITE',
  'objective': 'Pick up Maya from Little Acorns',
  'deadline': '2026-11-30T16:00:00.000Z',
  'last_safe_moment': '2026-11-30T15:30:00.000Z',
  'trap': 'Your gut says 3:50. It is 3:30.',
  'summary': 'One small human, one hard window.',
  'stakes': 'Maya waits alone at the gate.',
  'intel':
      'Front door is the main gate. Side entrance is the office buzzer. '
      'Fallback: ring the nursery and say you are on your way.',
};
