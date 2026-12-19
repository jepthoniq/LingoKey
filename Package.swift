// swift-tools-version: 5.9
import PackageDescription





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
