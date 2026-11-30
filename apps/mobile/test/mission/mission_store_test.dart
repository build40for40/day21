import 'package:flutter_test/flutter_test.dart';
import 'package:day21/mission/mission.dart';
import 'package:day21/mission/mission_store.dart';

import '../support/fixtures.dart';

void main() {
  test('makes an install id once and keeps it', () async {
    final file = MemoryJsonFile();
    final first = MissionStore(file);
    await first.load();
    expect(first.installId, hasLength(32));
    final again = MissionStore(file);
    await again.load();
    expect(again.installId, first.installId);
  });

  test('keeps the pack, the open mission and the history', () async {
    final file = MemoryJsonFile();
    final store = MissionStore(file);
    await store.load();
    await store.chooseHandler('hale');
    await store.open(maya());

    final reloaded = MissionStore(file);
    await reloaded.load();
    expect(reloaded.handlerId, 'hale');
    expect(reloaded.current?.dossier.codename, 'SILVER KITE');

    await reloaded.close(
      maya().copyWith(status: MissionStatus.complete, endedAt: briefedAt),
    );
    expect(reloaded.current, isNull);
    expect(reloaded.history.single.status, MissionStatus.complete);
  });

  test('only one mission is open at a time', () async {
    final store = MissionStore(MemoryJsonFile());
    await store.load();
    await store.open(maya());
    await expectLater(store.open(maya()), throwsStateError);
  });

  test('starts fresh from a broken file', () async {
    final store = MissionStore(MemoryJsonFile('{not json'));
    await store.load();
    expect(store.current, isNull);
    expect(store.installId, isNotEmpty);
  });
}
