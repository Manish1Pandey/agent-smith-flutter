import 'dart:convert';

import 'package:flutter_lucia/flutter_lucia.dart';
import 'package:lucia_net/lucia_net.dart';

typedef Json = Map<String, dynamic>;

/// A message that can be shown to the learner as it is.
class Trouble implements Exception {
  const Trouble(this.text);
  final String text;
  @override
  String toString() => text;
}

String plainText(Object error) => error is Trouble ? error.text : 'Something went wrong. Reload the page and try again.';

/// Talks to the course server on this computer.
class Api {
  Api(String origin, {Transport? transport})
      : _net = Net(
          baseUrl: '$origin/api',
          transport: transport,
          headers: const {'X-AgentMaster': '1'},
          // A training may take five minutes, and a call that runs code must never be sent twice.
          timeout: const Duration(minutes: 10),
          deadline: const Duration(minutes: 10),
          retry: const RetryPolicy(times: 0),
        );

  final Net _net;

  Future<dynamic> call(String path, [Json? body]) async {
    try {
      return body == null ? await _net.get<dynamic>('/$path') : await _net.post<dynamic>('/$path', json: body);
    } on NetHttpError catch (error) {
      Object? detail;
      try {
        detail = (jsonDecode(error.body) as Json)['detail'];
      } catch (_) {}
      throw Trouble(detail is String ? detail : 'Something went wrong. Reload the page and try again.');
    } on NetOffline {
      throw const Trouble('AgentMaster is not running. Double-click start.command, then press the button again. Your code is still here.');
    } on NetError {
      throw const Trouble('Something went wrong. Reload the page and try again.');
    }
  }
}
