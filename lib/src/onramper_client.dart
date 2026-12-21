import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart'
    show MethodChannel, MissingPluginException, PlatformException;
// Flutter's foundation exports `internal` only from 3.35; the plugin supports 3.22.
// ignore: unnecessary_import
import 'package:meta/meta.dart' show internal;

import 'models/configuration.dart';
import 'models/errors.dart';
import 'models/events.dart';
import 'models/log_record.dart';
import 'models/prefill.dart';
import 'models/requirements.dart';
import 'models/state.dart';
import 'models/stripe.dart';
import 'platform/pigeon.g.dart';
import 'widget/checkout_button_style.dart';

/// Callback invoked by the SDK when the native session token has expired and
/// a fresh [SessionCredentials] pair must be fetched from the partner backend.
///
/// Implementations should perform whatever auth-handshake the integrator's
/// backend requires and return the new credentials. Throwing from this handler
/// is treated as a terminal failure and results in `failRefreshedSession`
/// being called on the host platform.
typedef SessionExpirationHandler = Future<SessionCredentials> Function();

/// Primary, consumer-facing entry point to the Onramper Flutter plugin.
///
/// Bridges Dart code to the native iOS SDK via the Pigeon-generated
/// [OnramperHostApi] (Dart → Swift) and receives the Pigeon-generated
/// [OnramperFlutterApi] callbacks (Swift → Dart) for state, events, errors
/// and session expiry. The bridge is internal: its members are marked
/// `@internal` and are not part of the plugin's API.
///
/// Exposes two complementary observation surfaces so consumers can pick the
/// pattern that best fits their state-management library:
///
/// 1. **[ChangeNotifier]** — works with `Provider`, `AnimatedBuilder`, and
///    `ValueListenableBuilder`. Listeners are notified on every state change
///    and every error update.
/// 2. **Broadcast [Stream]s** — [stateStream], [events]. Idiomatic for
///    Riverpod, `StreamBuilder`, and `await for` consumers.
///
/// The client is created with an [OnramperConfiguration] which is forwarded to
/// the native side once during construction. Calls await configuration and
/// propagate setup failures. Call [initialize] with [SessionCredentials]
/// before starting a checkout flow.
///
/// After [dispose], setup-dependent methods throw [OnramperError] with kind
/// `clientDisposed`; [reset], [signOut] and [cancelPreparedIntent] do nothing.
/// Late native callbacks are ignored. Create a new client to start over.
///
/// Native callbacks and the native SDK client are shared by the whole app, so
/// the most recently constructed client owns them. Disposing an older client
/// leaves a newer client's callbacks and native client in place.
class OnramperClient extends ChangeNotifier {
  /// Creates a client wired to the real native HostApi.
  OnramperClient({
    required OnramperConfiguration configuration,
    SessionExpirationHandler? sessionExpirationHandler,
  }) : this._(
          configuration: configuration,
          hostApi: OnramperHostApi(),
          sessionExpirationHandler: sessionExpirationHandler,
        );

  /// Test-only factory that injects a fake [OnramperHostApi].
  @internal
  @visibleForTesting
  factory OnramperClient.forTesting({
    required OnramperConfiguration configuration,
    required OnramperHostApi hostApi,
    SessionExpirationHandler? sessionExpirationHandler,
  }) =>
      OnramperClient._(
        configuration: configuration,
        hostApi: hostApi,
        sessionExpirationHandler: sessionExpirationHandler,
      );

  /// Version of this Flutter plugin (the Wrapper version). It shares
  /// major.minor with the bundled OnramperSDK for iOS but numbers its own
  /// patch: 1.6.2 may bundle OnramperSDK 1.6.1. [sdkVersion] reads the
  /// bundled SDK's version.
  static const String wrapperVersion = '1.6.1';

  /// Version of the bundled native OnramperSDK (e.g. "1.3.1"). Works without a
  /// client instance. Useful for diagnostics and support screens.
  static Future<String> sdkVersion() =>
      _platformCall(() => OnramperHostApi().sdkVersion());

