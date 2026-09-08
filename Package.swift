// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Aski",
    platforms: [
        .macOS("14.2")
    ],
    products: [
        .executable(
            name: "Aski",
            targets: ["NotchHub"]
        )
    ],
    dependencies: [],
    targets: [
        .executableTarget(
            name: "NotchHub",
            dependencies: [],
            path: "Sources/NotchHub",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("QuickLookThumbnailing"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .testTarget(
            name: "NotchHubTests",
            dependencies: ["NotchHub"],
            path: "Tests/NotchHubTests"
        )
    ]
)
