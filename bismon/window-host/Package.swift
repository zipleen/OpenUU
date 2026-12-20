// swift-tools-version: 6.0
// The window host: a menu bar app around the capture code of OpenUU (MIT).
// Build it with bismon/window-host/build.sh. That script builds the Rust core and makes
// Sources/BismonWindowHost/Upstream (links to the upstream files that we compile).
import Foundation
import PackageDescription

let environment = ProcessInfo.processInfo.environment
let coreLibraryFolder = environment["OPENUU_CORE_LIB_DIR"]
    ?? (environment["HOME"] ?? "") + "/Library/Caches/bismon-openuu/target/aarch64-apple-darwin/release"

let package = Package(
    name: "BismonWindowHost",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "BismonWindowHost", targets: ["BismonWindowHost"])],
    targets: [
        .systemLibrary(name: "COpenUUCore", path: "Sources/COpenUUCore"),
        // No upstream code and no core, so `swift test` covers it.
        .target(name: "NetworkRules", path: "Sources/NetworkRules"),
        .testTarget(name: "NetworkRulesTests", dependencies: ["NetworkRules"], path: "Tests/NetworkRulesTests"),
        .executableTarget(
            name: "BismonWindowHost",
            dependencies: ["COpenUUCore", "NetworkRules"],
            path: "Sources/BismonWindowHost",
            linkerSettings: [
                .unsafeFlags(["-L\(coreLibraryFolder)", "-lopenuu_core"]),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("VideoToolbox"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("CoreVideo"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AppKit"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("Security"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("SystemConfiguration"),
                .linkedFramework("IOKit"),
            ]
        ),
    ]
)
