import Flutter
import Security
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let messenger = engineBridge.pluginRegistry.registrar(forPlugin: "ios_diagnostics")!.messenger()
    let channel = FlutterMethodChannel(
      name: "onramper_flutter_example/diagnostics",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "getAppIdentifiers":
        result([
          "bundleId": Bundle.main.bundleIdentifier ?? "unknown",
          "teamId": Self.readTeamId() ?? "unknown",
        ])
      case "getDeviceInfo":
        let info = Bundle.main.infoDictionary
        result([
          "appVersion": info?["CFBundleShortVersionString"] as? String ?? "?",
          "build": info?["CFBundleVersion"] as? String ?? "?",
          "device": Self.modelIdentifier(),
          "ios": UIDevice.current.systemVersion,
        ])
      case "excludeFromBackup":
        guard let path = call.arguments as? String else {
          result(FlutterError(code: "bad_args", message: "Expected a path", details: nil))
          return
        }
        var url = URL(fileURLWithPath: path)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        do {
          try url.setResourceValues(values)
          result(nil)
        } catch {
          result(FlutterError(code: "backup_exclude_failed", message: error.localizedDescription, details: nil))
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    let tokens = FlutterMethodChannel(
      name: "onramper_flutter_example/session_tokens",
      binaryMessenger: messenger
    )
    tokens.setMethodCallHandler { call, result in
      let args = call.arguments as? [String: String]
      guard let environment = args?["environment"] else {
        result(FlutterError(code: "bad_args", message: "Expected an environment", details: nil))
        return
      }
      let status: OSStatus
      switch call.method {
      case "read":
        result(SessionTokenKeychain.read(environment))
        return
      case "save":
        status = SessionTokenKeychain.save(args?["token"] ?? "", for: environment)
      case "remove":
        status = SessionTokenKeychain.remove(environment)
      default:
        result(FlutterMethodNotImplemented)
        return
      }
      result(status == errSecSuccess
        ? nil
        : FlutterError(code: "keychain", message: "Keychain error \(status)", details: nil))
    }
  }

  /// Hardware model id, e.g. `iPhone15,2` (`arm64` on the simulator).
  private static func modelIdentifier() -> String {
    var info = utsname()
    uname(&info)
    return withUnsafeBytes(of: &info.machine) { raw in
      String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
    }
  }

  /// Reads the app's Team ID by inspecting the access group of a transient
  /// keychain item — the access group is prefixed with `<TeamID>.`. Works
  /// regardless of signing source (free Apple ID, enterprise, App Store).
  private static func readTeamId() -> String? {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrAccount as String: "OnramperSDKExample.teamIdProbe",
      kSecAttrService as String: "OnramperSDKExample.teamIdProbe",
      kSecReturnAttributes as String: true,
    ]
    var result: AnyObject?
    var status = SecItemCopyMatching(query as CFDictionary, &result)
    if status == errSecItemNotFound {
      status = SecItemAdd(query as CFDictionary, &result)
    }
    guard status == errSecSuccess,
          let dict = result as? [String: Any],
          let accessGroup = dict[kSecAttrAccessGroup as String] as? String,
          let teamId = accessGroup.split(separator: ".").first
    else { return nil }
    return String(teamId)
  }
}

/// Per-environment bearer token for the demo session endpoint. The endpoint
/// rotates it, so testers paste it in Settings instead of building it in. Kept
/// on this device only (no iCloud sync) and readable after first unlock, so an
/// expired session can be re-minted in the background. The SDK only deletes
/// its own `com.onramper.sdk*` items, so signing out keeps these.
enum SessionTokenKeychain {
  private static let service = "onramper_flutter_example.session_token"

  private static func query(_ environment: String) -> [CFString: Any] {
    [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: environment]
  }

  static func read(_ environment: String) -> String? {
    var query = query(environment)
    query[kSecReturnData] = true
    query[kSecMatchLimit] = kSecMatchLimitOne
    var result: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
          let data = result as? Data,
          let token = String(data: data, encoding: .utf8),
          !token.isEmpty
    else { return nil }
    return token
  }

  static func save(_ token: String, for environment: String) -> OSStatus {
    let update: [CFString: Any] = [
      kSecValueData: Data(token.utf8),
      kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
    ]
    var status = SecItemUpdate(query(environment) as CFDictionary, update as CFDictionary)
    if status == errSecItemNotFound {
      let attributes = query(environment).merging(update) { _, new in new }
      status = SecItemAdd(attributes as CFDictionary, nil)
    }
    return status
  }

  static func remove(_ environment: String) -> OSStatus {
    let status = SecItemDelete(query(environment) as CFDictionary)
    return status == errSecItemNotFound ? errSecSuccess : status
  }
}
