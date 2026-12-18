# Changelog

All notable changes to this project are documented in this file.
This project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html)
and the [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) format.

## 1.6.1 — OnramperSDK for iOS 1.6.1

Bundles [OnramperSDK](https://github.com/onramper/onramper-ios) **v1.6.1**.
See [OnramperSDK for iOS 1.6.1](https://github.com/onramper/onramper-ios/releases/tag/v1.6.1).

### Added

- **Onramper can tell Flutter apps apart in its diagnostics.** The iOS SDK
  now sends this plugin's version with each checkout request (for example
  `flutter-1.6.1`). Nothing to configure, and no Dart API change. In the SDK's
  logs, `client.configured` carries the same `wrapper` value.

## 1.6.0 — Parity with OnramperSDK for iOS 1.6.0

Bundles [OnramperSDK](https://github.com/onramper/onramper-ios) **v1.6.0**
(previously v1.3.1). Versions 1.4.x and 1.5.0 of this plugin were not released
separately; their changes are included here.

### Before you upgrade

- **Xcode 26 or later is required.** The bundled iOS SDK is built with Xcode 26.
- **The plugin is now also a Swift package.** With Swift Package Manager on
  (the default from Flutter 3.44), Xcode downloads OnramperSDK from the public
  [onramper-ios](https://github.com/onramper/onramper-ios) package on the
  first build. With it off, `pod install` downloads it as before. Either way,
  rebuild after upgrading.
- **Stripe's iOS SDK version.** With Swift Package Manager on, the plugin
  includes Stripe's iOS SDK (exactly 26.15.1) for the Stripe checkout.
- **Hold your own modals and re-quotes while a checkout is running.** The SDK
  can now present its login sheet and the MoonPay, Coinbase or Stripe sheets
  invisibly while Buy spins. Your screen stays interactive, but it can't
  present its own sheet or modal until that sheet appears or closes, and a new
  `getCheckoutRequirements` call cancels the running checkout. Wait while
  `client.state.kind` is `authenticating`, `finalizing` or `rendering`, and
  for a Stripe checkout also while it is `paymentPending`.

### Added

- **Stripe checkout (experimental).** USD to USDC on Solana, Ethereum or Base,
  paid with Apple Pay, for customers in the US outside New York, up to 100 USD
  per purchase before fees. With Swift Package Manager on, add the Apple Pay
  and App Attest (`production`) capabilities, call
  `client.enableStripeCheckout(merchantIdentifier: ...)` once, and request
  `onlyOnramps: ['stripe']`. Stripe and Onramper must set it up for your app
  first. See
  [Stripe checkout](https://github.com/onramper/onramper-flutter/blob/master/doc/GETTING_STARTED.md#stripe-checkout-experimental).
- `OnramperClient.setStripeLinkSignInOverride` and `StripeLinkSignIn`: demo and
  QA override of the Link sign-in order. Production apps don't call it.

### Included from iOS SDK 1.4.0 to 1.6.0

- **1.4.0: Trusted partner login.** If your backend has already verified the
  user's email, add `user: { email }` to the signed
  `POST /v2/partners/{apiKey}/client-sessions` request. On Buy, the SDK signs
  the user in to OnramperID without the email code: in the best case with no
  login UI at all, otherwise with only the OnramperID "additional info" form.
  The response then carries `trustedLogin: "bound" | "unavailable"`. Onramper
  enables it per integration; until then, and on any failure, sign-in stays
  the normal flow. No app code changes. See
  [Backend session endpoint](https://github.com/onramper/onramper-flutter/blob/master/doc/BACKEND_SESSION_ENDPOINT.md#trusted-partner-login).
- **1.4.0: `signOut()` does more.** It also clears the OnramperID web session,
  so the next sign-in doesn't offer to continue as the previous user, and
  turns trusted login off for that client. When your app's signed-in user
  changes, call `signOut()`, then create and initialize a new client with a
  session minted for the new user.
- **1.4.0: Sign-in reliability.** The login sheet shows "Couldn't load
  sign-in" with Retry and Close when the OnramperID page can't load, closes
  when OnramperID ends sign-in with an error, and a stalled sign-in fails
  after 15 seconds instead of leaving Buy spinning.
- **1.4.1: Smoother MoonPay Apple Pay.** When MoonPay has no payment
  disclosures to show, Buy opens the native Apple Pay sheet directly. The
  checkout sheet stays invisible until MoonPay needs the user (for example
  3-D Secure) or there is a result to show. Coinbase Apple Pay also keeps its
  sheet invisible until needed.
- **1.5.0: Checkouts no longer fail after the SDK session's first refresh**
  (15 minutes after `initialize`).
- **1.6.0: Stripe checkout improvements.** Returning Link users sign in to
  Link before Apple Pay, the Link sign-in is kept for the app session
  (`reset()` keeps it, `signOut()` ends it), a declined card fails with
  `paymentFailed` and a clear message, and a region change after sign-in no
  longer fails the checkout.

### Fixed

- **The checkout button attaches to the screen that shows it.** It used to
  attach to the top-most presented view controller, which can be a sheet the
  SDK presents invisibly; a button mounted then could fail to present its own
  sheets.

### Example app

- **Stripe:** an onramp option with a preset (USD to USDC on Solana, 25 USD,
  Apple Pay, California), the Apple Pay total in the quote card, a Link
  sign-in order picker in Settings, and the Apple Pay merchant and App Attest
  `production` entitlements.
- Settings has a **Trusted partner login** email with "Apply & restart
  session" and the last result.
- Settings and the form are locked while a checkout is running.
- Settings has **Session endpoint tokens**: the demo endpoint's token is
  rotated, so testers can paste a newer one without a new build. It's kept in
  the Keychain and tried before the one built in from `.env`.

## 1.3.1 — Parity with OnramperSDK for iOS 1.3.1

Bundles [OnramperSDK](https://github.com/onramper/onramper-ios) **v1.3.1**
(previously v1.1.1). Versions 1.2.x and 1.3.0 of this plugin were not
released separately; their changes are included here.

### Before you upgrade

- **Handle the new enum values.** `OnramperStateKind`, `CheckoutEventKind`
  and `OnramperErrorKind` gained values (below). An exhaustive `switch`
  without a `default` stops compiling until you handle them. Treat
  `paymentPending` as neither success nor failure.
- **Previously signed-in users sign in to OnramperID once more.** The native
  SDK now stores credentials per environment and removes the old shared
  entries on first launch.
- **Run `pod install` and rebuild.** A Dart-only update cannot replace the
  bundled iOS SDK.
- **Catch operational failures as `OnramperError`.** Migrate catches of
  `PlatformException` to `OnramperError` for SDK/bridge failures from
  `initialize`, `getCheckoutRequirements`, `reset`, `signOut`,
  `cancelPreparedIntent`, `sdkVersion` and `dispose`. SDK DTO errors keep
  their kinds. Native `not_configured`, `not_initialized` and
  `missing_response` map to `notConfigured`, `notInitialized` and
  `missingResponse`; other `PlatformException`s and `MissingPluginException`s
  map to `platformFailure`. `notConfigured`, `missingResponse` and
  `platformFailure` are new Dart-only enum cases: update exhaustive switches.
  Programming errors propagate unchanged. Public method signatures are unchanged.
- **Update manually constructed finalize responses.**
  `CheckoutFinalizeResponse(...)` now requires `onramperTransactionId`;
  supply it in application code and fixtures as well as the existing
  `headlessCheckoutId` and `headlessCheckoutData` arguments.

### Included from iOS SDK 1.2.0 – 1.3.1

- **1.2.0 — User-field prefill.** `getCheckoutRequirements(request, prefill:
  OnramperUserPrefill(...))` pre-populates OnramperID screens. It's
  best-effort and enabled per integration. Pass `email` only when you're sure
  it's the sign-in address: a mismatch drops the whole prefill.
- **1.2.1 — Transaction id.** `OnramperClient.currentTransactionId` (also on
  `CheckoutFinalizeResponse.onramperTransactionId`) is Onramper's durable id
  for the transaction. Store it and quote it to support; it's distinct from
  the per-attempt checkout id. It's cleared by a new checkout and by
  `reset()`.
- **1.2.2 — Session reliability.** Improved SDK session initialization and
  refresh. No API change.
- **1.3.0 — MoonPay Apple Pay.** The checkout button runs MoonPay's checkout
  (guest checkout or onboarding, 3-D Secure, required payment disclosures)
  with nothing to integrate. Disclosures can't be hidden.
- **1.3.0 — Pending payments.** An accepted but unsettled payment ends in
  `OnramperStateKind.paymentPending` / `CheckoutEventKind.paymentPending`
  instead of `completed`.
- **1.3.0 — Customer-facing errors.** `OnramperError.userMessage` (safe to
  show) and `supportCode` (safe to show next to it; matches logs). New kinds:
  - `paymentFailed`: the provider confirmed failure.
  - `providerFailed`: the outcome is unknown, so check before retrying.
  - `applePayNotConfigured`.

  The native failure screen's **Try Again** starts a fresh checkout.
- **1.3.0 — New events:** `challengeStarted`, `challengeCompleted` (3-D
  Secure) and `customerOnboardingRequired`. These report progress, not
  payment completion.
- **1.3.0 — Structured, sanitized logging.** `OnramperConfiguration.logHandler`
  receives `OnramperLogRecord`s (`timestamp`, `level`, `category`, `event`,
  `context`, `message`); Console output is kept. Provider messages get only
  best-effort redaction, so treat exported logs as possibly containing
  personal data. Logging is still off by default.
- **1.3.0 — Provider metadata.** `QuoteResponse.providerContext`
  (`ProviderJSONValue`) and `PaymentDisclosure` (`QuoteResponse.paymentDisclosures`).
  Most integrations can ignore them; don't log them.
- **1.3.0 — Credential isolation.** Credentials no longer carry over between
  environments.
- **1.3.1 — SDK version.** `await OnramperClient.sdkVersion()`.

### Flutter API additions

- `OnramperUserPrefill`; `getCheckoutRequirements(..., prefill:)`
- `OnramperClient.currentTransactionId` (notifies listeners)
- `OnramperClient.sdkVersion()` and `OnramperClient.wrapperVersion`
- `OnramperConfiguration.logHandler`, `isEventLoggingEnabled`,
  `isEventConsoleLoggingEnabled` (both default `false`)
- `OnramperLogRecord`, `OnramperLogHandler`, `ProviderJSONValue`,
  `PaymentDisclosure`
- `OnramperError.userMessage`, `OnramperError.supportCode`
- Nullable `OnramperError.cause` (`Object?`), `stackTrace` (`StackTrace?`) and
  `platformCode` (`String?`) diagnostics. The original exception (including
  native details) is retained via `cause`, and the original stack is preserved.
  `platformCode` is synthesized as `missing_plugin` for `MissingPluginException`;
  otherwise it retains the original platform exception code when available.
  These diagnostics are not safe end-user copy.

### Wrapper fixes

- **Awaitable setup.** Construction starts configuration exactly once.
  `initialize` and setup-dependent calls await the stored setup internally.
  Setup failures are retained and thrown by dependent methods without an
  unhandled configure future. Initialize once per client for normal startup.
- **Cleanup after failures.** `dispose()` waits for pending setup and attempts
  native cleanup even if setup failed. Repeated calls share one future and its
  success or failure, with no duplicate cleanup. Both stream closes are initiated
  without waiting for paused subscribers; `super.dispose()` always runs even if
  native cleanup fails. Platform failures are normalized to `OnramperError`.
- **Self-sizing checkout button.** The native button reports its content
  height (Buy button, ToS text, payment disclosures) and the platform view
  resizes to match. `OnramperNativeCheckoutButton.height` is deprecated and
  now acts only as a minimum. A new `buttonHandle` now creates a new native
  view instead of keeping the previous quote's button.
- **ToS text is rendered once, natively.** `OnramperCheckoutButton` no longer
  adds Dart ToS lines under the native button, which shows the consent
  sentence itself. `CheckoutButtonStyle.tosStyle` / `tosLinkStyle` and
  `OnramperCheckoutButton.onLinkTap` are deprecated and have no effect; the
  plugin no longer depends on `url_launcher`.
- **Superseded preparations are released.** A new `getCheckoutRequirements`,
  `reset()` or `signOut()` invalidates earlier unshown buttons. A superseded
  in-flight call throws `OnramperError` with kind `intentInvalidated`; ignore
  it when waiting for the latest quote. Expired (5 min) or invalidated
  handles render nothing.
- **Checkout button follows the configured theme.** With
  `OnramperTheme.light` or `.dark`, the embedded button (including its ToS
  text) renders in that theme even when the device appearance differs, so a
  light app on a dark-mode phone no longer shows white text on white.
  `OnramperTheme.system` still follows the device. Set the theme to match
  your app.
- **Safe after `dispose()`.** Setup-dependent methods throw `OnramperErrorKind.clientDisposed`;
  `reset()`, `signOut()` and `cancelPreparedIntent()` do nothing, and late
  native callbacks are ignored. Disposing an older client no longer detaches
  or tears down a client created after it.
- Podspec license corrected to Apache-2.0.

### Example app

- Pending payments are shown separately; errors show `userMessage` and the
  support code.
- Shows plugin and SDK versions and the current transaction id.
- **Prefill (optional)** form and automatic quotes. Purchase-form edits
  disable checkout immediately while text edits settle, then refresh the
  quote after a short typing debounce.
- Development / Production selector with separate credentials and demo
  session endpoints, missing-key feedback, and client rebuild on switching.
  Includes crypto, amount, wallet, fiat, country/state and onramp controls,
  plus a dark-mode switch that rebuilds the client with the selected theme.
- **Transaction complete** / **Payment processing** status panels with
  selectable transaction information. **Reset** clears the current checkout
  and requests a fresh quote; track pending payments before another payment.
- **Settings → Diagnostic logs** with a Save SDK logs switch, file previews,
  sharing, and deletion. The demo uses the SDK's debug log level.

## 1.1.2 — License correction

### Changed

- License updated from MIT to **Apache License 2.0** to match the
  React Native wrapper and the bundled `OnramperSDK` iOS framework.
- Added `NOTICE` file attributing `OnramperSDK` (Copyright 2026
  Onramper Technologies B.V.) per Apache 2.0 redistribution terms.

## 1.1.1 — Mandatory security update

Bumps the bundled [OnramperSDK](https://github.com/onramper/onramper-ios) to v1.1.1. The upstream release notes describe this as required for continued operation of existing partner integrations, following a security enhancement in the headless-service backend.

### Changed

- `ios/onramper_flutter.podspec` — pinned to OnramperSDK v1.1.1 (asset id `492870955`, sha256 `88235fa50561422ba3276f8008ff0a2229cff760f75f36f3f424ff5f26e2b2e2`).

### Plugin surface

Unchanged. The v1.1.1 SDK adds a new `EncryptedPayload` type carried on internal `CheckoutFinalizeRequest` / `CheckoutIntentResponse` structs — neither is constructed or read by the plugin bridge, so no consumer-visible API changes.

## 1.1.0 — Initial public release

First tagged release. Bundles [OnramperSDK](https://github.com/onramper/onramper-ios) v1.1.0.

### Added

- `OnramperClient` — configure → initialize → getCheckoutRequirements → observe, backed by both a `ChangeNotifier` and broadcast streams.
- `OnramperCheckoutButton` widget — embeds the native SwiftUI checkout button via a Flutter platform view. Handles OnramperID login, requirement completion, finalize, and payment presentation entirely inside the native SDK.
- `OnramperClient.getCheckoutRequirements(request, buttonStyle:)` — optional per-intent styling (`backgroundColor`, `foregroundColor`, `borderRadius`) forwarded to the native button.
- `OnramperClient.signOut()` — clears cached OnramperID tokens while preserving the partner session.
- `OnramperClient.cancelPreparedIntent(handle)` — drops a specific stored native button by handle.
- `CheckoutRequirementKind.reverification` — surfaces provider-driven email/phone re-verification requirements.
- Provider-lifecycle events: `checkoutCancelled`, `providerReady`, `paymentAuthorized`, `paymentProcessing`, `paymentCancelled`, `providerError` (with `providerReason` string).
- `CheckoutFinalizeResponse` payload on `checkoutFinalized` events for consumers that need the full finalize response (payment URL, render type, payment type, headless checkout id).
- `OnramperErrorKind.securityTrustFailed` with `host` payload — distinct from `unrecoverable` for cert-pinning failures.
- `AmountLimitRequirement.amountLimitSatisfied` — boolean signal for "no consumer action needed".
- Native SDK is fetched from a pinned release of `onramper/onramper-ios` at `pod install` time, sha256-verified. Removes the previously-vendored ~19 MB Git-LFS xcframework from the repo.

### Requirements

- Flutter 3.22+, Dart 3.4+
- iOS 16+ deployment target, App Attest capability, physical device for testing
- Export `ONRAMPER_IOS_READ_TOKEN` or `GITHUB_TOKEN` at `pod install` time to raise GitHub's anonymous rate limit from 60 to 5,000 requests/hour (optional)
