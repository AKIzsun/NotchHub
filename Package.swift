// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "NotchHub",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "NotchCore"),
        .executableTarget(name: "NotchHub", dependencies: ["NotchCore"]),
        .testTarget(name: "NotchCoreTests", dependencies: ["NotchCore"]),
    ],
    swiftLanguageModes: [.v5]
)
