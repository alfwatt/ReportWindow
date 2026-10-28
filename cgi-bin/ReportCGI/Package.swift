// swift-tools-version:6.1

import PackageDescription

let package = Package(
    name: "ReportCGI",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "report-cgi", targets: ["ReportCGI"])
    ],
    targets: [
        .executableTarget(name: "ReportCGI")
    ],
    swiftLanguageModes: [.v5]
)
