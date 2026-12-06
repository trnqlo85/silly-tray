// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "SillyTray",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "SillyTrayCore",
            targets: ["SillyTrayCore"]
        ),
        .executable(
            name: "SillyTray",
            targets: ["SillyTray"]
        )
    ],
    targets: [
        .target(
            name: "SillyTrayCore",
            path: "Sources/SillyTrayCore"
        ),
        .executableTarget(
            name: "SillyTray",
            dependencies: ["SillyTrayCore"],
            path: "Sources/SillyTray",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("QuickLookUI"),
                .linkedFramework("QuickLookThumbnailing"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        ),
        .testTarget(
            name: "SillyTrayTests",
            dependencies: ["SillyTrayCore"],
            path: "Tests/SillyTrayTests"
        )
    ]
)
