// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "onramper_flutter",
    platforms: [.iOS("16.0")],
    products: [
        .library(name: "onramper-flutter", targets: ["onramper_flutter"]),
    ],
    dependencies: [
        // OnramperSDK for iOS, pinned to its release tag's commit. Set by
        // tool/bump_ios.dart. OnramperStripe brings Stripe's iOS SDK at the
        // exact version onramper-ios pins.
        .package(url: "https://github.com/onramper/onramper-ios", revision: "41aeb19355f08b334fe01f5cdb0e95572f00531a"),
    ],
    targets: [
        .target(
            name: "onramper_flutter",
            dependencies: [
                .product(name: "OnramperSDK", package: "onramper-ios"),
                .product(name: "OnramperStripe", package: "onramper-ios"),
            ]
        ),
    ]
)
