// swift-tools-version:5.9
// DataPrep Studio — P2: Data Engine & Explore (spec §5.2+§5.3).

import PackageDescription

let package = Package(
    name: "DataPrepStudio",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "DataPrepCore", targets: ["Domain", "Persistence", "DataEngine"]),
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
        .testTarget(name: "DomainTests", dependencies: ["Domain"]),
        .testTarget(name: "PersistenceTests", dependencies: ["Persistence"]),
        .testTarget(name: "DataEngineTests", dependencies: ["DataEngine"]),
    ]
)