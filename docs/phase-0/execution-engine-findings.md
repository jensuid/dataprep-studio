# Phase 0 — Execution Engine Findings

**Prototype:** `spikes/ExecutionEngineSpike/main.swift`
**Transcript:** `spikes/benchmarks/execution-engine-run1.txt` (exit 0, ALL CHECKS PASSED)
**Design under test:** actor-owned ExecutionCoordinator per spec §5.4–5.5.

## 1. Architecture validated

```
Graph (Codable, value type — persistent config, no runtime state)
  └── Engine (actor — owns cache, cache keys, generation counter, execution)
        ├── topoOrder(target:)       — DFS with cycle detection
        ├── run(target:graph:)       — topological, incremental, atomic publish
        └── execute(node:inputs:)    — operation adapter (TabularData in production)
```

Communication to the UI: `[NodeID: NodeStatus]` and result **metadata** only. All mutable state lives inside the actor.

## 2. Verified findings (6 scenarios)

- **E-1 (verified):** Topological execution with cycle detection works; a full 5-node DAG runs with every node `succeeded`.
- **E-2 (verified — bug found & fixed):** A **disabled node's cached result was silently reused** by downstream nodes. Disabling a step must invalidate its cache entry. → maps to spec §12.1 "cache invalidation" test.
- **E-3 (verified — bug found & fixed):** When an upstream node was **cancelled**, downstream nodes attempted execution and failed with a spurious `configInvalid` error. Correct behavior: downstream becomes `stale` without attempting.
- **E-4 (verified — bug found & fixed):** Stale/failed status was only kept in a per-run dictionary, not persisted into the result cache — downstream saw the old `.succeeded` status and **recomputed from stale input**. Status must be written into the cache atomically with status transitions.
- **E-5 (verified):** **Cancellation is clean**: checkpoints before/after work; cancelled run leaves no partial result for the target node; downstream is `stale`, not `failed`.
- **E-6 (verified):** **Error propagation preserves the previous valid result** — a failing configuration leaves the output node's last good result intact (spec §10: "never replace a valid previous result with a partial or corrupted result").
- **E-7 (verified):** Cache key includes node configuration + upstream fingerprints; **canvas position changes do not recompute** (scenario 3).
- **E-8 (verified):** Incremental execution: editing one node recomputes only it + downstream; other branches stay cached (near-zero wall time on cached paths).
- **E-9 (verified):** No `@unchecked Sendable` was needed anywhere in the spike.

## 3. DataFrame ownership (compile-time finding)

`TabularData.DataFrame` is **not Sendable**. A `@Sendable` closure capturing a DataFrame fails to compile with:
`type 'DataFrame' does not conform to the 'Sendable' protocol` (Xcode 15.2, Swift 5.9.2).

Adopted boundary (to be enforced in Phase 1+):

1. DataFrames are created, transformed, and stored **only inside the Engine actor**.
2. Results published to the UI are immutable metadata (row/col counts, schema, profile, preview page values).
3. Preview page extraction happens inside the actor; the UI receives `[String?]` page data.
4. No `@unchecked Sendable` anywhere; if one is ever proposed, it requires a written safety argument and tests (spec §14.8).

## 4. Concurrency policy

- Spike runs operations serially inside one actor (spec's "initial implementation policy: prefer correctness and bounded execution").
- Bounded parallelism (independent branches concurrently) is **deferred** until Phase 3 with profiling; the actor design does not preclude it (per-branch task groups writing only through the actor).

## 5. Assumptions / limitations

- Spike used a lightweight `Table` value type as payload; real DataFrame integration through the adapter is the main Phase 2 work item.
- Single execution generation counter is sufficient for the spike; production needs request-ID superseding (spec §5.5 debounce/apply rules).
- Warning status (`succeeded with warnings`) modeled but not exercised — needs quality-diagnostics integration in Phase 3.

## 6. Mapping to Phase 1 tests (from bugs found)

Required unit tests (spec §12.1):
1. Disabled node invalidates its cache; downstream recomputes.
2. Cancelled upstream → downstream stale (no spurious failure).
3. Stale status persists in cache; downstream never recomputes from stale input.
4. Failed upstream → previous valid output preserved.
5. Position-only edit → zero recompute.
