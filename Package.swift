// swift-tools-version:6.0
import PackageDescription
let package = Package(
    name: "TorrentSiummer", platforms: [.macOS(.v14)],
    targets: [
        .target(name: "TorrentSiummerCore"),
        .executableTarget(name: "TorrentSiummer", dependencies: ["TorrentSiummerCore"]),
        .testTarget(name: "TorrentSiummerCoreTests", dependencies: ["TorrentSiummerCore"]),
    ],
    swiftLanguageModes: [.v5])
