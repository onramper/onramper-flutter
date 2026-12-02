import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onramper_flutter/onramper_flutter.dart';

import 'onramper_client_test.dart' show FakeOnramperHostApi;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('onramper_flutter/stripe');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  OnramperClient client() => OnramperClient.forTesting(
        configuration: const OnramperConfiguration(apiKey: 'pk', clientId: 'c'),
        hostApi: FakeOnramperHostApi(),
      );

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('forwards both calls to the native Stripe bridge', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    final c = client();
    await c.enableStripeCheckout(merchantIdentifier: 'merchant.x');
    await c.setStripeLinkSignInOverride(StripeLinkSignIn.afterPayment);
    await c.setStripeLinkSignInOverride(null);
    expect(calls.map((c) => c.method),
        ['enable', 'setLinkSignInOverride', 'setLinkSignInOverride']);
    expect(calls.map((c) => c.arguments), [
      {'merchantIdentifier': 'merchant.x', 'merchantName': null},
      'after_payment',
      null,
    ]);
  });

  test(
      'without the Stripe bridge (CocoaPods) both calls throw configurationError',
      () async {
    final c = client();
    for (final call in [
      () => c.enableStripeCheckout(merchantIdentifier: 'merchant.x'),
      () => c.setStripeLinkSignInOverride(StripeLinkSignIn.beforePayment),
    ]) {
      await expectLater(
          call(),
          throwsA(isA<OnramperError>()
              .having(
                  (e) => e.kind, 'kind', OnramperErrorKind.configurationError)
              .having((e) => e.message, 'message',
                  contains('Swift Package Manager'))
              .having((e) => e.supportCode, 'supportCode',
                  'FLUTTER-STRIPE-NEEDS-SPM')));
    }
  });

  test('a disposed client throws clientDisposed', () async {
    final c = client();
    await c.dispose();
    await expectLater(
        c.enableStripeCheckout(merchantIdentifier: 'merchant.x'),
        throwsA(isA<OnramperError>()
            .having((e) => e.kind, 'kind', OnramperErrorKind.clientDisposed)));
  });
}
