// These tests drive the plugin's native bridge (OnramperClient.forTesting,
// debugDispatch*), which is internal to the plugin.
// ignore_for_file: invalid_use_of_internal_member

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onramper_flutter/onramper_flutter.dart';
import 'package:onramper_flutter/src/platform/pigeon.g.dart';
import 'package:onramper_flutter_example/app/demo_controller.dart';
import 'package:onramper_flutter_example/app/session_token_service.dart';
import 'package:onramper_flutter_example/config/environments.dart';

import '../support/fake_host.dart';
import '../support/memory_token_store.dart';

const fullDefines = {
  'ONRAMPER_DEV_API_KEY': 'pk_test_dev',
  'ONRAMPER_DEV_CLIENT_ID': 'client_dev',
  'ONRAMPER_DEV_DEMO_AUTH_TOKEN': 'token_dev',
  'ONRAMPER_PROD_API_KEY': 'pk_prod',
  'ONRAMPER_PROD_CLIENT_ID': 'client_prod',
  'ONRAMPER_PROD_DEMO_AUTH_TOKEN': 'token_prod',
};

Future<void> settle() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class Rig {
  final journal = <String>[];
  final hosts = <FakeHost>[];
  final configs = <OnramperConfiguration>[];
  final clients = <OnramperClient>[];
  Completer<void>? mintGate;
  Object? mintError;
  int mints = 0;
  final emails = <String?>[];
  final tokens = <String>[];
  final tokenStore = MemoryTokenStore();
  final rejectedTokens = <String>{};
  TrustedLogin? trustedLogin;
  void Function(FakeHost host, int index)? prepareHost;

  DemoController build({Map<String, String> defines = fullDefines}) =>
      DemoController(
        defines: defines,
        tokenStore: tokenStore,
        onSdkLog: (_) {},
        mintSession: (env, {email}) async {
          mints++;
          emails.add(email);
          tokens.add(env.demoToken);
          if (rejectedTokens.contains(env.demoToken)) {
            throw const SessionTokenRejected();
          }
          await mintGate?.future;
          final error = mintError;
          if (error != null) throw error;
          return DemoSession(
              sessionId: 's-${env.environment.name}',
              sessionToken: 't',
              trustedLogin: email == null ? null : trustedLogin);
        },
        clientFactory: (config, onExpired) {
          final host = FakeHost(journal: journal, tag: 'h${hosts.length}');
          prepareHost?.call(host, hosts.length);
          hosts.add(host);
          configs.add(config);
          final client = OnramperClient.forTesting(
            configuration: config,
            hostApi: host,
            sessionExpirationHandler: onExpired,
          );
          clients.add(client);
          return client;
        },
      );
}

