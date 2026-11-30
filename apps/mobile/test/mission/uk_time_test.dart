import 'package:flutter_test/flutter_test.dart';
import 'package:day21/mission/uk_time.dart';

void main() {
  setUpAll(initUkTime);

  test('shows UK time in winter and summer', () {
    expect(ukClock(DateTime.utc(2026, 11, 30, 16, 5)), '16:05');
    expect(ukClock(DateTime.utc(2026, 7, 1, 15, 5)), '16:05');
  });

  test('turns a UK clock time into an instant', () {
    final winter = DateTime.utc(2026, 11, 30, 9);
    expect(ukTimeOn(winter, 16, 0), DateTime.utc(2026, 11, 30, 16));
    final summer = DateTime.utc(2026, 7, 1, 9);
    expect(ukTimeOn(summer, 16, 0), DateTime.utc(2026, 7, 1, 15));
  });

  test('says today and tomorrow', () {
    final now = DateTime.utc(2026, 11, 30, 9);
    expect(ukWhen(DateTime.utc(2026, 11, 30, 16), now), '16:00 today');
    expect(ukWhen(DateTime.utc(2026, 12, 1, 8), now), '08:00 tomorrow');
  });

  test('counts down', () {
    expect(countdown(const Duration(hours: 3, minutes: 7)), '3h 07m');
    expect(countdown(const Duration(minutes: 4, seconds: 5)), '4m 05s');
    expect(countdown(const Duration(seconds: 9)), '9s');
    expect(countdown(const Duration(seconds: -9)), '0s');
  });

  test('says how long it took', () {
    expect(
      spokenDuration(const Duration(hours: 2, minutes: 5)),
      '2 hours 5 minutes',
    );
    expect(spokenDuration(const Duration(minutes: 1)), '1 minute');
    expect(spokenDuration(const Duration(seconds: 20)), 'under a minute');
  });
}
