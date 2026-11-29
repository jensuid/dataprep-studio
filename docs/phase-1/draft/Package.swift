// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DataPrepStudio",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "DataPrepCore", targets: ["Domain", "Persistence"]),
    ],
    targets: [
        .target(name: "Domain"),
        .target(name: "Persistence", dependencies: ["Domain"]),
        .testTarget(name: "DomainTests", dependencies: ["Domain"]),
        .testTarget(name: "PersistenceTests", dependencies: ["Domain", "Persistence"]),
    ]
)
