// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AppleSiliconAccelerometer",
    platforms: [.macOS(.v13)],
    products: [
        .library(
            name: "AppleSiliconAccelerometer",
            targets: ["AppleSiliconAccelerometer"]
        ),
        .executable(
            name: "AppleSiliconAccelerometerExample",
            targets: ["AppleSiliconAccelerometerExample"]
        ),
    ],
    targets: [
        .target(
            name: "AppleSiliconAccelerometer",
            path: "Sources/AppleSiliconAccelerometer"
        ),
        .executableTarget(
            name: "AppleSiliconAccelerometerExample",
            dependencies: ["AppleSiliconAccelerometer"],
            path: "Sources/Example"
        ),
        .testTarget(
            name: "AppleSiliconAccelerometerTests",
            dependencies: ["AppleSiliconAccelerometer"],
            path: "Tests/AppleSiliconAccelerometerTests"
        ),
    ]
)
