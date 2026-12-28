// swift-tools-version:6.0
import PackageDescription
let package = Package(
    name: "Scova", platforms: [.macOS(.v14)],
    targets: [
        .target(name: "ScovaCore"),
        .executableTarget(name: "Scova", dependencies: ["ScovaCore"]),
        .testTarget(name: "ScovaCoreTests", dependencies: ["ScovaCore"]),
    ],
    swiftLanguageModes: [.v5])
