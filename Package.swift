// swift-tools-version: 5.9
import PackageDescription

// Linux/macOS validation package for the platform-independent core.
// Xcode builds the same files directly inside the LingoKey and
// LingoKeyKeyboard targets. UIKit/SwiftUI/NaturalLanguage/Translation files
// live outside Shared/Core and are not part of this package.
let package = Package(
    name: "LingoKeyCoreValidation",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "LingoKeyCore", targets: ["LingoKeyCore"]),
        .executable(name: "LingoKeyBench", targets: ["LingoKeyBench"])
    ],
    targets: [
        .target(
            name: "LingoKeyCore",
            path: "Shared/Core",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "LingoKeyCoreTests",
            dependencies: ["LingoKeyCore"],
            path: "LingoKeyTests/Core"
        ),
        .executableTarget(
            name: "LingoKeyBench",
            dependencies: ["LingoKeyCore"],
            path: "Benchmarks"
        )
    ]
)
