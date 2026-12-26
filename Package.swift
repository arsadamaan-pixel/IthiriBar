// swift-tools-version: 6.2
import PackageDescription
let package = Package(
    name: "IthiriBar", platforms: [.macOS(.v26)],
    dependencies: [.package(path: "Packages/IthiriBarKit")],
    targets: [.executableTarget(name: "IthiriBar", dependencies: ["IthiriBarKit"], path: "App",
        swiftSettings: [.defaultIsolation(MainActor.self), .enableUpcomingFeature("NonisolatedNonsendingByDefault"), .enableUpcomingFeature("InferIsolatedConformances"), .enableUpcomingFeature("MemberImportVisibility")])],
    swiftLanguageModes: [.v6])
