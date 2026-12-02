import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:onramper_flutter_example/app/session_token_service.dart';

void main() {
  test('a stalled create-session request times out with a readable error',
      () async {
    final stalled = MockClient((_) => Completer<http.Response>().future);
    await expectLater(
      SessionTokenService.fetch(
        authToken: 'token-1234',
        endpoint: 'https://example.invalid/create-session',
        client: stalled,
        timeout: const Duration(milliseconds: 10),
      ),
      throwsA(isA<HttpException>()
          .having((e) => e.message, 'message', contains('timed out'))),
    );
  });

  test('a rejected token asks for a new one in Settings', () async {
    for (final status in [401, 403]) {
      final rejected = MockClient(
          (_) async => http.Response('{"error":"unauthorized"}', status));
      await expectLater(
        SessionTokenService.fetch(
          authToken: 'token-1234',
          endpoint: 'https://example.invalid/create-session',
          client: rejected,
        ),
        throwsA(isA<SessionTokenRejected>()
            .having((e) => e.message, 'message', contains('Settings'))),
      );
    }
  });

  test('returns the minted session', () async {
    final ok = MockClient((_) async =>
        http.Response('{"sessionId":"s","sessionToken":"t"}', 201));
    final session = await SessionTokenService.fetch(
      authToken: 'token-1234',
      endpoint: 'https://example.invalid/create-session',
      client: ok,
    );
    expect(session.sessionId, 's');
    expect(session.sessionToken, 't');
    expect(session.trustedLogin, isNull);
  });

  test('sends a trusted-login email only when set, and reads the result',
      () async {
    final bodies = <Map<String, dynamic>>[];
    final ok = MockClient((r) async {
      bodies.add(jsonDecode(r.body) as Map<String, dynamic>);
      return http.Response(
          '{"sessionId":"s","sessionToken":"t","trustedLogin":"bound"}', 201);
    });
    Future<DemoSession> fetch(String? email) => SessionTokenService.fetch(
        authToken: 'token-1234',
        endpoint: 'https://example.invalid/create-session',
        client: ok,
        email: email);
    await fetch(null);
    await fetch('');
    final session = await fetch('user@example.com');
    expect(bodies.take(2).every((b) => !b.containsKey('email')), isTrue);
    expect(bodies.last['email'], 'user@example.com');
    expect(session.trustedLogin, TrustedLogin.bound);
  });
}
