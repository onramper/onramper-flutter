# onramper_flutter

[![CI](https://github.com/onramper/onramper-flutter/actions/workflows/ci.yml/badge.svg)](https://github.com/onramper/onramper-flutter/actions/workflows/ci.yml)
[![iOS tests](https://github.com/onramper/onramper-flutter/actions/workflows/ios-tests.yml/badge.svg)](https://github.com/onramper/onramper-flutter/actions/workflows/ios-tests.yml)

Official Flutter plugin for the [Onramper](https://onramper.com) crypto on-ramp. Create a client, await `initialize`, call `getCheckoutRequirements`, and render a native checkout button. Configuration starts automatically in the constructor. No PII, no checkout UI, no auth plumbing to maintain.

**iOS-only**, requires iOS 16+ and Apple's App Attest capability. The native button renders an empty `SizedBox` on Android; unsupported platform calls surface as `OnramperErrorKind.platformFailure`.

## Contents

- [Versioning](#versioning)
- [Requirements](#requirements)
- [Install](#install)
- [Quick start](#quick-start)
- [Events + errors](#events--errors)
- [Documentation](#documentation)

## Versioning

`onramper_flutter` embeds an `OnramperSDK` (iOS) release with the same major.minor. The patch number is the plugin's own: a fix in this plugin alone ships as the next patch, so `1.6.2` may embed `OnramperSDK` 1.6.1, and a normal `^1.6.1` constraint picks it up. Each [CHANGELOG](https://github.com/onramper/onramper-flutter/blob/master/CHANGELOG.md) entry and the table below name the iOS SDK each version embeds; at runtime, `await OnramperClient.sdkVersion()` does, and `OnramperClient.wrapperVersion` is the plugin's own version.

A minor release can add a value to an enum such as `OnramperErrorKind`, `CheckoutEventKind` or `OnramperStateKind`. Give `switch` statements over them a `default` case; the CHANGELOG lists new values.

### Compatibility matrix

Newest first. Earlier releases are described in the CHANGELOG.

<!-- compatibility-matrix:start -->
| Wrapper version | Core SDK version | iOS minimum | Headless API | Stripe iOS SDK |
| -- | -- | -- | -- | -- |
| 1.6.1 | 1.6.1 | 16.0 | v1, v2 (Stripe) | 26.15.1 |
| 1.6.0 | 1.6.0 | 16.0 | v1, v2 (Stripe) | 26.15.1 |
| 1.3.1 | 1.3.1 | 16.0 | v1 | — |
<!-- compatibility-matrix:end -->

*Core SDK version*: the `OnramperSDK` (iOS) release inside. *iOS minimum*: the deployment target the plugin requires. *Headless API*: the Onramper Headless API majors the iOS SDK calls (`/headless/v1`; the Stripe checkout also uses `/headless/v2`). *Stripe iOS SDK*: the exact Stripe version the [Stripe checkout](https://github.com/onramper/onramper-flutter/blob/master/doc/GETTING_STARTED.md#stripe-checkout-experimental) brings with Swift Package Manager on.

## Requirements

- Flutter 3.22+, Dart 3.4+. Xcode 26+.
- iOS 16+ deployment target.
- With Swift Package Manager on (the default from Flutter 3.44), the plugin is a Swift package and Xcode downloads OnramperSDK from [onramper-ios](https://github.com/onramper/onramper-ios). With it off, `pod install` downloads it.
- **App Attest capability** enabled on the Runner target with a `Runner.entitlements` file setting `com.apple.developer.devicecheck.appattest-environment` to `development` (debug) or `production` (release).
- **Real device** for testing. App Attest is not available on the iOS Simulator; attempting to initialize on a simulator surfaces as `OnramperError(kind: attestationFailed)`.
- Your app's **bundle identifier registered with Onramper**. Unregistered bundles are rejected server-side with `attestationFailed`.

## Install

The experimental Stripe checkout is included and off until you turn it on (Swift Package Manager only); see [Stripe checkout](https://github.com/onramper/onramper-flutter/blob/master/doc/GETTING_STARTED.md#stripe-checkout-experimental).

```yaml
dependencies:
  onramper_flutter: ^1.6.1
```

Or pin a specific tag (useful for preview releases before they reach pub.dev):

```yaml
dependencies:
  onramper_flutter:
    git:
      url: https://github.com/onramper/onramper-flutter.git
      ref: v1.6.1
```

Then:

```bash
flutter pub get
cd ios && pod install
```

The `pod install` step downloads the pinned `OnramperSDK.xcframework` from the [`onramper/onramper-ios`](https://github.com/onramper/onramper-ios) release into `ios/Frameworks/` and links it into the Runner project. The download is sha256-verified against the checksum baked into the podspec, so a corrupted or unexpected binary fails install.

`onramper-ios` is a public repository — no GitHub authentication is required. If you're behind a corporate proxy or hit anonymous rate limits (60/hour), export `ONRAMPER_IOS_READ_TOKEN` (or `GITHUB_TOKEN`, or run `gh auth login`) — the podspec will pick any of them up transparently.

## Quick start

```dart
import 'package:onramper_flutter/onramper_flutter.dart';

// 1) Create one client per app session.
final client = OnramperClient(
  configuration: const OnramperConfiguration(
    apiKey: 'pk_live_...',
    clientId: 'YOUR_ONRAMPER_ID_CLIENT_ID',
    environment: OnramperEnvironment.production,
  ),
  // Called when the native SDK's silent refresh has been exhausted and a
  // brand-new (sessionId, sessionToken) pair is required. Call your backend;
  // never embed long-lived secrets in the app.
  sessionExpirationHandler: () async {
    final pair = await yourBackend.mintOnramperSession();
    return SessionCredentials(
      sessionId: pair.sessionId,
      sessionToken: pair.sessionToken,
    );
  },
);

// 2) Bootstrap (App Attest + DPoP handshake).
final pair = await yourBackend.mintOnramperSession();
await client.initialize(
  sessionId: pair.sessionId,
  sessionToken: pair.sessionToken,
);

// 3) Prepare a checkout intent.
final requirements = await client.getCheckoutRequirements(
  CheckoutIntentRequest(
    transactionData: OnramperTransactionData(
      source: 'usd',
      destination: 'btc',
      amount: 100,
      type: TransactionType.buy,
      paymentMethod: 'applepay',
      country: 'us',
      subdivision: 'us-ca',
      wallet: WalletInfo(network: 'bitcoin', address: 'bc1q...'),
    ),
  ),
  // Optional: values you already know, to pre-populate OnramperID sign-in.
  // Pass `email` only if you're sure it's the address the user signs in with.
  prefill: const OnramperUserPrefill(firstName: 'Ada', lastName: 'Lovelace'),
  // Optional: style the native button. Omit to use the SDK default.
  buttonStyle: const CheckoutButtonStyle(
    backgroundColor: Color(0xFF0050FF),
    borderRadius: 24,
  ),
);

// 4) Render the button. Tap → login → finalize → payment — all native. The
//    button sizes itself to its content (ToS text, payment disclosures).
OnramperCheckoutButton(requirements: requirements)

// 5) After finalize, store the transaction id and quote it to support.
final transactionId = client.currentTransactionId;
```

The constructor starts native configuration exactly once and stores the setup future. `initialize()` and other setup-dependent calls await it internally; no separate `configure()` call or delay is needed. A setup failure is retained and thrown by dependent methods, without an unhandled configuration future. Call and await `initialize()` once per client for normal startup, before requesting a checkout; awaiting setup does not initialize a session for you.

See [`example/`](https://github.com/onramper/onramper-flutter/tree/master/example) for a runnable app that wires all four steps end-to-end.

## Events + errors

Observe events via `client.events`, state via `client.state` / `client.stateStream`, and native error callbacks via `client.lastError`. State and error updates also notify `ChangeNotifier` listeners — `AnimatedBuilder(animation: client, ...)` works. Catch public method failures from their returned futures; do not rely on `lastError` to report setup or bridge failures.

Terminal outcomes:
- `CheckoutEventKind.completed` — happy path; `event.checkoutId` populated.
- `CheckoutEventKind.paymentPending` — the payment was accepted but hasn't settled. Show a "processing" state and track `client.currentTransactionId` through your backend and webhooks. Don't start another payment because one is pending.
- `CheckoutEventKind.failed` — `event.error` carries a typed `OnramperError`.

```dart
client.events.listen((event) {
  switch (event.kind) {
    case CheckoutEventKind.completed:
      showSuccess(client.currentTransactionId);
    case CheckoutEventKind.paymentPending:
      showProcessing(client.currentTransactionId);
    case CheckoutEventKind.failed:
      final e = event.error!;
      showError('${e.userMessage}\nError code: ${e.supportCode}');
    default:
      break;
  }
});
```

Provider-lifecycle events (`checkoutCancelled`, `providerReady`, `paymentAuthorized`, `paymentProcessing`, `paymentCancelled`, `providerError`, `challengeStarted`, `challengeCompleted`, `customerOnboardingRequired`) surface everything the underlying provider emits — not every provider emits every one. They report progress, not payment completion.

Errors are typed by `OnramperErrorKind` with structured payloads (`minAmount`, `maxAmount`, `retryAfterSeconds`, `field`, `host`, `debugInfo`, etc.). Every error carries `userMessage` (safe to show users) and `supportCode` (safe to show next to it; quote it to support). Operational SDK/bridge failures throw `OnramperError`, including setup failures and failures from `sdkVersion()` or `dispose()`; programming errors propagate unchanged. Bridge kinds include `notConfigured`, `notInitialized`, `missingResponse` and `platformFailure`. Nullable `cause`, `stackTrace` and `platformCode` preserve diagnostics and the original stack; they are not safe end-user copy. If you call `getCheckoutRequirements` again while an earlier call is in flight, the earlier call throws `intentInvalidated`; ignore it. See the [full error table in the integration guide](https://github.com/onramper/onramper-flutter/blob/master/integration-guide-flutter.md#8-error-handling).

`dispose()` waits for pending setup and attempts cleanup even after setup failure. Repeated calls share one future and its success or failure; cleanup runs once. Both stream closes are initiated without waiting for paused subscribers, and notifier disposal always runs even if native cleanup fails. Await the returned future and handle operational failures as `OnramperError`.

For diagnostics, pass `logHandler` to `OnramperConfiguration` to receive structured SDK log records, and use `OnramperClient.wrapperVersion` / `await OnramperClient.sdkVersion()` on support screens.

## Documentation

- [Integration guide](https://github.com/onramper/onramper-flutter/blob/master/integration-guide-flutter.md) — end-to-end walkthrough including App Attest setup, error handling, theming, and troubleshooting.
- [Backend session endpoint](https://github.com/onramper/onramper-flutter/blob/master/doc/BACKEND_SESSION_ENDPOINT.md) — reference implementation of the server-side call that mints `(sessionId, sessionToken)` pairs for `initialize` and `sessionExpirationHandler`.
- [CHANGELOG](https://github.com/onramper/onramper-flutter/blob/master/CHANGELOG.md) — release notes.
- [Contributing](https://github.com/onramper/onramper-flutter/blob/master/CONTRIBUTING.md) — for maintainers: the Public API snapshot, versions and releases.

## License

Apache 2.0. See [`LICENSE`](LICENSE).
