import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:day21/api/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/fixtures.dart';

final base = Uri.parse('https://build40for40.com/day21/api/v1');

ApiClient client(MockClientHandler handler) => ApiClient(
  base: base,
  installId: () => 'fake-install-0001',
  client: MockClient(handler),
);

String sse(List<Map<String, Object?>> events) =>
    [for (final e in events) 'event: ${e['type']}\ndata: ${jsonEncode(e)}\n\n']
        .join();

void main() {
  group('turn', () {
    test('streams the handler line and how a check-in ended', () async {
      late http.Request sent;
      final api = client((request) async {
        sent = request;
        return http.Response(
          sse([
            {'type': 'text', 'delta': 'Ringing you '},
            {'type': 'text', 'delta': 'at two.'},
            {
              'type': 'end_call',
              'outcome': 'continuing',
              'note': 'Car back at two.',
              'next_check_in': '2026-11-30T14:05:00.000Z',
            },
            {'type': 'done'},
          ]),
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      });
      final events = await api
          .turn(
            handlerId: 'mum',
            stage: 'check_in',
            mission: maya(),
            purpose: 'Check the car is back.',
            lines: const [CallLine.handler('Status?'), CallLine.agent('Later')],
            now: DateTime.utc(2026, 11, 30, 13),
          )
          .toList();
      expect(events, [
        isA<TurnText>().having((e) => e.delta, 'delta', 'Ringing you '),
        isA<TurnText>().having((e) => e.delta, 'delta', 'at two.'),
        isA<TurnEndCall>()
            .having((e) => e.outcome, 'outcome', 'continuing')
            .having((e) => e.note, 'note', 'Car back at two.')
            .having(
              (e) => e.nextCheckIn,
              'nextCheckIn',
              DateTime.utc(2026, 11, 30, 14, 5),
            ),
        isA<TurnDone>(),
      ]);
      expect(sent.url.path, '/day21/api/v1/missions/turn');
      expect(sent.headers['X-Install-Id'], 'fake-install-0001');
      expect(jsonDecode(sent.body), {
        'handler': 'mum',
        'stage': 'check_in',
        'now': '2026-11-30T13:00:00.000Z',
        'messages': [
          {'role': 'handler', 'text': 'Status?'},
          {'role': 'agent', 'text': 'Later'},
        ],
        'silent': false,
        'mission': maya().toCallJson(),
        'trigger': 'scheduled',
        'purpose': 'Check the car is back.',
      });
    });

    test(
      'reads the mission capture files and the close of a final call',
      () async {
        Future<List<TurnEvent>> ends(Map<String, Object?> event) =>
            client(
                  (_) async => http.Response(
                    sse([
                      event,
                      {'type': 'done'},
                    ]),
                    200,
                  ),
                )
                .turn(
                  handlerId: 'mum',
                  stage: 'capture',
                  recentTitles: const ['COPPER FINCH'],
                  lines: const [],
                  now: DateTime.utc(2026, 11, 30, 12),
                )
                .toList();

        final filed =
            (await ends({
                  'type': 'mission',
                  'mission': {
                    'title': 'SILVER KITE',
                    'goal': 'Pick up Maya',
                    'deadline': '2026-11-30T16:00:00.000Z',
                    'check_ins': [
                      {
                        'at': '2026-11-30T15:20:00.000Z',
                        'line': 'Go.',
                        'purpose': 'Leave.',
                      },
                    ],
                  },
                })).first
                as TurnMission;
        expect(filed.mission.title, 'SILVER KITE');
        expect(filed.mission.deadline, DateTime.utc(2026, 11, 30, 16));
        expect(filed.mission.checkIns.single.line, 'Go.');

        final closed =
            (await ends({
                  'type': 'close',
                  'outcome': 'failure',
                  'debrief': 'The clock took this one.',
                })).first
                as TurnClose;
        expect(closed.success, isFalse);
        expect(closed.debrief, 'The clock took this one.');
      },
    );

    test('turns errors into ApiException with the Worker message', () async {
      final api = client(
        (_) async => http.Response(
          jsonEncode({'error': 'daily_cap', 'message': 'Back tomorrow.'}),
          429,
        ),
      );
      await expectLater(
        api
            .turn(
              handlerId: 'mum',
              stage: 'capture',
              lines: const [],
              now: DateTime.utc(2026),
            )
            .toList(),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'daily_cap')
              .having((e) => e.friendly, 'friendly', 'Back tomorrow.'),
        ),
      );
    });

    test('throws on an error event', () async {
      final api = client(
        (_) async => http.Response(
          sse([
            {'type': 'error', 'code': 'turn_failed', 'message': 'Lost contact'},
          ]),
          200,
        ),
      );
      await expectLater(
        api
            .turn(
              handlerId: 'mum',
              stage: 'check_in',
              mission: maya(),
              lines: const [],
              now: DateTime.utc(2026, 11, 30, 12),
            )
            .toList(),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'turn_failed'),
        ),
      );
    });

    test('throws when the stream stops before done', () async {
      final api = client(
        (_) async => http.Response(
          sse([
            {'type': 'text', 'delta': 'Agent'},
          ]),
          200,
        ),
      );
      await expectLater(
        api
            .turn(
              handlerId: 'mum',
              stage: 'check_in',
              mission: maya(),
              lines: const [],
              now: DateTime.utc(2026, 11, 30, 12),
            )
            .toList(),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'network')),
      );
    });
  });
}
