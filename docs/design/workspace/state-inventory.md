# Workspace — State Inventory

> **Card:** TASK-P3-DESIGN · Matriks state per region. Setiap state wajib punya bukti screenshot di
> `[UI]` TASK-P3-002. Kolom **Source** = kontrak yang membuat state itu nyata (bukan state palsu).

---

## 1. Region & komponen

| Kode | Region | Komponen |
|---|---|---|
| T | Toolbar | title+save status, Add Data, Add Step, Run/Cancel, Undo/Redo (disabled), Export, sidebar toggle, appearance, inspector toggle |
| S | Sidebar | Data Sources, Flow Outline, (collapse) |
| C | Canvas | empty state, grid, node cards, edges, connect rubber band, zoom controls, running strip |
| I | Inspector | header, tabs Config/Preview/Diagnostics, config form, validation banner, before/after, preview table, diagnostics list |

## 2. Matriks state

| ID | Region | State | Trigger nyata | Yang tampil | Aksi tersedia | Source |
|---|---|---|---|---|---|---|
| ST-01 | C | Empty flow | graph tanpa node | judul + hint + Add Data | Add Data | WorkspaceModel.graph |
| ST-02 | C | Single input | import selesai | node input succeeded + counts | Add Step | `ImportResult` + status |
| ST-03 | C | No selection | klik background / Esc | inspector placeholder | pilih node | selection nil |
| ST-04 | C | Node selected | klik node / outline | border accent + fill accent-muted; inspector terbuka | config | selection |
| ST-05 | C | Connect mode | klik port output | rubber band + hint "Click a target input port · Esc to cancel" | target, Esc | `connectingFrom` |
| ST-06 | C | Connect invalid | target melanggar aturan | banner error spesifik; edge tidak dibuat | retry | `GraphValidationError` |
| ST-07 | C | Running | Run | node running/queued badge; Cancel aktif; progress strip "Running 2 of 4" | Cancel | `ExecutionOutcome` progress |
| ST-08 | C | Stale | config/edge/enabled berubah | badge stale + "run to update" pada node + downstream | Run | dirtySet |
| ST-09 | C | Failed | node error | badge failed; downstream "blocked — upstream failed" | fix, Run | outcome.issues |
| ST-10 | C | Cancelled | Cancel | badge cancelled; copy "completed results kept" | Run | outcome.cancelled |
| ST-11 | C | Disabled | toggle | kartu dim + label `disabled · bypass` | enable | node.isEnabled |
| ST-12 | C | Missing input | join/union 1 input | badge warning `Needs 2 inputs`; port kosong terlihat | connect | input count |
| ST-13 | C | Empty result | filter 0 rows | preview `No rows match this step.` | edit | result rowCount 0 |
| ST-14 | C | Zoom limits | fit / + / − | 25–200%; tombol disabled di batas; label persen | fit, 100% | zoom state |
| ST-15 | T | No data | graph kosong | Add Step/Run/Export disabled (terlihat) | Add Data | hasData |
| ST-16 | T | Dirty/stale | stale set non-empty | Run primary; label `3 steps need running` | Run | stale count |
| ST-17 | T | Running | run aktif | Run → Cancel; tombol lain disabled yang aman | Cancel | isRunning |
| ST-18 | T | Undo/Redo | selalu | disabled + help "arrives in P4" | — | not implemented |
| ST-19 | S | Sources empty | belum import | "No data sources yet" + Add Data | Add Data | sources |
| ST-20 | S | Source changed/missing | fingerprint reload? (P3: import only) | badge source `changed`/`missing` bila terdeteksi saat Run | re-import (P4) | RuntimeDiagnostic |
| ST-21 | S | Outline selection | selection berubah | baris outline selected + `aria-selected` | semua aksi node | selection |
| ST-22 | I | No selection | — | "Select a node to configure it." | — | selection |
| ST-23 | I | Config clean | node.operation == draft | form + validation ok; Apply/Revert disabled; Preview enabled (drawn in `prototype.html` S-1) | Preview | draft == saved |
| ST-24 | I | Config dirty | edit control | banner `Unapplied changes`; Apply/Revert aktif | Preview/Apply/Revert | draft != saved |
| ST-25 | I | Config invalid | kolom hilang / nilai salah | validation banner error + field ditandai; Apply disabled | fix | `validateDraft` |
| ST-26 | I | Preview loading | Preview changes | spinner + "Running preview on input…" | — | previewTask |
| ST-27 | I | Before/after | preview/apply selesai | in→out rows/cols, removed/added, failures, sample, lineage label | Apply/Revert | OperationSummary |
| ST-28 | I | Diagnostics empty | tidak ada issue | "No issues for this node." | — | diagnostics |
| ST-29 | I | Diagnostics list | issue/warning/error | severity + code + message; error expandable? (teks penuh) | pilih node | outcome.issues |
| ST-30 | I | Join diagnostics | node join | left/right/matched/unmatched, **duplicate key groups per side**, many-to-many warning only when a key group has >1 row on both sides, output rows | Preview/Run | JoinDiagnostics |
| ST-31 | I | Stale result | result ada tapi node stale | preview hasil lama dengan banner `stale — run to update`; bukan dihapus | Run | stale set |
| ST-32 | I | Preview table | result ada | bounded 100 rows, header `surface-muted`, null/empty/invalid dibedakan, horizontal scroll | Run | DataEngine.preview |
| ST-33 | Layout | 1100×700 | window minimum | sidebar/inspector bisa collapse; toolbar utuh; canvas ≥540 px; tidak ada clipping | toggles | layout |
| ST-34 | Layout | Dark | appearance | semua token dark, kontras AA | — | colorScheme |
| ST-35 | A11y | Keyboard-only | Tab/arrow/Enter | fokus terlihat; outline lengkap; nama node + status diumumkan; menu baris + key map (prototype S-3) | semua aksi | accessibility plan |
| ST-36 | I | Union config | node union + 2 inputs | exact-name, `_source` copy, missing column = NULL, type conflict = error (drawn in `prototype.html` S-2) | Preview/Apply | OperationDraft/engine |

## 3. Transisi penting (dirty & run)

```text
edit draft        → tidak mengubah graph, tidak run
Preview changes   → eksekusi operation pada input handle (tidak commit), summary sebelum→sesudah
Apply             → simpan Operation di node; node+downstream = stale; cache invalidated
Revert            → draft = saved; tidak mengubah status
Run               → eksekusi stale+downstream (topological), status running→succeeded/warning/failed
Cancel            → stop antar-node; hasil selesai dipertahankan; sisanya cancelled
move node         → position-only; status TIDAK berubah (GraphChange.positionChanged)
delete/connect    → edge change: target+downstream stale
disable           → bypass; node+downstream stale
```

## 4. Basis angka (sampled vs exact)

Semua angka node dan join diagnostics adalah **exact setelah Run** (full frame). Preview inspector dibatasi 100 baris, bukan sample statistik. Source partial (preview import) tetap diberi label partial beserta `rowsRead/rowsImported/rowsOmitted`; tidak ada angka sample yang diklaim exact.

## 5. State yang **tidak** diklaim

- Save/open/autosave, undo/redo, recovery → P4.
- Full profile di inspector Workspace → Explore (P2) / P4.
- Row-level diff, histogram, confidence → future.
- Virtualized preview >100 rows / "Show more" → P4.
