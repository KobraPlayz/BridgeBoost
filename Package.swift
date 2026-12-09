// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "BridgeBoost",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "BridgeBoost", targets: ["BridgeBoost"])
    ],
    targets: [
        .executableTarget(
            name: "BridgeBoost",
            path: "Sources/BridgeBoost",
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit"),
                .linkedFramework("Metal")
            ]
        )
    ]
)
