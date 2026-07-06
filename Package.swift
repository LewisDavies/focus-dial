// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "FocusDial",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "FocusDialCore"),
        .executableTarget(
            name: "FocusDial",
            dependencies: ["FocusDialCore"]
        ),
        .testTarget(
            name: "FocusDialCoreTests",
            dependencies: ["FocusDialCore"]
        ),
    ]
)
