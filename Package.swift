// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VoltBar",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "VoltBarCore", targets: ["VoltBarCore"]),
        .executable(name: "VoltBar", targets: ["VoltBar"]),
        .executable(name: "VoltBarCLI", targets: ["VoltBarCLI"]),
        .executable(name: "VoltBarWidgets", targets: ["VoltBarWidgets"])
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.4")
    ],
    targets: [
        .target(
            name: "VoltBarCore",
            path: "Sources/VoltBarCore",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("Foundation"),
                .linkedFramework("IOKit")
            ]
        ),
        .executableTarget(
            name: "VoltBar",
            dependencies: [
                "VoltBarCore",
                .product(name: "Sparkle", package: "Sparkle")
            ],
            path: "Sources/VoltBar",
            resources: [
                .process("Resources")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Charts"),
                .linkedFramework("IOKit"),
                .linkedFramework("CoreBluetooth"),
                .linkedFramework("EventKit"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("CoreMediaIO"),
                .linkedFramework("CoreImage"),
                .linkedFramework("UserNotifications"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("Carbon"),
                .linkedFramework("AppIntents"),
                .linkedFramework("WidgetKit"),
                .linkedFramework("Network"),
                .linkedFramework("IOBluetooth"),
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])
            ]
        ),
        .executableTarget(
            name: "VoltBarCLI",
            dependencies: ["VoltBarCore"],
            path: "Sources/VoltBarCLI",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("Foundation"),
                .linkedFramework("IOKit")
            ]
        ),
        .executableTarget(
            name: "VoltBarWidgets",
            dependencies: ["VoltBarCore"],
            path: "Sources/VoltBarWidgets",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("WidgetKit"),
                .linkedFramework("AppIntents")
            ]
        )
    ]
)
