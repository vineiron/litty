// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "Litty",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .executable(name: "Litty", targets: ["LittyApp"]),
        .executable(name: "LittyHelper", targets: ["LittyHelper"]),
        .library(name: "LittyCore", targets: ["LittyCore"]),
    ],
    targets: [
        .target(
            name: "CLittyIOKit",
            path: "Sources/CLittyIOKit",
            publicHeadersPath: "include",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreFoundation"),
            ]
        ),
        .target(
            name: "LittyCore",
            dependencies: ["CLittyIOKit"],
            path: "Sources/LittyCore",
            swiftSettings: [
                .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            ],
            linkerSettings: [
                .linkedFramework("Security"),
            ]
        ),
        .executableTarget(
            name: "LittyHelper",
            dependencies: ["LittyCore", "CLittyIOKit"],
            path: "Sources/LittyHelper",
            swiftSettings: [
                .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            ],
            linkerSettings: [
                .linkedFramework("Foundation"),
                .linkedFramework("IOKit"),
                .linkedFramework("Security"),
            ]
        ),
        .executableTarget(
            name: "LittyApp",
            dependencies: ["LittyCore", "CLittyIOKit"],
            path: "Sources/LittyApp",
            swiftSettings: [
                .defaultIsolation(MainActor.self),
                .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreImage"),
                .linkedFramework("IOKit"),
                .linkedFramework("Metal"),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UniformTypeIdentifiers"),
                .linkedFramework("Vision"),
            ]
        ),
        .testTarget(
            name: "LittyCoreTests",
            dependencies: ["LittyCore"],
            path: "Tests/LittyCoreTests",
            swiftSettings: [
                .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            ]
        ),
    ]
)
