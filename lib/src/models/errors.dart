import 'package:meta/meta.dart' show internal;

import '../platform/pigeon.g.dart';

/// Categorical taxonomy of SDK and platform-bridge failures.
///
/// Includes the native `OnramperErrorKindDto` cases and Flutter bridge errors.
enum OnramperErrorKind {
  notInitialized,
  initializationFailed,
  attestationFailed,
  invalidStateTransition,
  invalidState,
  networkError,
  decodingError,
  timeout,
  requirementNotSatisfied,
  amountOutOfRange,
  oidcFlowCancelled,
  oidcTokenExchangeFailed,
  oidcFlowFailed,
  userTokenInvalid,
  userTokenRefreshFailed,
  webviewLoadFailed,
  deepLinkFailed,
  invalidRequest,
  quoteUnavailable,
  checkoutForbidden,
  temporaryFailure,
  unrecoverable,
  configurationError,
  deviceBlocked,
  securityStorageFailed,
  securityTrustFailed,

  /// The provider confirmed the payment failed (e.g. card declined).
  paymentFailed,

  /// The payment surface failed without confirming the outcome. The payment
  /// may have gone through; follow `userMessage` before retrying.
  providerFailed,

  /// No Apple Pay card in Wallet on this device.
  applePayNotConfigured,

  /// A newer `getCheckoutRequirements`, `reset` or `signOut` superseded this
  /// preparation. Ignore it when waiting for the latest quote.
  intentInvalidated,

  /// An `OnramperClient` method was called after `dispose()`.
  clientDisposed,

  /// The native plugin has no configured client.
  notConfigured,

  /// The native plugin could not produce the required response.
  missingResponse,

  /// The platform channel failed or the native plugin is unavailable.
  platformFailure,
}

/// Public, throwable error type exposed by the SDK.
///
/// Use [OnramperError.fromDto] to convert a Pigeon DTO into this idiomatic
/// Dart representation. Implements [Exception] so it can be thrown across
/// `async` boundaries and caught with `on OnramperError`.
class OnramperError implements Exception {
  const OnramperError({
    required this.kind,
    required this.message,
    required this.recoverable,
    this.userMessage = OnramperError.genericUserMessage,
    this.supportCode = 'FLUTTER-UNSPECIFIED',
    this.code,
    this.minAmount,
    this.maxAmount,
    this.retryAfterSeconds,
    this.field,
    this.debugInfo,
    this.fromState,
    this.toState,
    this.expectedState,
    this.actualState,
    this.host,
    this.cause,
    this.stackTrace,
    this.platformCode,
  });

  @internal
  factory OnramperError.fromDto(
    OnramperErrorDto dto, {
    Object? cause,
    StackTrace? stackTrace,
    String? platformCode,
  }) =>
      OnramperError(
        kind: _kindFromDto(dto.kind),
        message: dto.message,
        recoverable: dto.recoverable,
        userMessage: dto.userMessage,
        supportCode: dto.supportCode,
        code: dto.code,
        minAmount: dto.minAmount,
        maxAmount: dto.maxAmount,
        retryAfterSeconds: dto.retryAfterSeconds,
        field: dto.field,
        debugInfo: dto.debugInfo,
        fromState: dto.fromState,
        toState: dto.toState,
        expectedState: dto.expectedState,
        actualState: dto.actualState,
        host: dto.host,
        cause: cause,
        stackTrace: stackTrace,
        platformCode: platformCode,
      );

  /// Thrown by `OnramperClient` methods called after `dispose()`.
  const OnramperError.clientDisposed()
      : this(
          kind: OnramperErrorKind.clientDisposed,
          message: 'This OnramperClient has been disposed. Create a new '
              'client before making SDK calls.',
          recoverable: false,
          userMessage: 'This checkout session has ended. Please reopen '
              'checkout.',
          supportCode: 'FLUTTER-CLIENT-DISPOSED',
        );

  /// Generic end-user copy used when no specific copy is available.
  static const String genericUserMessage =
      'Something went wrong. Please try again.';

  final OnramperErrorKind kind;
  final String message;
  final bool recoverable;

  /// Plain end-user copy, safe to show users.
  final String userMessage;

