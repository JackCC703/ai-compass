// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AICompass",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "AICompass",
            path: "Sources/AICompass",
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [
                .linkedLibrary("sqlite3"),
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("UserNotifications"),
            ]
        ),
    ]
)
