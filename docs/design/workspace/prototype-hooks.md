# Workspace — Prototype Hooks (wiring map)

> **Card:** TASK-P3-DESIGN · ID anotasi di `prototype.html`/`wireframes.html` → view, model state,
> dan panggilan engine. Ditulis agar `[UI]` TASK-P3-002 tidak mengarang kontrak.

---

## 1. State model (satu sumber)

```swift
@MainActor final class WorkspaceModel: ObservableObject {
    // Persistent-ish graph (Domain types; no DataFrame)
    @Published var graph: FlowGraph                 // nodes + edges + positions + Operation
    @Published var bindings: [NodeID: ResultHandle] // runtime only (input nodes)
    // Runtime only
    @Published var statuses: [NodeID: NodeExecutionStatus]
    @Published var results: [NodeID: NodeExecutionResult]
    @Published var issues: [GraphIssue]
    @Published var selection: NodeID?
    @Published var connectingFrom: NodeID?
    @Published var stale: Set<NodeID>
    // Inspector draft
    @Published var draft: OperationDraft            // staged; never written per keystroke
    // UI
    @Published var sidebarCollapsed, inspectorCollapsed: Bool
    @Published var inspectorTab: InspectorTab        // .config/.preview/.diagnostics
    @Published var runState: RunState                // .idle/.running/.cancelled
}
```

Aturan: `graph` adalah satu-satunya sumber konfigurasi node; `draft` adalah salinan sementara;
tidak ada `DataFrame`/handle di `FlowNode`, `NodeExecutionResult` hanya nilai sendable.

## 2. Peta anotasi

| ID | Elemen | View | Aksi / API |
|---|---|---|---|
| T-01 | Add Data | `WorkspaceRootView` toolbar | buka `ImportDraft` (ExploreUI) → `ImportSheetView`; selesai → `addInputNode(handle:result:name:)` |
| T-02 | Add Step | toolbar menu | `WorkspaceModel.addStep(kind:after:)`; disabled bila tidak ada selection/target |
| T-03 | Run | toolbar | `run(targets:)` → `ExecutionEngine.execute(graph:bindings:targets:)` |
| T-04 | Cancel | toolbar | `cancel()` → `ExecutionEngine.cancel()`; status cancelled |
| T-05 | Export | toolbar | `exportContext(for:)` → `ExportDraft`/`ExportSheetView` (reuse P2) |
| T-06 | Undo/Redo | toolbar | disabled; help "Undo arrives in P4" |
| T-07 | Sidebar toggle | toolbar | `sidebarCollapsed.toggle()` |
| T-08 | Inspector toggle | toolbar | `inspectorCollapsed.toggle()` |
| T-09 | Appearance | toolbar | `appearanceOverride` (palette) |
| S-01 | Data Sources | sidebar | daftar `sources` (handle/name/schema/counts) |
| S-02 | Source row | sidebar | `selectSource(handle)` → selection = input node; preview source |
| S-03 | Flow Outline | sidebar | urutan topologis; tiap baris = aksi node |
| S-04 | Outline row | sidebar | `selectNode(id)`, Enter focus inspector |
| S-05 | Outline context menu | sidebar | Rename / Duplicate / Disable / Delete / Run from here / Connect to… (Shift+F10; key map: Tab toolbar→sources→outline→canvas→inspector, ↑/↓ selection, Enter configure, Esc cancel, ⌘⇧A Add Step, ⌘R Run) |
| C-01 | Canvas background | `FlowCanvasView` | drag = pan; klik = clear selection; scroll/pinch = zoom |
| C-02 | Fit / 100% / + / − | overlay canvas | `zoom = fitScale` / 1.0 / clamp(0.25...2.0) |
| C-03 | Node card | `NodeCardView` | klik = select; drag = `moveNode` (`GraphChange.positionChanged`, tidak stale) |
| C-04 | Output port | node | klik = mulai connect (`connectingFrom = id`) |
| C-05 | Input port | node | klik saat connecting = `connect(from:to:)` → validasi `FlowGraph.connect` + `GraphValidator`; gagal → banner error |
| C-06 | Edge | canvas | klik = pilih edge? (P3: hanya visual; disconnect via context menu/outline) |
| C-07 | Running strip | canvas top | "Running {n} of {m}" + Cancel |
| C-08 | Empty canvas | canvas | Add Data |
| I-01 | Inspector tabs | inspector | `inspectorTab` |
| I-02 | Config form | `OperationEditorView` | `draft` binding; **tidak** memanggil engine |
| I-03 | Validation | inspector | `validateDraft()` lokal (schema upstream) + `ExecutionEngine.validate` untuk config |
| I-04 | Preview changes | inspector | `previewChanges()` → `executeOperation(draft.operation, on: upstream.handle, nodeID:)`; tidak commit |
| I-05 | Apply | inspector | `applyDraft()` → update `graph.updateNode`; `markStale(node + downstream)`; `invalidate` cache; **tidak** run |
| I-06 | Apply & Run | inspector | `applyDraft()` lalu `run(targets: stale ∪ downstream)` |
| I-07 | Revert | inspector | `draft = saved`; status node tidak berubah |
| I-08 | Preview table | `NodePreviewView` | `DataEngine.preview(handle:offset:limit:)` bounded 100; render null/empty/invalid |
| I-09 | Before/after | `OperationSummaryView` | `NodeExecutionResult.summary` + `joinDiagnostics` |
| I-10 | Diagnostics | `NodeDiagnosticsView` | `NodeExecutionResult.diagnostics` + `issues` + `lastError` |
| I-11 | Join right input | join editor | picker `other nodes` → `connect(from:to:targetPort:"in-1")`; tampilkan status port |
| I-12 | Join preview | join editor | butuh dua upstream result/handle; jika belum → "Run upstream steps first" |
| E-01 | Execution statuses | model | progress callback/outcome → `statuses`; node+outline |
| E-02 | Stale | model | `GraphChange.configurationChanged/edgeChanged/enabledStateChanged/nodeRemoved` → `dirtySet` |
| E-03 | Source safety | engine | export menolak path source (P2 contract) |