  /// Required by `dartPluginClass: OnramperClient` in `pubspec.yaml`.
  ///
  /// Flutter's generated `dart_plugin_registrant` calls this on app start.
  /// The SDK uses Pigeon-generated channels that wire themselves up on first
  /// use, so there's nothing to register here — this entry point exists
  /// solely to satisfy the Flutter plugin contract.
  static void registerWith() {
    // No-op: Pigeon channels are configured per-client in `_OnramperClient._`.
  }

  OnramperClient._({
    required OnramperConfiguration configuration,
    required OnramperHostApi hostApi,
    SessionExpirationHandler? sessionExpirationHandler,
  })  : _config = configuration,
        _host = hostApi,
        _sessionExpirationHandler = sessionExpirationHandler {
    _current = this;
    OnramperFlutterApi.setUp(_NativeCallbacks(this));
    _configuration = _configure();
  }

  /// The client that last registered the global callbacks and configured the
  /// native SDK (configure is sent synchronously from the constructor).
  static OnramperClient? _current;

  final OnramperConfiguration _config;
  final OnramperHostApi _host;
  final SessionExpirationHandler? _sessionExpirationHandler;
  late final Future<void> _configuration;
  (Object, StackTrace)? _configurationFailure;
  Future<void>? _disposal;

  Future<void> _configure() async {
    try {
      await _platformCall(() => _host.configure(_config.toDto()));
    } catch (error, stack) {
      // Retain the failure until a caller awaits a public method. The
      // constructor cannot return a Future, and setup may fail before that
      // caller exists. Programming errors are retained unchanged as well.
      _configurationFailure = (error, stack);
    }
  }

  OnramperState _state = const OnramperState(kind: OnramperStateKind.idle);
  final StreamController<OnramperState> _stateController =
      StreamController<OnramperState>.broadcast();
  final StreamController<CheckoutEvent> _eventController =
      StreamController<CheckoutEvent>.broadcast();
  OnramperError? _lastError;
  List<TosRequirement>? _tosRequirements;
  String? _currentTransactionId;
  bool _disposed = false;

  /// Configuration this client was constructed with.
  OnramperConfiguration get configuration => _config;

  /// Latest known state of the native SDK. Defaults to
  /// [OnramperStateKind.idle] until the first callback arrives.
  OnramperState get state => _state;

  /// Broadcast stream of every state change reported by the native SDK.
  ///
  /// Mirrors [state] / [notifyListeners] — listeners that prefer streams
  /// (Riverpod, `StreamBuilder`, `await for`) should listen here.
  Stream<OnramperState> get stateStream => _stateController.stream;

  /// Broadcast stream of domain [CheckoutEvent]s emitted by the native SDK.
  Stream<CheckoutEvent> get events => _eventController.stream;

  /// Most recent error reported by the native SDK, or `null` if none yet.
  OnramperError? get lastError => _lastError;

  /// Cached Terms-of-Service requirements from the latest
  /// [getCheckoutRequirements] response (or `null` if none requested yet).
  List<TosRequirement>? get tosRequirements => _tosRequirements;

  /// Onramper's durable id for the current transaction, or `null`.
  ///
  /// Set when the checkout is finalized, before the payment surface renders.
  /// Cleared when a new checkout starts or on [reset]. **Store this id and
  /// quote it to Onramper support.** It's distinct from the per-attempt
  /// checkout id on `checkoutStarted` / `completed` events. Read it before
  /// calling [reset].
  String? get currentTransactionId => _currentTransactionId;

  // ---- Public API (Dart -> native) -----------------------------------------

  /// Hands the bootstrap [SessionCredentials] to the native SDK so it can
  /// perform attestation and stand up a DPoP-bound session.
  ///
  /// Throws [OnramperError] on SDK failure.
  Future<void> initialize({
    required String sessionId,
    required String sessionToken,
  }) {
    return _guard(() => _host.initialize(
          SessionCredentialsDto(
              sessionId: sessionId, sessionToken: sessionToken),
        ));
  }

