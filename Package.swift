// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AmbientDisplay",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "AmbientDisplayCore", targets: ["AmbientDisplayCore"]),
        .executable(name: "AmbientDisplay", targets: ["AmbientDisplay"]),
    ],
    targets: [
        .target(name: "AmbientDisplayCore"),
        .executableTarget(
            name: "AmbientDisplay",
            dependencies: ["AmbientDisplayCore"]
        ),
        .testTarget(
            name: "AmbientDisplayTests",
            dependencies: ["AmbientDisplayCore"]
        ),
    ]
)