  /// Short stable code, safe to show next to [userMessage] (e.g. "Error code:
  /// …"). Matches what the native SDK logs.
  final String supportCode;
  final int? code;
  final double? minAmount;
  final double? maxAmount;
  final double? retryAfterSeconds;
  final String? field;
  final String? debugInfo;
  final String? fromState;
  final String? toState;
  final String? expectedState;
  final String? actualState;

  /// Populated for [OnramperErrorKind.securityTrustFailed]. The host whose
  /// certificate pinning check failed.
  final String? host;

  /// Original bridge exception, including native details. Developer-only;
  /// may contain sensitive information and must not be shown to end users.
  final Object? cause;

  /// Original Dart stack trace when an exception was normalized.
  final StackTrace? stackTrace;

  /// Original platform error code, distinct from the SDK's numeric [code].
  /// `missing_plugin` is synthesized for a missing native implementation.
  final String? platformCode;

  @override
  String toString() => 'OnramperError(${kind.name}, $supportCode): $message';

  static OnramperErrorKind _kindFromDto(OnramperErrorKindDto dto) {
    return switch (dto) {
      OnramperErrorKindDto.notInitialized => OnramperErrorKind.notInitialized,
      OnramperErrorKindDto.initializationFailed =>
        OnramperErrorKind.initializationFailed,
      OnramperErrorKindDto.attestationFailed =>
        OnramperErrorKind.attestationFailed,
      OnramperErrorKindDto.invalidStateTransition =>
        OnramperErrorKind.invalidStateTransition,
      OnramperErrorKindDto.invalidState => OnramperErrorKind.invalidState,
      OnramperErrorKindDto.networkError => OnramperErrorKind.networkError,
      OnramperErrorKindDto.decodingError => OnramperErrorKind.decodingError,
      OnramperErrorKindDto.timeout => OnramperErrorKind.timeout,
      OnramperErrorKindDto.requirementNotSatisfied =>
        OnramperErrorKind.requirementNotSatisfied,
      OnramperErrorKindDto.amountOutOfRange =>
        OnramperErrorKind.amountOutOfRange,
      OnramperErrorKindDto.oidcFlowCancelled =>
        OnramperErrorKind.oidcFlowCancelled,
      OnramperErrorKindDto.oidcTokenExchangeFailed =>
        OnramperErrorKind.oidcTokenExchangeFailed,
      OnramperErrorKindDto.oidcFlowFailed => OnramperErrorKind.oidcFlowFailed,
      OnramperErrorKindDto.userTokenInvalid =>
        OnramperErrorKind.userTokenInvalid,
      OnramperErrorKindDto.userTokenRefreshFailed =>
        OnramperErrorKind.userTokenRefreshFailed,
      OnramperErrorKindDto.webviewLoadFailed =>
        OnramperErrorKind.webviewLoadFailed,
      OnramperErrorKindDto.deepLinkFailed => OnramperErrorKind.deepLinkFailed,
      OnramperErrorKindDto.invalidRequest => OnramperErrorKind.invalidRequest,
      OnramperErrorKindDto.quoteUnavailable =>
        OnramperErrorKind.quoteUnavailable,
      OnramperErrorKindDto.checkoutForbidden =>
        OnramperErrorKind.checkoutForbidden,
      OnramperErrorKindDto.temporaryFailure =>
        OnramperErrorKind.temporaryFailure,
      OnramperErrorKindDto.unrecoverable => OnramperErrorKind.unrecoverable,
      OnramperErrorKindDto.configurationError =>
        OnramperErrorKind.configurationError,
      OnramperErrorKindDto.deviceBlocked => OnramperErrorKind.deviceBlocked,
      OnramperErrorKindDto.securityStorageFailed =>
        OnramperErrorKind.securityStorageFailed,
      OnramperErrorKindDto.securityTrustFailed =>
        OnramperErrorKind.securityTrustFailed,
      OnramperErrorKindDto.paymentFailed => OnramperErrorKind.paymentFailed,
      OnramperErrorKindDto.providerFailed => OnramperErrorKind.providerFailed,
      OnramperErrorKindDto.applePayNotConfigured =>
        OnramperErrorKind.applePayNotConfigured,
      OnramperErrorKindDto.intentInvalidated =>
        OnramperErrorKind.intentInvalidated,
      OnramperErrorKindDto.clientDisposed => OnramperErrorKind.clientDisposed,
    };
  }
}
