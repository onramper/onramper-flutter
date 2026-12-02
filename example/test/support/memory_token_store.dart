import 'package:onramper_flutter_example/config/environments.dart';
import 'package:onramper_flutter_example/platform/session_token_store.dart';

/// In-memory stand-in for the Keychain token store.
class MemoryTokenStore implements SessionTokenStore {
  final tokens = <DemoEnvironment, String>{};

  @override
  Future<String?> read(DemoEnvironment environment) async =>
      tokens[environment];

  @override
  Future<void> save(DemoEnvironment environment, String token) async =>
      tokens[environment] = token;

  @override
  Future<void> remove(DemoEnvironment environment) async =>
      tokens.remove(environment);
}
