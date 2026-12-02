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
        .package(url: "https://github.com/onramper/onramper-ios", revision: "16e9b133a1a810d5c5661586bc2d647180e1d6d8"),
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