  /// Requests a checkout intent from the BFF.
  ///
  /// [prefill] optionally pre-populates OnramperID screens; see
  /// [OnramperUserPrefill] for the email caveat. [buttonStyle] optionally
  /// overrides the appearance of the native checkout button embedded via
  /// [OnramperCheckoutButton]. Only the visual fields (background/foreground
  /// color, border radius) are forwarded — text/font styling for the
  /// Dart-side ToS lines lives on the widget.
  ///
  /// Returns the mapped [CheckoutRequirementsResult] and caches its
  /// [CheckoutRequirementsResult.tos] under [tosRequirements] for downstream
  /// UI to render.
  ///
  /// Calling it again (or [reset] / [signOut]) supersedes an earlier call
  /// still in flight; the earlier future fails with
  /// `OnramperErrorKind.intentInvalidated`, which you can ignore when waiting
  /// for the latest quote. Buttons from earlier calls that weren't yet shown
  /// are released and render nothing.
  ///
  /// Throws [OnramperError] on SDK failure.
  Future<CheckoutRequirementsResult> getCheckoutRequirements(
    CheckoutIntentRequest request, {
    OnramperUserPrefill? prefill,
    CheckoutButtonStyle? buttonStyle,
  }) async {
    final dto = await _guard(() => _host.getCheckoutRequirements(
          request.toDto(),
          prefill?.toDto(),
          buttonStyle?.toNativeDto(),
        ));
    // Disposed while the call was in flight: native dispose already dropped
    // the prepared button, so the result is unusable.
    if (_disposed) throw const OnramperError.clientDisposed();
    final result = CheckoutRequirementsResult.fromDto(dto);
    _tosRequirements = result.tos;
    notifyListeners();
    return result;
  }

  /// Resets the native SDK and clears cached requirements / errors.
  Future<void> reset() async {
    _tosRequirements = null;
    _lastError = null;
    _currentTransactionId = null;
    await _teardown(_host.reset);
    if (!_disposed) notifyListeners();
  }

  /// Signs out of OnramperID. Distinct from [reset]: the partner session
  /// (DPoP key + session token) is preserved so a subsequent checkout can
  /// re-use the same native client, but any cached OIDC tokens and the
  /// OnramperID web session are cleared, and the user will be re-prompted to
  /// log in on the next checkout that requires identity.
  ///
  /// Also turns trusted partner login off for this client. When your app's
  /// signed-in user changes, create and initialize a new client with a
  /// session minted for the new user.
  Future<void> signOut() async {
    _tosRequirements = null;
    _lastError = null;
    _currentTransactionId = null;
    await _teardown(_host.signOut);
    if (!_disposed) notifyListeners();
  }

  /// Turns on the Stripe checkout (experimental): USD to USDC on Solana,
  /// Ethereum or Base, paid with Apple Pay. Call once, before the first
  /// checkout, then request `onlyOnramps: ['stripe']`. [merchantIdentifier]
  /// is your Apple Pay merchant ID set up with Stripe; [merchantName] is shown
  /// on the Apple Pay sheet (default "Onramper").
  ///
  /// Needs Swift Package Manager (Flutter's default from 3.44): with
  /// CocoaPods this throws [OnramperErrorKind.configurationError].
  Future<void> enableStripeCheckout({
    required String merchantIdentifier,
    String? merchantName,
  }) =>
      _stripeCall('enable', <String, Object?>{
        'merchantIdentifier': merchantIdentifier,
        'merchantName': merchantName,
      });

  /// Forces the Link sign-in order of the Stripe checkout in demo and QA
  /// builds; `null` follows Onramper's setting. Production apps don't call
  /// it. Throws like [enableStripeCheckout] with CocoaPods.
  Future<void> setStripeLinkSignInOverride(StripeLinkSignIn? order) =>
      _stripeCall('setLinkSignInOverride', order?.wireName);

  static const _stripeChannel = MethodChannel('onramper_flutter/stripe');

