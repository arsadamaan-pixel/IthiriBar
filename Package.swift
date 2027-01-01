// swift-tools-version: 6.2
import PackageDescription
let package = Package(
    name: "IthiriBar", platforms: [.macOS(.v26)],
    dependencies: [.package(path: "Packages/IthiriBarKit"), .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.2")],
    targets: [.executableTarget(name: "IthiriBar", dependencies: ["IthiriBarKit", .product(name: "Sparkle", package: "Sparkle")], path: "App",
        swiftSettings: [.defaultIsolation(MainActor.self), .enableUpcomingFeature("NonisolatedNonsendingByDefault"), .enableUpcomingFeature("InferIsolatedConformances"), .enableUpcomingFeature("MemberImportVisibility")])],
    swiftLanguageModes: [.v6])
