// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "NotchHub",
    platforms: [
        .macOS("14.2")
    ],
    products: [
        .executable(
            name: "NotchHub",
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
                .linkedFramework("QuickLookThumbnailing")
            ]
        )
    ]
)
