import Flutter
import OnramperStripe

/// Handles `OnramperClient.enableStripeCheckout` and
/// `setStripeLinkSignInOverride` from onramper_flutter.
public final class OnramperFlutterStripePlugin: NSObject, FlutterPlugin {
    public static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(
            name: "onramper_flutter_stripe", binaryMessenger: registrar.messenger())
        registrar.addMethodCallDelegate(OnramperFlutterStripePlugin(), channel: channel)
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "enable":
            let args = call.arguments as? [String: Any]
            guard let merchantIdentifier = args?["merchantIdentifier"] as? String else {
                return result(FlutterError(
                    code: "invalid_request", message: "merchantIdentifier is required", details: nil))
            }
            let merchantName = args?["merchantName"] as? String
            Task { @MainActor in
                if let merchantName {
                    StripeCheckout.enable(merchantIdentifier: merchantIdentifier, merchantName: merchantName)
                } else {
                    StripeCheckout.enable(merchantIdentifier: merchantIdentifier)
                }
                result(nil)
            }
        case "setLinkSignInOverride":
            let raw = call.arguments as? String
            let order = raw.flatMap(StripeCheckout.LinkSignIn.init(rawValue:))
            if raw != nil, order == nil {
                return result(FlutterError(
                    code: "invalid_request",
                    message: "expected before_payment or after_payment", details: nil))
            }
            Task { @MainActor in
                StripeCheckout.linkSignInOverride = order
                result(nil)
            }
        default:
            result(FlutterMethodNotImplemented)
        }
    }
}
