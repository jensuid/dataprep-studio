// swift-tools-version:5.9
// DataPrep Studio — P2: Data Engine & Explore (spec §5.2+§5.3).
// TASK-P2-005 adds the SwiftUI app target (`DataPrepApp`) and its UI library
// (`ExploreUI`), plus an Explore UI test target.

import PackageDescription

let package = Package(
    name: "DataPrepStudio",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "DataPrepCore", targets: ["Domain", "Persistence", "DataEngine"]),
        .executable(name: "DataPrepApp", targets: ["DataPrepApp"]),
    ],
    dependencies: [
        // TabularData is part of the Apple SDK (macOS 13+), no .package() needed.
    ],
    targets: [
        .target(name: "Domain"),
        .target(name: "Persistence", dependencies: ["Domain"]),
        .target(
            name: "DataEngine",
            dependencies: [
                "Domain",
                // TabularData is built into macOS 13+ SDK; no separate dependency.
            ]
        ),
        // Explore UI library: design tokens, view model, views, snapshot runner.
        // Kept separate from the executable so tests can import it without
        // depending on a target that owns `main`.
        .target(
            name: "ExploreUI",
            dependencies: ["Domain", "Persistence", "DataEngine"]
        ),
        .executableTarget(
            name: "DataPrepApp",
            dependencies: ["ExploreUI"]
        ),
        .testTarget(name: "DomainTests", dependencies: ["Domain"]),
        .testTarget(name: "PersistenceTests", dependencies: ["Persistence"]),
        .testTarget(name: "DataEngineTests", dependencies: ["DataEngine"]),
        .testTarget(name: "ExploreUITests", dependencies: ["ExploreUI", "DataEngine", "Domain"]),
    ]
)
