// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Bloodstream",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "Bloodstream", targets: ["Bloodstream"]),
    ],
    targets: [
        .executableTarget(
            name: "Bloodstream",
            path: "Sources",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
            ]
        ),
        .testTarget(
            name: "BloodstreamTests",
            dependencies: ["Bloodstream"],
            path: "Tests/BloodstreamTests"
        ),
    ],
    swiftLanguageModes: [.v5]
)
