// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Sight",
    platforms: [.macOS(.v13), .iOS(.v17), .watchOS(.v10)],
    products: [
        .library(name: "SightCore", targets: ["SightCore"]),
        .executable(name: "SightMac", targets: ["SightMac"]),
    ],
    targets: [
        // Platform-free timer rules shared by the Mac and (later) iPhone apps.
        .target(name: "SightCore"),
        .testTarget(name: "SightCoreTests", dependencies: ["SightCore"]),

        // The Mac menu bar app. Bundled into Sight.app by scripts/build-app.sh.
        .executableTarget(
            name: "SightMac",
            dependencies: ["SightCore"],
            linkerSettings: [
                .linkedFramework("CoreMediaIO"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("IOKit"),
                .linkedFramework("ServiceManagement"),
            ]
        ),
    ]
)
