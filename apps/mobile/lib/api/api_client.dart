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

  /// `handlers_offline`, `rate_limited`, `daily_cap`, `brief_unclear`,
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

/// The handler heard it's done and filed the mission.
class TurnComplete extends TurnEvent {
  const TurnComplete();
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

/// Where to join a live call, and the short-lived token that lets this phone
/// into that one room.
class CallTicket {
  const CallTicket({
    required this.serverUrl,
    required this.participantToken,
    required this.stack,
  });

  final String serverUrl;
  final String participantToken;

  /// Which models the handler is speaking with on this call.
  final String stack;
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

  /// Turns what they typed into a dossier, in [handlerId]'s voice.
  Future<Dossier> brief({
    required String text,
    required String handlerId,
    required DateTime now,
    List<String> recentCodenames = const [],
  }) async {
    final http.Response response;
    try {
      response = await _http
          .post(
            Uri.parse('$base/missions/brief'),
            headers: _headers,
            body: jsonEncode({
              'text': text,
              'handler': handlerId,
              'now': now.toUtc().toIso8601String(),
              'recent_codenames': recentCodenames,
            }),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const ApiException('network');
    } on http.ClientException {
      throw const ApiException('network');
    }
    if (response.statusCode != 200) {
      throw ApiException.fromResponse(response.statusCode, response.body);
    }
    final json = jsonDecode(response.body) as Map<String, Object?>;
    return Dossier.fromJson(json['dossier'] as Map<String, Object?>);
  }

  /// Opens a live call: the Worker sends the handler into a room with the
  /// briefing and returns the way in. [stack] asks for particular models.
  Future<CallTicket> startCall({
    required String handlerId,
    required String rung,
    required Mission mission,
    required DateTime now,
    String? stack,
  }) async {
    final http.Response response;
    try {
      response = await _http
          .post(
            Uri.parse('$base/calls'),
            headers: _headers,
            body: jsonEncode({
              'handler': handlerId,
              'rung': rung,
              'now': now.toUtc().toIso8601String(),
              'mission': mission.toCallJson(),
              'stack': ?stack,
            }),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const ApiException('network');
    } on http.ClientException {
      throw const ApiException('network');
    }
    if (response.statusCode != 200) {
      throw ApiException.fromResponse(response.statusCode, response.body);
    }
    final json = jsonDecode(response.body) as Map<String, Object?>;
    return CallTicket(
      serverUrl: json['server_url'] as String,
      participantToken: json['participant_token'] as String,
      stack: json['stack'] as String? ?? '',
    );
  }

  /// Streams one handler turn on the call.
  Stream<TurnEvent> turn({
    required String handlerId,
    required String rung,
    required Mission mission,
    required List<CallLine> lines,
    required DateTime now,
    bool silent = false,
  }) async* {
    final request = http.Request('POST', Uri.parse('$base/missions/turn'))
      ..headers.addAll(_headers)
      ..body = jsonEncode({
        'handler': handlerId,
        'rung': rung,
        'now': now.toUtc().toIso8601String(),
        'mission': mission.toCallJson(),
        'messages': [for (final line in lines) line.toJson()],
        'silent': silent,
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
          case 'complete':
            yield const TurnComplete();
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
