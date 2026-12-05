// swift-tools-version:5.9
// DataPrep Studio — P2 engine/Explore + P3 Workspace (spec §5.2+§5.3, §3.3–§3.7).
// TASK-P2-005 adds `DataPrepApp` + `ExploreUI`; TASK-P3-001 adds `Execution`;
// TASK-P3-002 adds `WorkspaceUI` and opens Workspace by default (`--explore` kept).

import PackageDescription

let package = Package(
    name: "DataPrepStudio",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "DataPrepCore", targets: ["Domain", "Persistence", "DataEngine"]),
        .executable(name: "DataPrepApp", targets: ["DataPrepApp"]),
        // TASK-P6-001-BENCH: release-build benchmark harness for the data
        // engine (docs/phase-6/data-engine-benchmarks.md). Benchmark-only —
        // never linked into the app; measured via scripts/bench-engine.sh.
        .executable(name: "DataEngineBench", targets: ["DataEngineBench"]),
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
        // P3 execution engine (TASK-P3-001): deterministic MVP operations and
        // DAG execution on top of DataEngine. No DataFrame crosses this API.
        .target(
            name: "Execution",
            dependencies: ["Domain", "DataEngine"]
        ),
        // P5 learning domain (TASK-P5-003): concept cards + quality hints +
        // session learning state. Model only — depends on Domain only; it must
        // never import SwiftUI, DataEngine or Execution (tests validate the
        // mapping against the real engine in a separate test target).
        .target(
            name: "Learning",
            dependencies: ["Domain"]
        ),
        // P5 guided challenges (TASK-P5-006): curated challenge definitions,
        // deterministic fixture writers and an output-only validator. Depends on
        // Execution only for the public `ResultSnapshot` value type; no UI.
        .target(
            name: "Challenges",
            dependencies: ["Domain", "DataEngine", "Execution"],
            // C1 must import the checked-in Phase 0 bytes, not a regenerated
            // approximation (the fixture is the contract for 19,024/1,938/6,394).
            resources: [.copy("Resources/dirty.csv")]
        ),
        // Explore UI library: design tokens, view model, views, snapshot runner.
        // Kept separate from the executable so tests can import it without
        // depending on a target that owns `main`.
        .target(
            name: "ExploreUI",
            dependencies: ["Domain", "Persistence", "DataEngine"]
        ),
        // P3 Workspace UI library (TASK-P3-002): canvas, outline, inspector.
        // Reuses the FROZEN ExploreUI tokens/components and the P2 sheets.
        .target(
            name: "WorkspaceUI",
            dependencies: ["Domain", "DataEngine", "Execution", "ExploreUI", "Learning", "Challenges"]
        ),
        .executableTarget(
            name: "DataPrepApp",
            dependencies: ["Domain", "DataEngine", "Execution", "Persistence", "ExploreUI", "WorkspaceUI"]
        ),
        .executableTarget(
            name: "DataEngineBench",
            dependencies: ["Domain", "DataEngine", "Execution"]
        ),
        .testTarget(name: "DomainTests", dependencies: ["Domain"]),
        .testTarget(name: "PersistenceTests", dependencies: ["Persistence"]),
        .testTarget(name: "DataEngineTests", dependencies: ["DataEngine"]),
        .testTarget(name: "ExploreUITests", dependencies: ["ExploreUI", "DataEngine", "Domain"]),
        .testTarget(name: "ExecutionTests", dependencies: ["Execution", "DataEngine", "Domain"]),
        // Learning tests may depend on Execution/DataEngine/Persistence to run
        // the real aggregate/unpivot engine and prove content/hint drift-free.
        .testTarget(
            name: "LearningTests",
            dependencies: ["Learning", "Domain", "Persistence", "Execution", "DataEngine"]
        ),
        .testTarget(name: "WorkspaceUITests", dependencies: ["WorkspaceUI", "Learning", "Execution", "DataEngine", "Domain", "ExploreUI", "Persistence", "Challenges"]),
        .testTarget(
            name: "ChallengesTests",
            dependencies: ["Challenges", "Domain", "DataEngine", "Execution"]
        ),
    ]
)
