import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

var _ready = false;

/// Loads the time zone database once and pins the app to UK time.
void initUkTime() {
  if (_ready) return;
  tz_data.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('Europe/London'));
  _ready = true;
}

tz.Location get london {
  initUkTime();
  return tz.getLocation('Europe/London');
}

/// [time] on a UK clock.
tz.TZDateTime inUk(DateTime time) => tz.TZDateTime.from(time, london);

/// The instant a UK clock shows [hour]:[minute] on [day]'s UK date.
DateTime ukTimeOn(DateTime day, int hour, int minute) {
  final d = inUk(day);
  return tz.TZDateTime(london, d.year, d.month, d.day, hour, minute).toUtc();
}

String _two(int n) => n.toString().padLeft(2, '0');

/// "16:05", in UK time.
String ukClock(DateTime time) {
  final t = inUk(time);
  return '${_two(t.hour)}:${_two(t.minute)}';
}

/// "16:05", or "16:05 (17:05 your time)" when the phone is somewhere else.
String ukClockWithLocal(DateTime time) {
  final uk = ukClock(time);
  final local = time.toLocal();
  final here = '${_two(local.hour)}:${_two(local.minute)}';
  return here == uk ? uk : '$uk ($here your time)';
}

const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// "16:05 today", "09:00 tomorrow" or "09:00 Wed", relative to [now].
String ukWhen(DateTime time, DateTime now) {
  final t = inUk(time);
  final n = inUk(now);
  final days = DateTime.utc(
    t.year,
    t.month,
    t.day,
  ).difference(DateTime.utc(n.year, n.month, n.day)).inDays;
  final day = switch (days) {
    0 => 'today',
    1 => 'tomorrow',
    -1 => 'yesterday',
    _ => _days[t.weekday - 1],
  };
  return '${ukClock(time)} $day';
}

/// "3h 10m", "45m", "40s", for countdowns.
String countdown(Duration d) {
  if (d.isNegative) return '0s';
  if (d.inHours > 0) return '${d.inHours}h ${_two(d.inMinutes % 60)}m';
  if (d.inMinutes > 0) return '${d.inMinutes}m ${_two(d.inSeconds % 60)}s';
  return '${d.inSeconds}s';
}

/// "2 hours 5 minutes", for the debrief.
String spokenDuration(Duration d) {
  final minutes = d.inMinutes;
  if (minutes < 1) return 'under a minute';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return [
    if (h > 0) '$h hour${h == 1 ? '' : 's'}',
    if (m > 0) '$m minute${m == 1 ? '' : 's'}',
  ].join(' ');
}
