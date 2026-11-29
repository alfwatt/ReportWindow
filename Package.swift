// swift-tools-version:6.1

import Foundation
import PackageDescription

// Uses a local sibling checkout if one is present (development), otherwise
// falls back to the git remote (CI, or anyone who hasn't checked it out locally).
func localOrRemote(_ name: String, url: String, from version: Version) -> Package.Dependency {
    let packageDirectory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    let localPath = packageDirectory.deletingLastPathComponent().appendingPathComponent(name).path
    if FileManager.default.fileExists(atPath: localPath) {
        return .package(path: localPath)
    }
    return .package(url: url, from: version)
}

let package = Package(
    name: "ReportWindow",
    defaultLocalization: "en",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "ReportWindow", type: .dynamic, targets: ["ReportWindow"])
    ],
    dependencies: [
        localOrRemote("KitBridge", url: "https://github.com/alfwatt/KitBridge.git", from: "2.2.0")
    ],
    targets: [
        .target(
            name: "ReportWindow",
            dependencies: [
                .product(name: "KitBridge", package: "KitBridge")
            ],
            exclude: ["Info.plist"],
            resources: [
                .process("Resources")
            ],
            linkerSettings: [
                .linkedFramework("ExceptionHandling", .when(platforms: [.macOS]))
            ]
        )
    ],
    swiftLanguageModes: [.v5]
)
