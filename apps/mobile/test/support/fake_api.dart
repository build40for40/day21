import 'dart:async';
import 'dart:convert';

import 'package:day21/api/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// One scripted handler turn: what the handler says, and the tool event it
/// ends the call with, if any. A [status] other than 200 fails the turn.
class ScriptedTurn {
  const ScriptedTurn(this.text, {this.event, this.status = 200});

  final String text;
  final Map<String, Object?>? event;
  final int status;
}

/// The Worker, faked: answers turns from a script and records every request
/// body.
class FakeWorker {
  FakeWorker({this.turns = const []});

  final List<ScriptedTurn> turns;
  final requests = <Map<String, Object?>>[];
  var _turn = 0;

  ApiClient get api => ApiClient(
    base: Uri.parse('https://build40for40.com/day21/api/v1'),
    installId: () => 'fake-install-0001',
    client: MockClient(_handle),
  );

  Future<http.Response> _handle(http.Request request) async {
    requests.add(jsonDecode(request.body) as Map<String, Object?>);
    final turn = _turn < turns.length
        ? turns[_turn++]
        : const ScriptedTurn('Still here.');
    if (turn.status != 200) {
      return http.Response(jsonEncode({'error': 'rate_limited'}), turn.status);
    }
    final events = [
      for (final word in turn.text.split(' '))
        {'type': 'text', 'delta': '$word '},
      ?turn.event,
      {'type': 'done'},
    ];
    return http.Response(
      [
        for (final e in events)
          'event: ${e['type']}\ndata: ${jsonEncode(e)}\n\n',
      ].join(),
      200,
      headers: {'content-type': 'text/event-stream; charset=utf-8'},
    );
  }
}

/// What the Worker sends when capture ends.
const filedEvent = {
  'type': 'mission',
  'mission': {
    'title': 'SILVER KITE',
    'goal': 'Pick up Maya from Little Acorns',
    'deadline': '2026-11-30T16:00:00.000Z',
    'stakes': 'Maya waits alone at the gate.',
    'intel': 'The side gate is quicker than the front desk.',
    'check_ins': [
      {
        'at': '2026-11-30T13:00:00.000Z',
        'line': 'Mum. Is the car back, Agent?',
        'purpose': 'Check the car is back from the neighbour.',
      },
      {
        'at': '2026-11-30T15:20:00.000Z',
        'line': 'Mum. Time to go.',
        'purpose': 'Time to leave.',
      },
    ],
  },
};

const filedTurn = ScriptedTurn('Silver Kite is live.', event: filedEvent);

Map<String, Object?> endCallEvent(
  String outcome, {
  String note = '',
  String? next,
}) => {
  'type': 'end_call',
  'outcome': outcome,
  'note': note,
  'next_check_in': next,
};

Map<String, Object?> closeEvent(String outcome, String debrief) => {
  'type': 'close',
  'outcome': outcome,
  'debrief': debrief,
};