  Future<void> _stripeCall(String method, Object? arguments) async {
    if (_disposed) throw const OnramperError.clientDisposed();
    try {
      await _platformCall(
          () => _stripeChannel.invokeMethod<void>(method, arguments));
    } on OnramperError catch (e, stack) {
      if (e.platformCode != 'missing_plugin') rethrow;
      Error.throwWithStackTrace(
        OnramperError(
          kind: OnramperErrorKind.configurationError,
          message: 'The Stripe checkout needs Swift Package Manager; this '
              'app builds onramper_flutter with CocoaPods. Turn Swift Package '
              'Manager on and rebuild the app.',
          recoverable: false,
          supportCode: 'FLUTTER-STRIPE-NEEDS-SPM',
          cause: e.cause,
          stackTrace: stack,
          platformCode: 'missing_plugin',
        ),
        stack,
      );
    }
  }

  /// Drops the native checkout button identified by [buttonHandle] without
  /// tearing down the SDK client. Useful when a screen showing a prepared
  /// intent is being replaced by another checkout screen — call this on the
  /// old handle so its native resources are released promptly rather than
  /// waiting for the next [reset] or [dispose].
  Future<void> cancelPreparedIntent(String buttonHandle) {
    return _teardown(() => _host.cancelPreparedIntent(buttonHandle));
  }

  /// Tears down the client, releases native resources, and closes both
  /// broadcast streams. Repeated calls share the same cleanup future.
  /// Does not wait for paused subscribers to consume the stream's done event.
  @override
  // _dispose calls super.dispose in finally, once for all disposal callers.
  // ignore: must_call_super
  Future<void> dispose() => _disposal ??= _dispose();

  Future<void> _dispose() async {
    _disposed = true;
    // Detach our FlutterApi handlers so late callbacks don't hit a disposed
    // client, unless a newer client has registered its own.
    if (identical(_current, this)) OnramperFlutterApi.setUp(null);
    try {
      // Even failed setup may have allocated native resources. Waiting also
      // prevents late configuration from recreating a disposed native client.
      await _configuration;
      // A newer client's configure replaced (and released) ours natively;
      // disposing now would tear down the newer client instead.
      if (!identical(_current, this)) return;
      _current = null;
      await _platformCall(_host.dispose);
    } finally {
      // Closing prohibits further events immediately, but completion waits
      // for paused listeners. They must not block other resources or errors.
      unawaited(_stateController.close());
      unawaited(_eventController.close());
      super.dispose();
    }
  }

  /// Waits for setup and prevents calls queued during setup after disposal.
  Future<T> _guard<T>(Future<T> Function() call) async {
    if (_disposed) throw const OnramperError.clientDisposed();
    await _configuration;
    if (_disposed) throw const OnramperError.clientDisposed();
    final failure = _configurationFailure;
    if (failure != null) Error.throwWithStackTrace(failure.$1, failure.$2);
    return _platformCall(call);
  }

  /// Like [_guard], but a disposed client has nothing left to tear down.
  Future<void> _teardown(Future<void> Function() call) async {
    try {
      await _guard(call);
    } on OnramperError catch (e) {
      if (e.kind != OnramperErrorKind.clientDisposed) rethrow;
    }
  }

