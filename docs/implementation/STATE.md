# DataPrep Studio — Implementation State Ledger

> Sumber kebenaran status antar-sesi (protokol `docs/EXECUTION_PROTOCOL.md` §5.3/§5.4).
> Baca dulu di awal sesi; update wajib sebelum menutup sesi. Entri maks ±5 baris + link bukti.

## Status Global

| Item | Nilai |
|---|---|
| Milestone aktif | **P2 — Data Engine & Explore (IN-PROGRESS)** — P2-001 drafted, scaffold diaudit, verify hijau |
| Spek acuan | `DataPrep_Studio_Improved_Software_Specification_v2.md` + `docs/plan/01-implementation-plan.md` |
| Phase 0 | SELESAI — Conditional Go; laporan `docs/phase-0/`; spike `spikes/` |
| Protokol eksekusi | **NORMATIF** — `docs/EXECUTION_PROTOCOL.md` (diratifikasi owner) |
| Proses desain | **NORMATIF** — `docs/design/README.md` (diratifikasi owner) |
| Draft kode P1 | `docs/phase-1/draft/` — sudah direview & dieksekusi di TASK-P1-002 (temuan review di "Selesai") |

## Selesai & Terverifikasi

| Item | Bukti |
|---|---|
| Evaluasi harness ClusterLab | `docs/plan/02-harness-evaluation.md` |
| Decision log | `docs/plan/decision-log.md` (C-1..C-4 + distribusi diratifikasi owner) |
| TASK-P1-001 | Repo baseline: git init `main`, `.gitignore`, commit `bcc5044`; `scripts/verify.sh` skeleton (build+test aktif saat Package.swift ada) — verify hijau |
| TASK-P1-002 | Package.swift (Domain saja; target Persistence ditunda ke P1-003 — draft manifest error bila dipakai utuh) + Domain + 23 unit test (Spek §12.1: cycle, port compat, topo, dirty set, Codability) — verify hijau, commit `91de1fb`. Review draft: fix bug `connect()` menolak input pertama `join` (kapasitas-only check); `NodeExecutionStatus` dipastikan tidak Codable (runtime-only, §5.3) |
| TASK-P1-003 | Persistence layer: target `Persistence` + `PersistenceTests` ditambah ke Package.swift; `Sources/Persistence/ProjectModels.swift` (ProjectManifest schemaVersion=1, SourceReference+SourceFingerprint mtime detik-penuh, ImportConfiguration CSV/TSV §4.2, WorkflowDocument, ProjectSnapshot) + `ProjectStore.swift` (atomic save/open `*.dataprep` via `replaceItemAt`, gate schemaVersion + stub migrasi, checkSources ok/changed/missing, relink, error bersih) + 8 test persistence (matriks plan §4) — verify hijau 31/31, commit `2469903`; catatan teknis di §"Sedang di Tengah" |
| TASK-P1-004 | Test matrix P1 lengkap: `Tests/DomainTests/TestMatrixP1Tests.swift` — 12 test baru menutup item matriks plan §4 yang belum tercakup (empty graph clean, linear DAG clean, validasi output-as-source/input-as-target, union 1-input gagal + ≥3-input valid, duplicate edge & missing node via validator, topo diamond DAG, dirtySet fingerprint, Operation round-trip semua case + seluruh vocabularies). Test P1-002 tidak diubah (A4). Total 43/43 hijau via verify.sh (35 Domain + 8 Persistence) |
| TASK-P1-005 | Design Foundation FROZEN: `docs/design/tokens.md` + `shell.html` (draft commit `141000e`; revisi label node per review owner: teks block+ellipsis, node card 168px, ikon 22px, dot status jadi badge sudut; diverifikasi light+dark). Keputusan terkunci di `docs/design/FROZEN.md` — perubahan token selanjutnya butuh review owner eksplisit |
| TASK-P1-005c | Remediasi desain gate r3 (N-14/N-15/N-16/N-18): toolbar hide <1376px + `theme-toggle` no-shrink, token N-15 terkomposit + chip/row bg `color-mix`, ARIA tabpanel/roving tabindex/Home-End/`aria-current`, collapse gabungan. **Re-freeze #3 final**; C5/DEC-BRIEF-7 diratifikasi owner. Commit `747de84`; `scripts/verify.sh` hijau 70/70 (2026-11-30). |
| TASK-P1-REM-2 | Remediasi kode gate r3 (N-17): `GraphValidator.parseInputPortIndex` kanonik ASCII ketat dipakai bersama validator + `FlowGraph.connect`; test duplikat logis/grammar/overflow + persistence reopen/save rejection. Commit `9f54da0`; `scripts/verify.sh` hijau 70/70 (2026-11-30). |
| TASK-P1-GATE (round 4) | **PASS**. Round 3 FAIL (`56524cc`); remediasi N-14..N-18 verified (`1f7f699`, 70/70). Round 4 direview 2026-12-01 (`docs/phase-1/gate-report-round4.md`): N-14/N-16/N-17/N-18 tertutup dengan bukti; N-15 tertutup untuk pasangan yang diklaim `tokens.md` dengan caveat residual non-blocking (dark idle chip selected row 3.86:1, state tidak tampil). Owner mengonfirmasi penerimaan independensi §7 untuk review ini; gate ditutup, tag `p1-gate` dibuat. |

