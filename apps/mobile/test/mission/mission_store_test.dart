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
    await store.chooseHandler('mum');
    await store.open(maya());

    final reloaded = MissionStore(file);
    await reloaded.load();
    expect(reloaded.handlerId, 'mum');
    expect(reloaded.current?.title, 'SILVER KITE');

    await reloaded.close(
      maya().copyWith(status: MissionStatus.success, endedAt: briefedAt),
    );
    expect(reloaded.current, isNull);
    expect(reloaded.history.single.status, MissionStatus.success);
  });

  test('keeps the voice stack the test panel picked', () async {
    final file = MemoryJsonFile();
    final store = MissionStore(file);
    await store.load();
    await store.setCallStack('gemini-live');

    final reloaded = MissionStore(file);
    await reloaded.load();
    expect(reloaded.callStack, 'gemini-live');
    await reloaded.setCallStack(null);
    await reloaded.load();
    expect(reloaded.callStack, isNull);
  });

  test('only one mission is open at a time', () async {
    final store = MissionStore(MemoryJsonFile());
    await store.load();
    await store.open(maya());
    await expectLater(store.open(maya()), throwsStateError);
  });

  test('drops a mission an older build saved in another shape', () async {
    final store = MissionStore(
      MemoryJsonFile(
        '{"install_id":"abc","handler":"wren","current":{"id":"old","dossier":{}},'
        '"history":[{"id":"old","dossier":{}}],"clock_skew_ms":60000}',
      ),
    );
    await store.load();
    expect(store.current, isNull);
    expect(store.history, isEmpty);
    expect(store.handlerId, 'wren');
    expect(store.clockSkew, const Duration(minutes: 1));
    expect(store.callStack, isNull);
  });

  test('starts fresh from a broken file', () async {
    final store = MissionStore(MemoryJsonFile('{not json'));
    await store.load();
    expect(store.current, isNull);
    expect(store.installId, isNotEmpty);
  });
}
