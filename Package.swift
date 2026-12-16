// swift-tools-version:5.9
import PackageDescription

// Local package for unit-testing the app's pure logic layer (deck, spreads,
// models) against the exact same source files the app compiles — no duplication.
//
// Run with:  swift test
//
// This package does not build the iOS app (that's `ios/TarotTarot.xcodeproj`);
// it only compiles `Core/Models/*.swift` (Foundation-only) plus these tests.
let package = Package(
    name: "TarotCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "TarotCore", targets: ["TarotCore"]),
    ],
    targets: [
        .target(
            name: "TarotCore",
            path: "ios/TarotApp/Core/Models"
        ),
        .testTarget(
            name: "TarotCoreTests",
            dependencies: ["TarotCore"],
            path: "Tests/TarotCoreTests"
        ),
    ]
)
