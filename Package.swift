// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TimeTimer",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "TimeTimerCore"),
        .executableTarget(
            name: "TimeTimer",
            dependencies: ["TimeTimerCore"]
        ),
        .testTarget(
            name: "TimeTimerCoreTests",
            dependencies: ["TimeTimerCore"]
        ),
    ]
)
