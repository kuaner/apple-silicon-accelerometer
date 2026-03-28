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
            name: "accel-dashboard",
            targets: ["accel-dashboard"]
        ),
        .executable(
            name: "accel-basic",
            targets: ["accel-basic"]
        ),
        .executable(
            name: "accel-orientation",
            targets: ["accel-orientation"]
        ),
        .executable(
            name: "accel-streaming",
            targets: ["accel-streaming"]
        ),
        .executable(
            name: "accel-filters",
            targets: ["accel-filters"]
        ),
        .executable(
            name: "accel-all-sensors",
            targets: ["accel-all-sensors"]
        ),
    ],
    targets: [
        .target(
            name: "AppleSiliconAccelerometer",
            path: "Sources/AppleSiliconAccelerometer"
        ),
        .executableTarget(
            name: "accel-dashboard",
            dependencies: ["AppleSiliconAccelerometer"],
            path: "Examples/dashboard"
        ),
        .executableTarget(
            name: "accel-basic",
            dependencies: ["AppleSiliconAccelerometer"],
            path: "Examples/basic"
        ),
        .executableTarget(
            name: "accel-orientation",
            dependencies: ["AppleSiliconAccelerometer"],
            path: "Examples/orientation"
        ),
        .executableTarget(
            name: "accel-streaming",
            dependencies: ["AppleSiliconAccelerometer"],
            path: "Examples/streaming"
        ),
        .executableTarget(
            name: "accel-filters",
            dependencies: ["AppleSiliconAccelerometer"],
            path: "Examples/filters"
        ),
        .executableTarget(
            name: "accel-all-sensors",
            dependencies: ["AppleSiliconAccelerometer"],
            path: "Examples/all-sensors"
        ),
        .testTarget(
            name: "AppleSiliconAccelerometerTests",
            dependencies: ["AppleSiliconAccelerometer"],
            path: "Tests/AppleSiliconAccelerometerTests"
        ),
    ]
)