  /// Normalizes channel failures only; programming errors propagate intact.
  static Future<T> _platformCall<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on PlatformException catch (e, stack) {
      final details = e.details;
      if (details is OnramperErrorDto) {
        Error.throwWithStackTrace(
          OnramperError.fromDto(details,
              cause: e, stackTrace: stack, platformCode: e.code),
          stack,
        );
      }
      final (kind, supportCode) = switch (e.code) {
        'not_configured' => (
            OnramperErrorKind.notConfigured,
            'FLUTTER-NOT-CONFIGURED'
          ),
        'not_initialized' => (
            OnramperErrorKind.notInitialized,
            'FLUTTER-NOT-INITIALIZED'
          ),
        'missing_response' => (
            OnramperErrorKind.missingResponse,
            'FLUTTER-MISSING-RESPONSE'
          ),
        _ => (OnramperErrorKind.platformFailure, 'FLUTTER-PLATFORM-FAILURE'),
      };
      Error.throwWithStackTrace(
        OnramperError(
          kind: kind,
          message: e.message ?? 'Native platform call failed (${e.code}).',
          recoverable: false,
          supportCode: supportCode,
          cause: e,
          stackTrace: stack,
          platformCode: e.code,
        ),
        stack,
      );
    } on MissingPluginException catch (e, stack) {
      Error.throwWithStackTrace(
        OnramperError(
          kind: OnramperErrorKind.platformFailure,
          message: e.message ?? 'The native Onramper plugin is unavailable.',
          recoverable: false,
          supportCode: 'FLUTTER-PLATFORM-FAILURE',
          cause: e,
          stackTrace: stack,
          platformCode: 'missing_plugin',
        ),
        stack,
      );
    }
  }

  // ---- Native callbacks (native -> Dart), via _NativeCallbacks -------------

  @internal
  void onStateChanged(OnramperStateDto state) {
    if (_disposed) return;
    _state = OnramperState.fromDto(state);
    if (!_stateController.isClosed) _stateController.add(_state);
    notifyListeners();
  }

  @internal
  void onEvent(CheckoutEventDto event) {
    if (_disposed) return;
    if (!_eventController.isClosed) {
      _eventController.add(CheckoutEvent.fromDto(event));
    }
  }

  @internal
  void onError(OnramperErrorDto error) {
    if (_disposed) return;
    _lastError = OnramperError.fromDto(error);
    notifyListeners();
  }

  @internal
  void onTransactionIdChanged(String? transactionId) {
    if (_disposed) return;
    if (transactionId == _currentTransactionId) return;
    _currentTransactionId = transactionId;
    notifyListeners();
  }

  @internal
  void onLog(LogRecordDto record) {
    if (_disposed) return;
    final handler = _config.logHandler;
    if (handler == null) return;
    try {
      handler(OnramperLogRecord.fromDto(record));
    } catch (e, st) {
      FlutterError.reportError(FlutterErrorDetails(
        exception: e,
        stack: st,
        library: 'onramper_flutter',
        context:
            ErrorDescription('while calling OnramperConfiguration.logHandler'),
      ));
    }
  }

  @internal
  void onSessionExpired() {
    if (_disposed) return;
    // The Pigeon callback is synchronous; dispatch the async refresh.
    unawaited(_handleSessionExpired());
  }

  Future<void> _handleSessionExpired() async {
    final handler = _sessionExpirationHandler;
    if (handler == null) {
      await _host.failRefreshedSession(
        'No sessionExpirationHandler configured on OnramperClient.',
      );
      return;
    }
    try {
      final fresh = await handler();
      await _host.provideRefreshedSession(
        SessionCredentialsDto(
          sessionId: fresh.sessionId,
          sessionToken: fresh.sessionToken,
        ),
      );
    } catch (e) {
      await _host.failRefreshedSession(e.toString());
    }
  }

  // ---- @visibleForTesting hooks --------------------------------------------

  @internal
  @visibleForTesting
  void debugDispatchStateChanged(OnramperStateDto dto) => onStateChanged(dto);

  @internal
  @visibleForTesting
  void debugDispatchEvent(CheckoutEventDto dto) => onEvent(dto);

  @internal
  @visibleForTesting
  void debugDispatchError(OnramperErrorDto dto) => onError(dto);

  @visibleForTesting
  Future<void> debugDispatchSessionExpired() async {
    onSessionExpired();
    // Drain microtasks so the spawned _handleSessionExpired future completes
    // before the caller asserts on host-api side effects.
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
  }
}

/// Receives the Pigeon [OnramperFlutterApi] callbacks for [OnramperClient],
/// so the client itself doesn't expose the bridge's types.
class _NativeCallbacks implements OnramperFlutterApi {
  _NativeCallbacks(this._client);

  final OnramperClient _client;

  @override
  void onStateChanged(OnramperStateDto state) => _client.onStateChanged(state);

  @override
  void onEvent(CheckoutEventDto event) => _client.onEvent(event);

  @override
  void onError(OnramperErrorDto error) => _client.onError(error);

  @override
  void onTransactionIdChanged(String? transactionId) =>
      _client.onTransactionIdChanged(transactionId);

  @override
  void onLog(LogRecordDto record) => _client.onLog(record);

  @override
  void onSessionExpired() => _client.onSessionExpired();
}
