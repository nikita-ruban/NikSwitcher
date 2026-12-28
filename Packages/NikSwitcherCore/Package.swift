// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "NikSwitcherCore",
    platforms: [.macOS(.v15)],
    products: [.library(name: "InputCore", targets: ["InputCore"])],
    targets: [
        .target(name: "InputCore", resources: [.process("Resources")]),
        .executableTarget(name: "LexiconBenchmark", dependencies: ["InputCore"]),
        .testTarget(name: "InputCoreTests", dependencies: ["InputCore"])
    ]
)
