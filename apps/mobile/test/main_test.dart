import 'package:flutter_test/flutter_test.dart';
import 'package:day21/api.dart';
import 'package:day21/main.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Api fakeApi(int status, String body) {
  return Api(
    base: Uri.parse('https://build40for40.com/day21/api/v1'),
    client: MockClient((request) async {
      expect(request.url.path, '/day21/api/v1/greeting');
      return http.Response(body, status);
    }),
  );
}

void main() {
  testWidgets('shows what the Worker says', (tester) async {
    await tester.pumpWidget(Day21App(api: fakeApi(200, '{"message": "Hi"}')));
    await tester.pumpAndSettle();

    expect(find.text('Hi'), findsOneWidget);
  });

  testWidgets('offers a retry when the Worker fails', (tester) async {
    await tester.pumpWidget(Day21App(api: fakeApi(503, '{"error": "x"}')));
    await tester.pumpAndSettle();

    expect(find.text('Try again'), findsOneWidget);
  });
}
