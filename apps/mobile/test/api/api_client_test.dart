import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:day21/api/api_client.dart';
import 'package:day21/mission/mission.dart';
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
  group('brief', () {
    test('posts the brief and reads the dossier', () async {
      late http.Request sent;
      final api = client((request) async {
        sent = request;
        return http.Response(
          jsonEncode({
            'dossier': {
              'codename': 'SILVER KITE',
              'objective': 'Pick up Maya',
              'deadline': '2026-11-30T16:00:00.000Z',
              'last_safe_moment': '2026-11-30T15:30:00.000Z',
              'trap': 'Leave at 3:30',
              'summary': 'Go.',
            },
          }),
          200,
        );
      });
      final dossier = await api.brief(
        text: 'pick up Maya at 4',
        handlerId: 'mum',
        now: DateTime.utc(2026, 11, 30, 12),
        recentCodenames: ['COPPER FINCH'],
      );
      expect(sent.url.path, '/day21/api/v1/missions/brief');
      expect(sent.headers['X-Install-Id'], 'fake-install-0001');
      expect(jsonDecode(sent.body), {
        'text': 'pick up Maya at 4',
        'handler': 'mum',
        'now': '2026-11-30T12:00:00.000Z',
        'recent_codenames': ['COPPER FINCH'],
      });
      expect(dossier.codename, 'SILVER KITE');
      expect(dossier.deadline, DateTime.utc(2026, 11, 30, 16));
    });

    test('turns errors into ApiException with the Worker message', () async {
      final api = client(
        (_) async => http.Response(
          jsonEncode({'error': 'daily_cap', 'message': 'Back tomorrow.'}),
          429,
        ),
      );
      await expectLater(
        api.brief(text: 'x', handlerId: 'mum', now: DateTime.utc(2026)),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'daily_cap')
              .having((e) => e.friendly, 'friendly', 'Back tomorrow.'),
        ),
      );
    });

    test('reports no connection as network', () async {
      final api = client((_) async => throw http.ClientException('offline'));
      await expectLater(
        api.brief(text: 'x', handlerId: 'mum', now: DateTime.utc(2026)),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'network')),
      );
    });
  });

  group('turn', () {
    test('streams the handler line, complete and done', () async {
      late Map<String, Object?> body;
      final api = client((request) async {
        body = jsonDecode(request.body) as Map<String, Object?>;
        return http.Response(
          sse([
            {'type': 'text', 'delta': 'Nice work, '},
            {'type': 'text', 'delta': 'agent.'},
            {'type': 'complete'},
            {'type': 'done'},
          ]),
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      });
      final events = await api
          .turn(
            handlerId: 'mum',
            rung: 'final_call',
            mission: maya(),
            lines: const [CallLine.handler('Status?'), CallLine.agent('Done')],
            now: DateTime.utc(2026, 11, 30, 15, 40),
          )
          .toList();
      expect(events, [
        isA<TurnText>().having((e) => e.delta, 'delta', 'Nice work, '),
        isA<TurnText>().having((e) => e.delta, 'delta', 'agent.'),
        isA<TurnComplete>(),
        isA<TurnDone>(),
      ]);
      expect(body['rung'], 'final_call');
      expect(body['messages'], [
        {'role': 'handler', 'text': 'Status?'},
        {'role': 'agent', 'text': 'Done'},
      ]);
      expect((body['mission'] as Map)['codename'], 'SILVER KITE');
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
              rung: 'nudge',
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
              rung: 'nudge',
              mission: maya(),
              lines: const [],
              now: DateTime.utc(2026, 11, 30, 12),
            )
            .toList(),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'network')),
      );
    });
  });

  test('Mission keeps its dossier type for the call', () {
    expect(maya().dossier, isA<Dossier>());
  });

  group('startCall', () {
    test('posts the mission and reads the way into the room', () async {
      late http.Request sent;
      final api = client((request) async {
        sent = request;
        return http.Response(
          jsonEncode({
            'server_url': 'wss://fake-project.livekit.example',
            'participant_token': 'fake.join.token',
            'room': 'day21-fake',
            'stack': 'claude-elevenlabs',
          }),
          200,
        );
      });
      final ticket = await api.startCall(
        handlerId: 'mum',
        rung: 'final_call',
        mission: maya(),
        now: DateTime.utc(2026, 11, 30, 15, 31),
        stack: 'claude-elevenlabs',
      );
      expect(sent.url.path, '/day21/api/v1/calls');
      expect(sent.headers['X-Install-Id'], 'fake-install-0001');
      final body = jsonDecode(sent.body) as Map<String, Object?>;
      expect(body['rung'], 'final_call');
      expect(body['stack'], 'claude-elevenlabs');
      expect((body['mission'] as Map)['codename'], maya().dossier.codename);
      expect(ticket.serverUrl, 'wss://fake-project.livekit.example');
      expect(ticket.participantToken, 'fake.join.token');
      expect(ticket.stack, 'claude-elevenlabs');
    });

    test('leaves the stack to the Worker, and reports its errors', () async {
      late http.Request sent;
      final api = client((request) async {
        sent = request;
        return http.Response(jsonEncode({'error': 'calls_offline'}), 503);
      });
      await expectLater(
        api.startCall(
          handlerId: 'mum',
          rung: 'brief',
          mission: maya(),
          now: DateTime.utc(2026, 11, 30, 15, 31),
        ),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'calls_offline'),
        ),
      );
      expect(jsonDecode(sent.body) as Map, isNot(contains('stack')));
    });
  });
}
