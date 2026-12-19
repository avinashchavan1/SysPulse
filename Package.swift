// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SysPulse",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "SysPulse",
            path: "Sources/SysPulse",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("IOKit"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UserNotifications")
            ]
        )
    ]
)
