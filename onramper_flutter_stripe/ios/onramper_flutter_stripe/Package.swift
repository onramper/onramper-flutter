// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "onramper_flutter_stripe",
    platforms: [.iOS("16.0")],
    products: [
        .library(name: "onramper-flutter-stripe", targets: ["onramper_flutter_stripe"]),
    ],
    dependencies: [
        // Same commit as onramper_flutter's Package.swift. Set by tool/bump_ios.dart.
        .package(url: "https://github.com/onramper/onramper-ios", revision: "16e9b133a1a810d5c5661586bc2d647180e1d6d8"),
    ],
    targets: [
        .target(
            name: "onramper_flutter_stripe",
            dependencies: [
                .product(name: "OnramperStripe", package: "onramper-ios"),
            ]
        ),
    ]
)
