// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "DnDAmbientControl",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "DnDAmbientControl", path: "Sources"),
    ],
    swiftLanguageModes: [.v5]
)
