# P5 — Prototype Hooks

> **Card:** TASK-P5-DESIGN · ID/annotation di `prototype.html`/`wireframes.html` → calon view,
> model, dan engine call untuk `[UI]` P5-004/P5-005. **Bukan janji API**: nama model/engine di
> bawah adalah usulan di atas Workspace FROZEN + kontrak P5-001; rekonsiliasi dengan kode saat
> implementasi. Hook ditulis sebagai `data-hook="…"` di prototipe.

---

## 1. Learning layer

| Hook | Elemen | Calon implementasi | Sumber data |
|---|---|---|---|
| `WX.learner.toggle` | Toolbar Learner Mode | `Button` + `@AppStorage/ProjectSettings`; `accessibilityValue(on/off)` | setting sesi/project (Q7) |
| `WX.learner.menu` | Menu `Show learning for …` | `Menu` di toolbar; item per node terpilih | `LearningState.dismissedCards` |
| `AG.header.learn` / `UN.header.learn` | Tombol `Learn` di header | `Button` 24×24, `aria-expanded` versi native; fokus pertama inspector | `LearningState.isCardExpanded(kind)` |
| `AG.card` / `UN.card` | Concept card (collapsed/expanded) | `DisclosureGroup`-style view in-flow; tanpa overlay; max tinggi 40% + `ScrollView` internal | `ConceptCardContent` (P5-003) + `LearningState` |
| `AG.card.dismiss` | Dismiss card | `Button`; set `dismissedCards.insert(kind)`; fokus ke header Learn | `LearningState` |
| `AG.card.learnMore` | Learn more | Sheet (`sheet(item:)`) berisi teks panjang; `Esc` menutup; fokus balik | konten P5-003 (tanpa network) |
| `AG.hint` / `UN.hint` | Quality hint | View satu baris, `role=.status`/native announcement | `Diagnostic` + basis |
| `AG.hint.showDetails` | Show details | Pindah tab ke Diagnostics (bukan dialog) | `selectedTab = .diagnostics` |
| `AG.hint.dismiss` / `UN.hint.dismiss` | Dismiss hint | `Button`; simpan `dismissedHintIDs`; badge/Diagnostics tetap | `LearningState.dismissedHints` |
| `AG.hint.reopen` / `UN.hint.reopen` | `Hints (n)` chip | `Button` di header; buka hint read-only | `LearningState.dismissedHints` |

**Aturan:** card/hint tidak pernah mengubah `Operation`, tidak memanggil engine, tidak memicu
preview/run. `Learn more` hanya membaca konten.

## 2. Aggregate inspector

| Hook | Elemen | Calon implementasi | Engine/model |
|---|---|---|---|
| `AG.header` | Title + kind | `InspectorHeader(title: "Aggregate", kind: …)` | `NodeKind.aggregate` |
| `AG.groupby.list` | Daftar Group by | list reorderable (native `.onMove`/tombol); 1..n | `draft.aggregateGroupBy: [String]` |
| `AG.groupby.add` | Add column | `Menu` berisi kolom input yang belum dipakai | `draftLeftSchema` |
| `AG.groupby.row` | Baris kolom | teks + type chip + remove 24×24; `⌘↑/⌘↓` reorder | `AggregatePlan` ordering |
| `AG.groupby.remove` | Remove | tombol/`Delete`; minimal 1 kolom saat Apply | `draft.aggregateGroupBy` |
| `AG.measures.list` | Daftar measure | baris 28–32 px; urut sesuai output | `draft.aggregateMeasures: [AggregateMeasure]` |
| `AG.measures.add` | Add measure | default `countStar` (paling aman) | `AggregateMeasure(function: .countStar)` |
| `AG.measure.function` | Function picker | 7 pilihan `AggregateFunction`; label displayName | `AggregateFunction` |
| `AG.measure.column` | Column picker | disabled untuk `countStar` (`All rows`); filter tipe untuk sum/avg/min/max? (validasi, bukan filter diam-diam) | `AggregateMeasure.column` |
| `AG.measure.output` | Nama output (read-only) | hasil `AggregatePlan` naming + suffix | `AggregateOutputColumn.spec.name` |
| `AG.measure.remove` | Remove measure | tombol/`Delete` | draft |
| `AG.output.columns` | Tabel output columns | nama + tipe + group columns dulu | `AggregatePlan.schema` |
| `AG.null.disclosure` | `How NULLs are counted` | disclosure; teks persis kontrak | copy deck |
| `AG.validation` | Banner validasi | error/warning/info dari `AggregatePlan`/`validateDraft` | `AggregatePlanError` |
| `AG.footer.preview` | Preview changes | eksekusi operation pada input handle (tidak commit) | `WorkspaceModel.previewChanges()` |
| `AG.footer.apply` | Apply | commit `Operation.aggregate(groupBy:measures:)`; node + downstream stale | `WorkspaceModel.applyDraft()` |
| `AG.footer.revert` | Revert | `draft = saved` | `WorkspaceModel.revertDraft()` |
| `AG.preview.summary` | Before/after | `7,992 → 9`, `12 → 5` + `9 groups` | `OperationSummary` |
| `AG.preview.sample` | Tabel 9 grup | bounded 100; NULL group ditandai ikon+teks | `DataEngine.preview` |
| `AG.diag.list` | Diagnostics | severity + code + message + basis | `NodeExecutionStatus`/issues |