List<String> lines(DemoController c) =>
    c.eventLog.entries.map((e) => e.line).toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const stripeChannel = MethodChannel('onramper_flutter/stripe');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  // The native Stripe bridge is there unless a test removes this.
  setUp(() => messenger.setMockMethodCallHandler(stripeChannel, (_) async {
        return null;
      }));
  tearDown(() => messenger.setMockMethodCallHandler(stripeChannel, null));

  test('initializes with dark theme, debug logging and RN log lines', () async {
    final rig = Rig();
    final c = rig.build();
    expect(c.status, InitStatus.initializing);
    await settle();
    expect(c.status, InitStatus.ready);
    expect(c.client, same(rig.clients.single));
    expect(rig.configs.single.theme, OnramperTheme.dark);
    expect(rig.configs.single.logLevel, OnramperLogLevel.debug);
    expect(rig.configs.single.environment, OnramperEnvironment.development);
    expect(rig.configs.single.apiKey, 'pk_test_dev');
    expect(c.settledEnvironment, DemoEnvironment.development);
    expect(lines(c), [
      '[development] minting demo session…',
      'demo session minted',
      '[development] SDK initialized',
    ]);
    c.dispose();
  });

  test('missing .env keys surface as an init error without minting', () async {
    final rig = Rig();
    final c = rig.build(defines: const {});
    await settle();
    expect(c.status, InitStatus.error);
    expect(c.initError, contains('ONRAMPER_DEV_API_KEY'));
    expect(lines(c).last, startsWith('init failed: unknown — .env is missing'));
    expect(rig.mints, 0);
    c.dispose();
  });

  test('retry re-runs after a failure', () async {
    final rig = Rig()..mintError = StateError('boom');
    final c = rig.build();
    await settle();
    expect(c.status, InitStatus.error);
    expect(c.initError, 'unknown — boom');
    rig.mintError = null;
    c.retry();
    expect(c.status, InitStatus.initializing);
    expect(c.initError, isNull);
    await settle();
    expect(c.status, InitStatus.ready);
    c.dispose();
  });

  test('a run superseded while minting never creates a client', () async {
    final rig = Rig()..mintGate = Completer<void>();
    final c = rig.build();
    await settle();
    c.setDarkMode(false);
    rig.mintGate!.complete();
    await settle();
    expect(rig.clients.length, 1);
    expect(rig.configs.single.theme, OnramperTheme.light);
    expect(c.status, InitStatus.ready);
    c.dispose();
  });

  test(
      'a run superseded during initialize is disposed before the next client is configured',
      () async {
    final rig = Rig();
    final gate = Completer<void>();
    rig.prepareHost = (host, index) {
      if (index == 0) host.initializeGate = gate;
    };
    final c = rig.build();
    await settle();
    expect(c.status, InitStatus.initializing);
    expect(c.client, isNull);
    c.setDarkMode(false);
    await settle();
    expect(rig.journal.indexOf('h0.dispose'), greaterThanOrEqualTo(0));
    expect(rig.journal.indexOf('h0.dispose'),
        lessThan(rig.journal.indexOf('h1.configure')));
    gate.complete();
    await settle();
    expect(c.status, InitStatus.ready);
    expect(c.client, same(rig.clients[1]));
    c.dispose();
  });

  test(
      'switching environment signs out, re-initializes, and unlocks when settled',
      () async {
    final rig = Rig();
    final c = rig.build();
    await settle();
    final switching = c.switchEnvironment(DemoEnvironment.production);
    expect(c.isSwitching, isTrue);
    await switching;
    expect(c.client, isNull);
    await settle();
    expect(rig.hosts[0].signOutCalls, 1);
    expect(rig.configs.last.environment, OnramperEnvironment.production);
    expect(rig.configs.last.apiKey, 'pk_prod');
    expect(c.environment, DemoEnvironment.production);
    expect(c.isSwitching, isFalse);
    expect(lines(c), contains('switching environment → production'));
    expect(lines(c), contains('[production] SDK initialized'));
    c.dispose();
  });

  test('turns the Stripe checkout on before initialize', () async {
    final rig = Rig();
    final stripe = <MethodCall>[];
    messenger.setMockMethodCallHandler(stripeChannel, (call) async {
      stripe.add(call);
      rig.journal.add('stripe.${call.method}');
      return null;
    });
    final c = rig.build();
    await settle();
    expect(rig.journal, [
      'h0.configure',
      'stripe.enable',
      'stripe.setLinkSignInOverride',
      'h0.initialize',
    ]);
    expect(stripe.first.arguments, {
      'merchantIdentifier': 'merchant.com.onramper.stripe',
      'merchantName': null
    });

    await c.setStripeLinkSignIn(StripeLinkSignIn.afterPayment);
    expect(c.stripeLinkSignIn, StripeLinkSignIn.afterPayment);
    expect(stripe.last.arguments, 'after_payment');
    c.dispose();
  });

  test('without the Stripe bridge the demo initializes anyway', () async {
    messenger.setMockMethodCallHandler(stripeChannel, null);
    final rig = Rig();
    final c = rig.build();
    await settle();
    expect(c.status, InitStatus.ready);
    expect(
        lines(c), contains('Stripe checkout unavailable: configurationError'));
    c.dispose();
  });

  test('trusted login: apply signs out and re-mints with the email', () async {
    final rig = Rig()..trustedLogin = TrustedLogin.bound;
    final c = rig.build();
    await settle();
    expect(c.trustedLogin, isNull);

    await c.applyTrustedLoginEmail('  user@example.com ');
    await settle();
    expect(rig.hosts[0].signOutCalls, 1);
    expect(rig.emails, [null, 'user@example.com']);
    expect(c.trustedLoginEmail, 'user@example.com');
    expect(c.trustedLogin, TrustedLogin.bound);
    expect(c.client, same(rig.clients.last));
    expect(lines(c), contains('demo session minted, trusted login: bound'));
    expect(lines(c).any((l) => l.contains('user@example.com')), isFalse);

    await c.applyTrustedLoginEmail('');
    await settle();
    expect(rig.emails.last, isNull);
    expect(c.trustedLogin, isNull);
    c.dispose();
  });

  test('a token saved in Settings wins over the .env one', () async {
    final rig = Rig();
    rig.tokenStore.tokens[DemoEnvironment.development] = 'token_saved';
    final c = rig.build();
    await settle();
    expect(c.status, InitStatus.ready);
    expect(rig.tokens, ['token_saved']);
    c.dispose();
  });

  test('a rejected saved token falls back to the built-in one', () async {
    final rig = Rig()..rejectedTokens.add('token_stale');
    rig.tokenStore.tokens[DemoEnvironment.development] = 'token_stale';
    final c = rig.build();
    await settle();
    expect(c.status, InitStatus.ready);
    expect(rig.tokens, ['token_stale', 'token_dev']);
    expect(lines(c),
        contains('saved session token rejected, trying the built-in one'));
    c.dispose();
  });

  test('a rejected built-in token asks for a new one in Settings', () async {
    final rig = Rig()..rejectedTokens.add('token_dev');
    final c = rig.build();
    await settle();
    expect(c.status, InitStatus.error);
    expect(c.initError, contains('Update it in Settings'));
    expect(rig.tokens, ['token_dev']);
    c.dispose();
  });

  test('no session token anywhere is an init error without minting', () async {
    final rig = Rig();
    final c = rig.build(
        defines: {...fullDefines}..remove('ONRAMPER_DEV_DEMO_AUTH_TOKEN'));
    await settle();
    expect(c.status, InitStatus.error);
    expect(c.initError, contains('No session token for Development'));
    expect(rig.mints, 0);
    c.dispose();
  });

  test('changing the active environment token signs out and re-initializes',
      () async {
    final rig = Rig();
    final c = rig.build();
    await settle();

    await c.setSessionToken(DemoEnvironment.development, ' token_new ');
    await settle();
    expect(rig.tokenStore.tokens[DemoEnvironment.development], 'token_new');
    expect(rig.hosts[0].signOutCalls, 1);
    expect(rig.tokens, ['token_dev', 'token_new']);
    expect(c.client, same(rig.clients.last));
    expect(lines(c).any((l) => l.contains('token_new')), isFalse);

    // Removing it falls back to the .env token.
    await c.setSessionToken(DemoEnvironment.development, '');
    await settle();
    expect(rig.tokenStore.tokens, isEmpty);
    expect(rig.tokens.last, 'token_dev');
    c.dispose();
  });

  test('changing another environment token leaves the session alone', () async {
    final rig = Rig();
    final c = rig.build();
    await settle();
    await c.setSessionToken(DemoEnvironment.production, 'token_prod_new');
    await settle();
    expect(rig.tokenStore.tokens[DemoEnvironment.production], 'token_prod_new');
    expect(rig.mints, 1);
    expect(rig.hosts[0].signOutCalls, 0);
    c.dispose();
  });

  test('a sign-out failure is logged and the switch still happens', () async {
    final rig = Rig();
    rig.prepareHost = (host, index) {
      if (index == 0) {
        host.signOutError = const OnramperError(
          kind: OnramperErrorKind.networkError,
          message: 'offline',
          recoverable: true,
          userMessage: 'No connection',
        );
      }
    };
    final c = rig.build();
    await settle();
    await c.switchEnvironment(DemoEnvironment.production);
    await settle();
    expect(
        lines(c),
        contains(
            'sign out failed: networkError — No connection\nError code: FLUTTER-UNSPECIFIED'));
    expect(c.status, InitStatus.ready);
    expect(c.environment, DemoEnvironment.production);
    c.dispose();
  });

  test('switch unlocks when the new environment fails', () async {
    final rig = Rig();
    final devOnly = Map.of(fullDefines)
      ..removeWhere((k, _) => k.startsWith('ONRAMPER_PROD_'));
    final c = rig.build(defines: devOnly);
    await settle();
    await c.switchEnvironment(DemoEnvironment.production);
    await settle();
    expect(c.status, InitStatus.error);
    expect(c.settledEnvironment, DemoEnvironment.production);
    expect(c.isSwitching, isFalse);
    c.dispose();
  });

  test('clearLocalSessions signs out, resets, then re-initializes', () async {
    final rig = Rig();
    final c = rig.build();
    await settle();
    await c.clearLocalSessions();
    await settle();
    expect(
        rig.journal,
        containsAllInOrder([
          'h0.signOut',
          'h0.reset',
          'h0.dispose',
          'h1.configure',
          'h1.initialize'
        ]));
    expect(c.status, InitStatus.ready);
    c.dispose();
  });

  test('clearLocalSessions superseded by a theme change does not restart again',
      () async {
    final rig = Rig();
    final gate = Completer<void>();
    rig.prepareHost = (host, index) {
      if (index == 0) host.signOutGate = gate;
    };
    final c = rig.build();
    await settle();
    final clearing = c.clearLocalSessions();
    await settle();
    c.setDarkMode(false);
    gate.complete();
    await clearing;
    await settle();
    expect(rig.clients.length, 2);
    expect(rig.hosts[0].resetCalls, 0);
    expect(c.status, InitStatus.ready);
    expect(c.client, same(rig.clients[1]));
    c.dispose();
  });

  test('clearLocalSessions finishing after dispose starts nothing', () async {
    final rig = Rig();
    final gate = Completer<void>();
    rig.prepareHost = (host, index) {
      if (index == 0) host.signOutGate = gate;
    };
    final c = rig.build();
    await settle();
    final clearing = c.clearLocalSessions();
    await settle();
    c.dispose();
    gate.complete();
    await clearing;
    await settle();
    expect(rig.mints, 1);
  });

  test('clearLocalSessions throws without a client', () async {
    final c = Rig().build(defines: const {});
    await settle();
    expect(c.clearLocalSessions(), throwsStateError);
    c.dispose();
  });

  test('state, events and transaction id update the outcome', () async {
    final rig = Rig();
    final c = rig.build();
    await settle();
    final client = c.client!;

    client.debugDispatchStateChanged(
        OnramperStateDto(kind: OnramperStateKindDto.checkoutPreparing));
    client.debugDispatchEvent(
        CheckoutEventDto(kind: CheckoutEventKindDto.checkoutFinalized));
    await settle();
    expect(c.sdkState, OnramperStateKind.checkoutPreparing);
    expect(c.hasFinalizedCheckout, isTrue);
    expect(lines(c), contains('state → checkoutPreparing'));
    expect(lines(c), contains('finalized — transaction null'));

    client.onTransactionIdChanged('tx-1');
    expect(c.transactionId, 'tx-1');

    client.debugDispatchEvent(CheckoutEventDto(
        kind: CheckoutEventKindDto.completed, checkoutId: 'chk-1'));
    await settle();
    expect(c.completedCheckoutId, 'chk-1');
    expect(lines(c), contains('completed chk-1'));

    client.debugDispatchEvent(CheckoutEventDto(
      kind: CheckoutEventKindDto.failed,
      error: OnramperErrorDto(
        kind: OnramperErrorKindDto.paymentFailed,
        message: 'declined',
        userMessage: 'Card declined',
        supportCode: 'X',
        recoverable: true,
      ),
    ));
    await settle();
    expect(c.completedCheckoutId, isNull);
    expect(c.lastFailure, 'paymentFailed — Card declined\nError code: X');
    expect(lines(c), contains('failed paymentFailed — declined'));

    client.debugDispatchEvent(
        CheckoutEventDto(kind: CheckoutEventKindDto.paymentPending));
    await settle();
    expect(c.lastFailure, isNull);
    expect(lines(c).last,
        'Payment processing — track the transaction before starting another payment.');

    client.debugDispatchStateChanged(
        OnramperStateDto(kind: OnramperStateKindDto.ready));
    await settle();
    expect(c.hasFinalizedCheckout, isFalse);

    c.clearOutcome();
    expect(c.completedCheckoutId, isNull);
    expect(c.lastFailure, isNull);
    c.dispose();
  });

  test('session expiry mints a fresh session', () async {
    final rig = Rig();
    final c = rig.build();
    await settle();
    await c.client!.debugDispatchSessionExpired();
    await settle();
    expect(rig.mints, 2);
    expect(lines(c), contains('session expired — minting a new one'));
    c.dispose();
  });
}
