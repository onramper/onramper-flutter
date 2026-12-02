# onramper_flutter_stripe

Stripe checkout (experimental) for [`onramper_flutter`](https://pub.dev/packages/onramper_flutter).

Adding this package installs the native Stripe checkout of OnramperSDK for iOS:
USD to USDC on Solana, Ethereum or Base, paid with Apple Pay, for customers in
the US outside New York, up to 100 USD per purchase before fees. It has no Dart
API of its own; `onramper_flutter` turns it on.

## Requirements

- `onramper_flutter` of the same version.
- **Swift Package Manager** (on by default from Flutter 3.44). This package has
  no CocoaPods podspec: with Swift Package Manager off, Flutter stops the build
  and says the plugin needs it.
- Xcode 26+, a physical iPhone, and the **Apple Pay** (a merchant ID set up
  with Stripe) and **App Attest** (`production` environment) capabilities.
- Stripe and Onramper must set the checkout up for your app first.

## Use

```yaml
dependencies:
  onramper_flutter: ^1.6.0
  onramper_flutter_stripe: ^1.6.0
```

```dart
await client.enableStripeCheckout(merchantIdentifier: 'merchant.com.example');
await client.initialize(sessionId: ..., sessionToken: ...);

final requirements = await client.getCheckoutRequirements(
  CheckoutIntentRequest(
    transactionData: ...,
    onlyOnramps: ['stripe'],
  ),
);
```

See [Stripe checkout](https://github.com/onramper/onramper-flutter/blob/master/doc/GETTING_STARTED.md#stripe-checkout-experimental)
for the flow, the events and the limits.

## Other Stripe libraries

Stripe's iOS SDK comes from Swift Package Manager, pinned to exactly the
version OnramperSDK for iOS uses (26.15.1 in 1.6.0). Swift Package Manager
allows one version of a package per app and resolves this pin for every app
that uses `onramper_flutter`, with or without this package. Another library
that brings Stripe's iOS SDK, such as `flutter_stripe`, must use the same
version, and using it together with this package is not supported yet.
