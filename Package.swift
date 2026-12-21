// swift-tools-version: 5.9
// SPDX-License-Identifier: GPL-3.0-or-later

import PackageDescription

let package = Package(
    name: "TouchBarStudio",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "TouchBarStudio", targets: ["TouchBarStudio"])
    ],
    targets: [
        .executableTarget(
            name: "TouchBarStudio",
            path: "Sources/TouchBarStudio",
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("UniformTypeIdentifiers"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("UserNotifications")
            ]
        ),
        .testTarget(name: "TouchBarStudioTests", dependencies: ["TouchBarStudio"])
    ]
)