## Sedang di Tengah

| ID | Card | Langkah aktif | File disentuh | Verifikasi terakhir | Bloker | Updated |
|---|---|---|---|---|---|---|
| TASK-P2-001 | Engine contract hardening — import | Audit scaffold vs §4.2/§4.3/§5.2/§5.3 selesai; checklist P2-001 durabel disiapkan di bawah. Belum masuk implementasi fitur P2-001. | `docs/implementation/{STATE,TASKS}.md` (audit/planning only) | `./scripts/verify.sh` PASS (91/91, 2026-12-01, tidak diubah sesi ini) | Belum: (a) CSV/TSV import settings lengkap + malformed-row policy + encoding/delimiter/quote/escape/header; (b) Profiling exact vs sampled dengan ambang eksplisit sesuai §4.3/§5.6; (c) Preview pagination + filter/sort/search contract; (d) Memory policy berbasis budget (bukan count FIFO saja); (e) Integration tests P2 exit. Dipisah ke P2-002/P2-003. | 2026-12-01 |

## Keputusan Tertunda (DEC-BRIEF)

Tidak ada. (DEC-BRIEF-7/C5 diratifikasi owner — lihat `docs/plan/decision-log.md`.)

## Checklist P2-001 (Durable — audit scaffold, belum implementasi)

> Tujuan: bekukan gap audit P2-001 sebagai acuan eksekusi. Verifikasi saat implementasi; sesi ini tidak menambah fitur/runtime behavior.

