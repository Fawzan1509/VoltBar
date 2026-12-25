// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VoltBar",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "VoltBar", targets: ["VoltBar"])
    ],
    targets: [
        .executableTarget(
            name: "VoltBar",
            path: "Sources/VoltBar",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Charts"),
                .linkedFramework("IOKit"),
                .linkedFramework("CoreBluetooth"),
                .linkedFramework("UserNotifications"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("Carbon"),
                .linkedFramework("AppIntents")
            ]
        )
    ]
)