## 3. Operasi → editor field

| Operation | Field wajib | Advanced (collapsed) |
|---|---|---|
| filter | column (picker), operator (menu), value (field; hidden untuk null/empty) | case sensitivity? (P3: fixed case-sensitive, copy) |
| selectColumns | mode Keep/Remove + column checkboxes (urutan source) | reorder (P4) |
| stringCleanup | column, mode checkboxes (trim/collapse/upper/lower/title) | — |
| nullHandling | column, policy (keep/replace/remove rows), value (replace) | parse sebagai tipe kolom (copy) |
| dedupe | key columns (All / selected), keep First/Last | — |
| typeConversion | column, target type, invalid policy, date format (date/datetime) | locale (fixed `en_US_POSIX`, copy) |
| splitColumn | column, delimiter, output names (comma list, N = segments) | missing segment = NULL (copy) |
| join | kind Inner/Left, right input picker, key pairs (add/remove), collision copy | null-key behavior (fixed, copy) |
| union | mode exact-name, second+ inputs list (P3: 2) | `_source` = `input_1..n` in input order, unique suffix `_source_2` if taken; missing column = NULL; same-name type conflict = error |

## 4. Engine calls (final nama)

- `ExecutionEngine.execute(graph:bindings:targets:) async -> ExecutionOutcome`
- `ExecutionEngine.executeOperation(_:on:nodeID:) async throws -> NodeExecutionResult`
- `ExecutionEngine.validate(graph:bindings:) -> [GraphIssue]`
- `ExecutionEngine.invalidate(nodes:)`, `.cancel()`
- `DataEngine.preview(handle:offset:limit:)`, `.schema(for:)`, `.rowCount(for:)`, `.pin/unpin/removeDataset`
- Import/export: `ImportDraft` + `ImportSheetView`, `ExportContext` + `ExportDraft` + `ExportSheetView`
  (reuse P2; jangan menduplikasi).

## 5. Aturan wiring

1. Tidak ada operasi engine dari `body` view; semua lewat model/task.
2. Preview draft tidak boleh mengubah `graph`/`statuses` node.
3. Apply tidak boleh menjalankan seluruh pipeline; hanya menandai stale.
4. Cancel harus menghentikan antar-node; result selesai tetap tersedia.
5. Snapshot runner memakai model helper (`setForSnapshot`) yang hanya mengubah state tampilan,
   bukan mengarang hasil engine.
