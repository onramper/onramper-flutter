#if canImport(OnramperStripe)
import Flutter
import OnramperStripe

/// Handles `OnramperClient.enableStripeCheckout` and
/// `setStripeLinkSignInOverride`. Swift Package Manager builds only: the
/// podspec can't link OnramperStripe, so with CocoaPods this channel isn't
/// registered and both calls fail with `configurationError`.
@MainActor
enum StripeBridge {
    static func register(messenger: FlutterBinaryMessenger) {
        FlutterMethodChannel(name: "onramper_flutter/stripe", binaryMessenger: messenger)
            .setMethodCallHandler { call, result in
                MainActor.assumeIsolated { handle(call, result: result) }
            }
    }

    static func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "enable":
            let args = call.arguments as? [String: Any]
            guard let merchantIdentifier = args?["merchantIdentifier"] as? String else {
                return result(FlutterError(
                    code: "invalid_request", message: "merchantIdentifier is required", details: nil))
            }
            if let merchantName = args?["merchantName"] as? String {
                StripeCheckout.enable(merchantIdentifier: merchantIdentifier, merchantName: merchantName)
            } else {
                StripeCheckout.enable(merchantIdentifier: merchantIdentifier)
            }
            result(nil)
        case "setLinkSignInOverride":
            let raw = call.arguments as? String
            let order = raw.flatMap(StripeCheckout.LinkSignIn.init(rawValue:))
            if raw != nil, order == nil {
                return result(FlutterError(
                    code: "invalid_request",
                    message: "expected before_payment or after_payment", details: nil))
            }
            StripeCheckout.linkSignInOverride = order
            result(nil)
        default:
            result(FlutterMethodNotImplemented)
        }
    }
}
#endif
