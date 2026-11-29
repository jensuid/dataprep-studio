// swift-tools-version:5.9
// DataPrep Studio — P1 package structure (spec §5.1; TASK-P1-002).
// Persistence targets are added in TASK-P1-003.

import PackageDescription

let package = Package(
    name: "DataPrepStudio",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "DataPrepCore", targets: ["Domain"]),
    ],
    targets: [
        .target(name: "Domain"),
        .testTarget(name: "DomainTests", dependencies: ["Domain"]),
    ]
)
