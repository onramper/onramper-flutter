import 'package:flutter/services.dart';

import '../config/environments.dart';

/// Per-environment bearer token for the demo session endpoint. The endpoint
/// rotates it, so testers paste the current value in Settings instead of
/// building it in. Never log the value.
abstract class SessionTokenStore {
  Future<String?> read(DemoEnvironment environment);
  Future<void> save(DemoEnvironment environment, String token);
  Future<void> remove(DemoEnvironment environment);
}

/// Keeps the tokens in this device's Keychain (no iCloud sync) through a
/// MethodChannel registered in `AppDelegate.swift`.
class KeychainSessionTokenStore implements SessionTokenStore {
  const KeychainSessionTokenStore();

  static const _channel =
      MethodChannel('onramper_flutter_example/session_tokens');

  @override
  Future<String?> read(DemoEnvironment environment) =>
      _channel.invokeMethod<String>('read', {'environment': environment.name});

  @override
  Future<void> save(DemoEnvironment environment, String token) =>
      _channel.invokeMethod<void>(
          'save', {'environment': environment.name, 'token': token});

  @override
  Future<void> remove(DemoEnvironment environment) =>
      _channel.invokeMethod<void>('remove', {'environment': environment.name});
}

/// `••••6be0`, so a tester can tell which token is set without revealing it.
String maskToken(String token) =>
    '••••${token.length <= 4 ? '' : token.substring(token.length - 4)}';