| # | Area | Requirement (spek) | Status scaffold | Gap / bukti |
|---|---|---|---|---|
| 1 | Import settings capture | §4.2: delimiter, header on/off, encoding where supported, decimal/thousands separators where applicable, date parsing format/locale where needed, preview sample, per-column inferred type with ability to override, null tokens and empty-string policy, row limit for preview only/full import explicit choice. Settings direkam agar reopening/refresh reproducible. | Sebagian | `CSVImportConfig` punya delimiter/header/encoding/missingValueTokens. Belum: quote/escape char config, decimal/thousands, date format/locale, preview-row-limit vs full-load explicit contract, empty-string policy terpisah dari missing tokens, import-settings artifact yang persisted/replayable. |
| 2 | Malformed rows & parser robustness | §4.2: handle malformed rows with clear policy: fail, skip with count, or quarantine/report. Never silently discard rows. Large-file behavior MUST be measured; if cannot safely load full file, explain limitation before starting. | Gap | `CSVImport` parser sederhana (split/manual quote walk) tanpa policy fail/skip/quarantine, tanpa row-error report/count di `ImportResult`. Tidak ada limitation signaling pre-load. |
| 3 | Schema/type inference + override contract | §4.2: per-column inferred type with ability to override. Preserve original source values until a user explicitly applies a type conversion. | Sebagian | `detectColumnType` + `applyTypeOverrides` ada; `ColumnType.decimal` selaras spek. Belum: kontrak "original source values preserved" eksplisit di API/result, override recorded as reproducible setting, type-conversion semantics terhubung ke §4.4. |
| 4 | Profiling exact vs sampled | §4.3: profiling for columns including sampled/exact basis; full column scan for type inference/sample profile when appropriate. Quick profile after load; full profiling on demand. Sampling default 10k rows configurable. Compute in background; never block main thread. Cache by dataset version. Progress/cancellation. Never label sample-derived as exact. | Sebagian | `DataProfiler` punya `sampleThreshold`/`sampleSize`, deterministic sample, label exact/sampled. Gap: basis row-count/explanation belum jadi kontrak UI-ready yang lengkap, quick/full modes belum ada, cancellation/progress belum ada, cache-by-dataset-version belum ada, configurable sampling policy belum surfaced. |
| 5 | Preview pagination + filter/sort/search | §3.5: bounded previews; never instantiate full dataset as SwiftUI rows. §4.3: sort, filter, search in preview. | Sebagian | `PreviewPageGenerator.generatePage` + `DataEngine.preview(offset:limit:)` ada. Gap: filter/sort/search API contract belum ada, deterministik ordering contract belum terkunci, projection/bounded-result semantics belum terdokumentasi di API. |
| 6 | Layer boundary & runtime separation | §5.2: Domain pure/no SwiftUI/no direct file I/O; Application coordinates; Infrastructure TabularData/file/persistence/scheduling/caches; Presentation no heavy computation in view bodies. §5.3: separate persistent graph config from runtime execution state. Runtime state not serialized as graph: execution status, last successful result metadata, error/warning diagnostics, dataset handle/snapshot ref, profile result, progress/cancellation state, cache metadata. No DataFrame in persistent FlowNode, not in Equatable comparisons or SwiftUI-observed graph state. | Sebagian | Boundary package ada (Domain/DataEngine/Persistence). `ResultHandle`/actor isolation ada; `NodeExecutionStatus` runtime-only. Gap: runtime metadata model belum lengkap/explicit (progress, cancellation, diagnostics, cache metadata), perlu audit bahwa tidak ada DataFrame di model graph/UI-observed state saat UI nanti. |
| 7 | Export parity & source safety | §4.8: CSV export; choose delimiter/encoding/header; exported data must match current node output exactly; original source files never modified by export. Confirm before overwriting existing file. | Sebagian | `CSVExport` atomic write temp+rename, delimiter/header config. Gap: encoding option di export settings belum lengkap, overwrite confirmation contract di layer aplikasi/UI, parity tests vs current node output, verifikasi source unchanged. |
| 8 | Main-thread responsiveness / background work | §3.5: UI never blocks on parsing, profiling, or full-dataset materialization. §9.2: no blocking work on main actor. | Belum diverifikasi | `DataEngine` adalah actor; ini membantu, tapi belum ada test/guard yang membuktikan import/profile/export path tidak memblok main actor pada fixture representatif. |
| 9 | Large-file measured behavior | §4.2: provide fast preview, then allow full dataset load. Large-file behavior MUST be measured. If selected engine cannot safely load full file, explain limitation before starting. | Gap | Belum ada preview-then-full-load workflow contract, size/memory preflight signal, atau benchmark evidence untuk batas aman. |

## Backlog

| Item | Catatan |
|---|---|
| N-15 residual (dark, idle chip pada baris terpilih) | Kontras 3.86:1 (< AA 4.5) pada kombinasi `st-idle` di atas selected row dark; light 4.51:1 borderline. State tidak tampil di shell saat ini. Follow-up kecil sebelum FROZEN berikutnya / REM. Sumber: `docs/phase-1/gate-report-round4.md`. |

## Card Berikutnya

1. **TASK-P2-001** — Hardening kontrak import/profiling/preview/export sesuai checklist di atas. Fokus: item 1-5,7,8 yang bisa ditutup di engine contract tanpa UI. Jangan mulai P2-DESIGN polish sebelum kontrak stabil.
2. **TASK-P2-002** — Execution/result-handle lifecycle & observability boundary (dipisah dari P2-001). Cakup: runtime metadata model (status/result metadata/error-warning diagnostics/dataset handle-snapshot ref/profile result/progress-cancellation/cache metadata), cancel/progress contract, background execution boundary proof, main-actor responsiveness guard.
3. **TASK-P2-003** — Memory budget policy & eviction (dipisah dari P2-001). Cakup: budget berbasis footprint/cost-aware (bukan count FIFO saja), never evict in-use, metadata terpisah, evicted recomputable from source+config, preflight/limitation signal untuk large-file.
4. **TASK-P2-DESIGN** — Design Spike Explore (D) setelah kontrak P2-001/P2-002 cukup stabil untuk import/preview/profiling/export. |