## 3. Unpivot inspector

| Hook | Elemen | Calon implementasi | Engine/model |
|---|---|---|---|
| `UN.header` | Title + kind | `InspectorHeader(title: "Unpivot", kind: …)` | `NodeKind.unpivot` (P5-002) |
| `UN.columns.search` | Search | `TextField` filter nama kolom (view-only) | `draftLeftSchema` |
| `UN.columns.list` | Daftar kolom | list multi-select, 28 px, scroll maks. 8 baris | `UnpivotDraft.selectedColumns: Set<String>` |
| `UN.columns.row` | Baris kolom | checkbox + nama + type chip + null rate (opsional) | `ColumnSpec` |
| `UN.columns.selectAll` | Select all | pilih semua kolom yang terlihat (filter aktif) | draft |
| `UN.columns.clear` | Clear | kosongkan pilihan | draft |
| `UN.columns.count` | `2 of 12 selected` | mono 12 | draft |
| `UN.kept` | Kept columns | read-only chips: kolom yang tidak dipilih | `inputSchema - selected` |
| `UN.name` | Name column | field default `name`; validasi bentrok | `UnpivotDraft.nameColumn` |
| `UN.value` | Value column | field default `value`; validasi bentrok | `UnpivotDraft.valueColumn` |
| `UN.type` | Value type | computed: satu tipe / `string` saat bentrok | `UnpivotDraft.valueType` (P5-002) |
| `UN.conflict` | Type conflict banner | warning + daftar tipe sumber; Apply enabled | `unpivot.mixedTypes` (P5-002) |
| `UN.output.count` | Output count | `9 rows → 18 rows · 5 columns` | `UnpivotPlan` (P5-002) |
| `UN.footer.*` | Footer | sama dengan Aggregate (staged) | `WorkspaceModel` |

**Kontrak engine (P5-002, final):** value memakai tipe yang sama bila semua kolom terpilih satu
tipe; bila bentrok → string + warning `unpivot.mixedTypes` (Apply tetap enabled). `nameColumn` adalah
provenance kolom; engine **tidak** menambahkan `_source`; seluruh kolom tidak terpilih dipertahankan
(termasuk `count`). Q4/Q5 tinggal diratifikasi owner pada FROZEN.

## 4. Node & canvas

| Hook | Elemen | Calon implementasi | Catatan |
|---|---|---|---|
| `NODE.aggregate` | Node card | `NodeCardView(style: proposalAggregateStyle)` | warna/ikon **pending** Q1; sementara `text-secondary` + ikon |
| `NODE.unpivot` | Node card | idem | idem |
| `NODE.status.badge` | Badge status | FROZEN `NodeStatusStyle` | warning/stale/disabled |
| `NODE.counts` | `9 × 5` | `type/mono` 12 | hasil run |

## 5. Annotation ↔ frame

| Annotation di wireframes | Frame | Hook |
|---|---|---|
| A1 | WF-01/02 | `AG.header.learn`, `AG.card` |
| A2 | WF-04/05 | `AG.hint`, `AG.hint.dismiss` |
| A3 | WF-02 | `AG.groupby.list`, `AG.measures.list` |
| A4 | WF-09/10 | `UN.columns.list`, `UN.columns.count` |
| A5 | WF-11 | `UN.conflict`, `UN.type` |
| A6 | semua | footer `AG.footer.*` / `UN.footer.*` |
| A7 | WF-15 | `WX.learner.toggle` |
| A8 | WF-14 | layout 1100×700 (native split view) |

## 6. Yang tidak boleh dilakukan implementasi (dari hook ini)

- Menjalankan pipeline saat mengetik/mengubah measure (§3.4) — selalu staged + Preview.
- Menyimpan pilihan kolom unpivot sebagai bagian dari `Operation` sebelum Apply.
- Mengubah `Operation` dari concept card/hint.
- Menambah `NodeStyle` FROZEN untuk aggregate/unpivot sebelum Q1 disetujui.
- Memakai `Sampled`/`exact` tanpa menyebut basis; angka preview tidak boleh diklaim exact run.
