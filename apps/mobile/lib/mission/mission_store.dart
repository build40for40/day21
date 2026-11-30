import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path_provider/path_provider.dart';

import 'mission.dart';

/// Where the store's JSON lives: a file on the phone, or memory in tests.
abstract interface class JsonFile {
  Future<String?> read();
  Future<void> write(String contents);
}

class AppJsonFile implements JsonFile {
  AppJsonFile({this.name = 'day21.json'});

  final String name;

  Future<File> get _file async =>
      File('${(await getApplicationSupportDirectory()).path}/$name');

  @override
  Future<String?> read() async {
    final file = await _file;
    return await file.exists() ? file.readAsString() : null;
  }

  @override
  Future<void> write(String contents) async {
    final file = await _file;
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(contents, flush: true);
    await temp.rename(file.path);
  }
}

class MemoryJsonFile implements JsonFile {
  MemoryJsonFile([this.contents]);

  String? contents;

  @override
  Future<String?> read() async => contents;

  @override
  Future<void> write(String contents) async => this.contents = contents;
}

/// Everything the app keeps: the install id the Worker rate limits by, the
/// chosen handler, the one open mission and the last few finished ones. No
/// accounts, nothing on a server.
class MissionStore {
  MissionStore(this._file, {Random? random})
    : _random = random ?? Random.secure();

  static const historyLimit = 20;

  final JsonFile _file;
  final Random _random;

  late String installId;
  String? handlerId;

  /// How far the test panel has moved the app's clock ahead of the phone's.
  Duration clockSkew = Duration.zero;

  /// The voice stack the test panel picked for calls, or null for the
  /// build's own.
  String? callStack;
  Mission? current;
  List<Mission> history = [];

  Future<void> load() async {
    Map<String, Object?> json = const {};
    try {
      final raw = await _file.read();
      if (raw != null) json = jsonDecode(raw) as Map<String, Object?>;
    } on FormatException {
      json = const {};
    }
    installId = json['install_id'] as String? ?? _newInstallId();
    handlerId = json['handler'] as String?;
    clockSkew = Duration(milliseconds: json['clock_skew_ms'] as int? ?? 0);
    callStack = json['call_stack'] as String?;
    current = _mission(json['current']);
    history = [
      for (final item in json['history'] as List? ?? const []) ?_mission(item),
    ];
    if (json['install_id'] == null) await save();
  }

  Future<void> save() => _file.write(
    jsonEncode({
      'install_id': installId,
      'handler': handlerId,
      'clock_skew_ms': clockSkew.inMilliseconds,
      'call_stack': callStack,
      'current': current?.toJson(),
      'history': [for (final m in history) m.toJson()],
    }),
  );

  Future<void> setClockSkew(Duration skew) async {
    clockSkew = skew;
    await save();
  }

  Future<void> setCallStack(String? stack) async {
    callStack = stack;
    await save();
  }

  Future<void> chooseHandler(String id) async {
    handlerId = id;
    await save();
  }

  /// Opens [mission]. Only one is open at a time.
  Future<void> open(Mission mission) async {
    if (current != null && current!.isOpen) {
      throw StateError('Mission ${current!.id} is still open');
    }
    current = mission;
    await save();
  }

  Future<void> update(Mission mission) async {
    current = mission;
    await save();
  }

  /// Files the finished [mission] in the history, which frees the slot for
  /// the next brief straight away.
  Future<void> close(Mission mission) async {
    current = null;
    history = [mission, ...history].take(historyLimit).toList();
    await save();
  }

  /// A saved mission, or null for one an older build wrote in a shape this
  /// one can't read.
  static Mission? _mission(Object? json) {
    if (json is! Map<String, Object?>) return null;
    try {
      return Mission.fromJson(json);
    } on Object {
      return null;
    }
  }

  String _newInstallId() {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    return List.generate(
      32,
      (_) => chars[_random.nextInt(chars.length)],
    ).join();
  }
}
