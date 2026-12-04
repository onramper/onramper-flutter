# onramper_flutter — example app

A minimal Flutter app demonstrating the full `onramper_flutter` plugin integration:
construct client (configuration starts automatically) → await initialize →
getCheckoutRequirements → OnramperCheckoutButton. Initialize once per client;
setup is awaited internally.

## Running the example

Prerequisites: real iOS device, Xcode 26+, bundle ID registered with Onramper.
To sign with your own Apple team, change the Apple Pay merchant ID in
`ios/Runner/Runner.entitlements` and `stripeMerchantId` in
`lib/config/catalog.dart` to yours, or remove the Apple Pay entitlement (the
Stripe checkout then won't run).

```bash
cd example
flutter pub get
# Copy the env template and fill in your credentials:
cp .env.example .env
flutter run --dart-define-from-file=.env --release
```

Use `--release` (not `--debug`) — the Flutter debug overlay renders over the native
`WKWebView` and can obscure the payment sheet.

## What it covers

- Wiring `sessionExpirationHandler` to a demo session service
- Observing `client.events` in real time, with pending payments shown separately
  from completion and failures shown as `userMessage` + support code
- Rendering the self-sizing `OnramperCheckoutButton`
- Layout and behaviour match the React Native example app
  (`onramper-react-native/example`): one **Buy Crypto** screen plus a
  **Settings** sheet (⚙︎ in the header)
- **Live quotes:** any change to the form re-runs `getCheckoutRequirements`
  (400 ms after typing stops); a response for older inputs is dropped. If the
  SDK fails before checkout is finalized, **Get a new quote** replaces the
  checkout button
- **Crypto** tiles (BTC / ETH / SOL / USDC on Solana) with predefined demo
  wallets, editable **wallet** and **amount**, **USD / EUR / GBP**, **Apple
  Pay / Revolut Pay**, and an **Onramp** filter (Any, MoonPay, Paybis,
  Coinbase Pay, Stripe → `onlyOnramps`)
- **Stripe checkout:** the app calls `enableStripeCheckout` before
  `initialize`. Picking **Stripe** sets the only
  route it supports (USD to USDC on Solana, 25 USD, Apple Pay, California); the
  quote card shows the Apple Pay total. It needs the Apple Pay merchant
  `merchant.com.onramper.stripe` on the app ID, Stripe's set-up for the bundle
  ID, and a physical iPhone
- **Settings → Stripe Link sign-in:** Partner (Onramper's setting), Link first
  or Apple Pay first (`setStripeLinkSignInOverride`)
- **Settings → Trusted partner login:** an email sent as `user.email` when the
  demo session is minted; **Apply & restart session** signs out and
  re-initializes, and the result (bound / unavailable / off) is shown
- Settings and the form are locked while a checkout is running, and the form
  also while a payment is pending
- **Override country and state** (off by default — the backend infers them);
  US/ES/NL/GR, with a US state picker
- **Prefill** (collapsed, off by default): first/last name, phone, and an
  optional email; the header shows which fields are sent
- **Reset** (`client.reset()`) and **Log out** (`client.signOut()`)
- Status boxes for **Payment processing**, **Transaction complete**, the
  **Onramper transaction ID**, and errors (initialization, quote, action,
  checkout)
- **Settings → Session endpoint tokens:** the demo endpoint's bearer token is
  rotated. The app tries a token pasted here first (kept in the Keychain on
  this device), then the one built in from `.env`, so a rotation needs no new
  build. A rejected token shows "Session token rejected (likely rotated)"
- **Settings → Environment** (Development / Production, default Development):
  signs out, then re-initializes against the selected environment. Each uses
  its own `.env` keys (`ONRAMPER_DEV_*` / `ONRAMPER_PROD_*`, see
  `.env.example`); missing keys show as an initialization error. Legacy
  unprefixed `ONRAMPER_API_KEY`, `ONRAMPER_CLIENT_ID` and
  `ONRAMPER_DEMO_AUTH_TOKEN` are fallback values for Development only
- **Settings → Clear local sessions:** sign out, reset, and re-initialize
  with a fresh demo session
- **Settings → Dark mode** (on by default): app theme plus
  `OnramperTheme.dark`/`.light` for the SDK (re-initializes)
- **Settings → Diagnostic logs:** SDK records (`logLevel: debug`) are written
  to daily UTC files `onramper-sdk-YYYY-MM-DD.log` in Application Support
  (excluded from backup), kept for 7 days / 5 MB. Turn **Save SDK logs** off to
  stop writing (remembered across launches). Preview, share (system share
  sheet) or delete all. Logs may contain personal information
- **Settings → SDK events:** in-memory list of what the demo did and saw
  (init steps, state changes, quotes, checkout events)
- **Settings → About:** plugin and SDK versions, environment, bundle ID and
  team ID (useful for App Attest allowlist checks)

`pubspec.yaml` points `onramper_flutter` at this checkout through
`dependency_overrides` so the app always runs the local plugin code. The overrides are removed when a release is published.

The app builds with Swift Package Manager (Flutter 3.44+). Flutter adds a
reference to the plugin's Swift package to the example's Xcode project; ours
points at `ios/onramper_flutter/Sources` instead of the package, because Xcode
rejects the package reference when the repository folder isn't named
`onramper_flutter`. Keep it that way.

For the full integration walkthrough, see the
[integration guide](https://github.com/onramper/onramper-flutter/blob/master/integration-guide-flutter.md).
