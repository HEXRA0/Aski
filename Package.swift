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
            targets: ["Aski"]
        )
    ],
    dependencies: [],
    targets: [
        .executableTarget(
            name: "Aski",
            dependencies: [],
            path: "Sources/Aski",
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
            name: "AskiTests",
            dependencies: ["Aski"],
            path: "Tests/AskiTests"
        )
    ]
)
