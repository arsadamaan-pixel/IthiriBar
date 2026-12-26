// swift-tools-version: 6.2
import PackageDescription

// Everything that is not UI: models, readers, the snapshot codec. The app target, the widget
// extension and the tests all depend on it, and `swift test` runs it headless.
let package = Package(
    name: "IthiriBarKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "IthiriBarKit", targets: ["IthiriBarKit"]),
    ],
    targets: [
        .target(
            name: "IthiriBarKit",
            swiftSettings: [
                .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
                .enableUpcomingFeature("InferIsolatedConformances"),
            ]
        ),
        .testTarget(
            name: "IthiriBarKitTests",
            dependencies: ["IthiriBarKit"],
            swiftSettings: [
                .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
                .enableUpcomingFeature("InferIsolatedConformances"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)
