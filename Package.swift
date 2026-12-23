// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OpenRecorder",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "OpenRecorder", targets: ["OpenRecorder"])
    ],
    targets: [
        .executableTarget(
            name: "OpenRecorder",
        ),
        .testTarget(
            name: "OpenRecorderTests",
            dependencies: ["OpenRecorder"]
        )
    ]
)
