import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../mission/mission.dart';
import 'sse.dart';

/// Every way a call to the Worker can fail, for the screens to show.
class ApiException implements Exception {
  const ApiException(this.code, {this.status, this.message});

  /// Reads the Worker's `{"error": code, "message": ...}` body.
  factory ApiException.fromResponse(int status, String body) {
    Map<String, Object?>? json;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, Object?>) json = decoded;
    } on FormatException {
      json = null;
    }
    return ApiException(
      json?['error'] as String? ?? 'http_$status',
      status: status,
      message: json?['message'] as String?,
    );
  }

  /// `handlers_offline`, `rate_limited`, `daily_cap`, `turn_failed`,
  /// `network` and so on.
  final String code;
  final int? status;
  final String? message;

  /// Something to show them, in the app's voice.
  String get friendly =>
      message ??
      switch (code) {
        'network' => "Can't reach HQ. Check your signal and try again.",
        _ => 'HQ fumbled that one. Try again.',
      };

  @override
  String toString() => 'ApiException($code, $status)';
}

sealed class TurnEvent {
  const TurnEvent();
}

/// More of the handler's line.
class TurnText extends TurnEvent {
  const TurnText(this.delta);

  final String delta;
}

/// Capture ended: the handler filed the mission.
class TurnMission extends TurnEvent {
  const TurnMission(this.mission);

  final FiledMission mission;
}

/// A check-in ended. [outcome] is `continuing`, `done` or `stood_down`.
class TurnEndCall extends TurnEvent {
  const TurnEndCall({required this.outcome, this.note = '', this.nextCheckIn});

  final String outcome;

  /// The handler's note for its next call.
  final String note;

  /// An extra call the handler agreed to on this one.
  final DateTime? nextCheckIn;
}

/// The final call closed the mission.
class TurnClose extends TurnEvent {
  const TurnClose({required this.success, this.debrief = ''});

  final bool success;
  final String debrief;
}

/// The line has finished.
class TurnDone extends TurnEvent {
  const TurnDone();
}

/// One line of the call, for the Worker's history.
class CallLine {
  const CallLine.agent(this.text) : fromHandler = false;
  const CallLine.handler(this.text) : fromHandler = true;

  final bool fromHandler;
  final String text;

  Map<String, Object?> toJson() => {
    'role': fromHandler ? 'handler' : 'agent',
    'text': text,
  };
}

/// The day21 Worker at `/day21/api/v1`. Every failure is an [ApiException].
class ApiClient {
  ApiClient({
    required this.base,
    required this.installId,
    http.Client? client,
    this.timeout = const Duration(seconds: 45),
  }) : _http = client ?? http.Client();

  final Uri base;
  final String Function() installId;
  final Duration timeout;
  final http.Client _http;

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    'X-Install-Id': installId(),
  };

  /// Streams one handler turn of a call at [stage]: `capture`, `check_in`
  /// or `final`.
  Stream<TurnEvent> turn({
    required String handlerId,
    required String stage,
    required List<CallLine> lines,
    required DateTime now,
    Mission? mission,
    List<String> recentTitles = const [],
    bool firstCall = false,
    bool userCalled = false,
    String purpose = '',
    bool knownSuccess = false,
    bool silent = false,
  }) async* {
    final request = http.Request('POST', Uri.parse('$base/missions/turn'))
      ..headers.addAll(_headers)
      ..body = jsonEncode({
        'handler': handlerId,
        'stage': stage,
        'now': now.toUtc().toIso8601String(),
        'messages': [for (final line in lines) line.toJson()],
        'silent': silent,
        if (mission == null) 'recent_titles': recentTitles,
        if (mission == null) 'first_call': firstCall,
        'mission': ?mission?.toCallJson(),
        if (stage == 'check_in') 'trigger': userCalled ? 'user' : 'scheduled',
        if (purpose.isNotEmpty) 'purpose': purpose,
        if (knownSuccess) 'known_outcome': 'success',
      });
    final http.StreamedResponse response;
    try {
      response = await _http.send(request).timeout(timeout);
    } on TimeoutException {
      throw const ApiException('network');
    } on http.ClientException {
      throw const ApiException('network');
    }
    if (response.statusCode != 200) {
      throw ApiException.fromResponse(
        response.statusCode,
        await response.stream.bytesToString(),
      );
    }
    var finished = false;
    try {
      await for (final message in parseSse(response.stream)) {
        final data = jsonDecode(message.data) as Map<String, Object?>;
        switch (message.event) {
          case 'text':
            yield TurnText(data['delta'] as String? ?? '');
          case 'mission':
            yield TurnMission(
              FiledMission.fromJson(data['mission'] as Map<String, Object?>),
            );
          case 'end_call':
            final next = data['next_check_in'];
            yield TurnEndCall(
              outcome: data['outcome'] as String? ?? 'continuing',
              note: data['note'] as String? ?? '',
              nextCheckIn: next is String ? DateTime.parse(next) : null,
            );
          case 'close':
            yield TurnClose(
              success: data['outcome'] == 'success',
              debrief: data['debrief'] as String? ?? '',
            );
          case 'done':
            finished = true;
            yield const TurnDone();
          case 'error':
            throw ApiException(
              data['code'] as String? ?? 'turn_failed',
              message: data['message'] as String?,
            );
        }
      }
    } on http.ClientException {
      throw const ApiException('network');
    }
    if (!finished) throw const ApiException('network');
  }
}
