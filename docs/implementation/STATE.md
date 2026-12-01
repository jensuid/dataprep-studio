# DataPrep Studio — Implementation State Ledger

> Sumber kebenaran status antar-sesi (protokol `docs/EXECUTION_PROTOCOL.md` §5.3/§5.4).
> Baca dulu di awal sesi; update wajib sebelum menutup sesi. Entri maks ±5 baris + link bukti.

## Status Global

| Item | Nilai |
|---|---|
| Milestone aktif | **P2 — Data Engine & Explore (IN-PROGRESS)** — P2-001..P2-004 DONE; **gate P2 menunggu review independen** (`docs/phase-2/gate-readiness.md`). |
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
| TASK-P2-001 | Import contract hardened (§4.2/§4.4): settings lengkap + Codable replay; tokenizer quote/escape/multiline/BOM/CRLF; malformed policy fail/skip/quarantine (counted + raw text); bounded `ImportReport` (read/skipped/quarantined/omitted + issues, cap 1000); inference semua baris (int/decimal/boolean/date/datetime) + override; source values preserved (`0001`→1→`0001`); `schemaOverride` mengembalikan conversion report. Commit `b84ba94`; 27 test kontrak import, total **118/118** via `./scripts/verify.sh` (2026-12-01). |
| TASK-P2-002 | Preview/profiling contract + runtime metadata (§3.5/§4.3/§5.3): `PreviewQuery` projection + filter/sort/search deterministik, `PreviewPage.totalRows/columns/rowIDs` (identitas baris stabil), page bound configurable; profiling quick/full + `ProfileBasis` + sampling configurable, cache per generation+mode+config, progress/cancel; `ProfileStatistic` decimal/date exact tanpa truncation; `DatasetRuntimeMetadata` metadata-only (tanpa DataFrame, non-Codable). Commit `0256c9f`; 31 test baru, total **149/149** via `./scripts/verify.sh` (2026-12-01). |
| TASK-P2-003 | Result handles + memory budget + export (§5.3/§5.4/§5.6/§4.8): metadata tombstone setelah eviction (schema/order/row count/import config/runtime snapshot), pin/unpin + evict eksplisit, reload dari source+config; estimasi footprint (typed + source frame) + budget LRU (bukan count FIFO), tidak pernah evict pinned/non-recomputable, `MemoryStatus` over-budget; preflight 128 KB sniff (estimasi rows/columns/bytes + rekomendasi); export encoding/null/overwrite eksplisit, menolak path source, artifact metadata, parity round-trip. Commit `41fcc6c`; 14 test baru, total **163/163** via `./scripts/verify.sh` (2026-12-01). |
| TASK-P2-004 | P2 integration suite + gate prep: end-to-end import→quick/full profile→preview query→export→re-import parity (source bytes unchanged); sampled-vs-exact pada `spikes/fixtures/small.csv` 10k (250 sampled vs 10k exact); memory/handle contract; MainActor ticker guard untuk import/full profile/export. Commit `bb32045`; **167/167** via `./scripts/verify.sh` (2026-12-01). Gate readiness: `docs/phase-2/gate-readiness.md` (gate belum direview). |

## Sedang di Tengah

Tidak ada card IN-PROGRESS. P2-001 (118/118), P2-002 (149/149), P2-003 (163/163) ditutup 2026-12-01; card berikutnya P2-004.

## Keputusan Tertunda (DEC-BRIEF)

Tidak ada. (DEC-BRIEF-7/C5 diratifikasi owner — lihat `docs/plan/decision-log.md`.)

## Checklist P2-001 — hasil eksekusi (2026-12-01)

> P2-001 = kontrak **import** (lihat `TASKS.md`). Item non-import ditutup di card lanjutan (P2-002/P2-003); status di bawah adalah status akhir setelah P2-003.

| # | Area | Status P2-001 | Bukti / residual |
|---|---|---|---|
| 1 | Import settings capture | **CLOSED** | `CSVImportConfig` lengkap (delimiter/header/encoding/quote/escape, decimal/thousands, date format+locale, null tokens, empty-string policy, preview-vs-full limit, override per kolom) + Codable round-trip/replay test; engine menyimpan config (`importConfig(for:)`). Residual: belum dipetakan ke `Persistence.ImportConfiguration`/`*.dataprep` (wiring P2-003). |
| 2 | Malformed rows & parser robustness | **CLOSED** | Tokenizer quote/escape/multiline/BOM/CRLF; policy fail/skip/quarantine (counted, raw text); blank line dihitung; `ImportReport` read/skipped/quarantined/omitted + issues (cap 1000 + flag truncated). |
| 3 | Schema/type inference + override | **CLOSED** | Inference memindai semua baris (bukan nilai pertama); int/decimal/boolean/date/datetime dengan separator/format eksplisit; `sourceFrame` mempertahankan nilai asli; override dari sumber (`0001`→1→`0001`); `ColumnConversionReport` success/failed/examples; policy keepOriginal/convertToNull/reject. |
| 4 | Profiling exact vs sampled | **CLOSED by P2-002** | Quick/full mode, `ProfileBasis` (rows total/scanned/sampled + config), sampling configurable, progress/cancel, cache per generation+mode+config; sampled never labeled exact; decimal/date min/max bertipe benar. |
| 5 | Preview pagination + filter/sort/search | **CLOSED by P2-002** | Projection, filter (null semantics terdokumentasi), search case-insensitive, stable sort preview-only; page bounded + `totalRows`/`rowIDs`; sort tidak mengubah urutan dataset. |
| 6 | Layer boundary & runtime separation | **CLOSED (engine) by P2-002** | DataFrame hanya di dalam actor; `DatasetRuntimeMetadata` (status/result/diagnostics/cache/progress type) metadata-only, non-Codable, diaudit via Mirror. Wiring UI menunggu card `[UI]` Explore. |
| 7 | Export parity & source safety | **CLOSED by P2-003** | Encoding + null representation + overwrite opt-in (`.failIfExists` default); tujuan = source selalu ditolak; parity round-trip (quote/newline/null/unicode) + source bytes unchanged teruji. |
| 8 | Main-thread responsiveness | **DEFERRED → P2-004** | Import/profiling berjalan di actor (bukan MainActor), tetapi guard responsivitas terukur baru dibuat di P2-004. |
| 9 | Large-file measured behavior | **CLOSED (documented limitation) by P2-003** | `preflightImport` (sniff 128 KB → estimasi rows/columns/bytes, rekomendasi proceed/previewFirst) + catatan limitasi. Benchmark 1M row/release belum → P2-004. |

## Checklist P2-002 — hasil eksekusi (2026-12-01)

| Area (card) | Status | Bukti / residual |
|---|---|---|
| (a) Pagination deterministik + projection + bounded | **CLOSED** | `PreviewQuery`/`PreviewPage` (`totalRows`, `columns`, `rowIDs`); `maxPreviewRows` configurable; offset/limit & kolom divalidasi; 16 test preview. |
| (b) Filter/sort/search deterministik | **CLOSED** | Operator Domain `FilterOperator`; null ≠ empty; search case-insensitive; sort stabil & preview-only (frame tidak berubah); urutan filter → search → sort → page terdokumentasi + test kombinasi. |
| (c) Profiling exact/sampled + basis + configurable | **CLOSED** | `ProfileMode.quick/.full`, `ProfileBasis` (rowsTotal/rowsScanned/isSampled/config), threshold + sample size configurable; sample tidak pernah dilabeli exact; min/max decimal/date bertipe benar. |
| (d) Compute background, progress/cancel, cache by version | **CLOSED (contract)** | Profiling di actor (bukan MainActor); progress per kolom; `CancellationError` diuji; cache key generation+mode+config + `fromCache`; test cache invalidation. Guard responsivitas terukur: `P2IntegrationTests.testImportProfileExportDoNotBlockMainActor`. |
| (e) Runtime metadata separation | **CLOSED (engine)** | `DatasetRuntimeMetadata`/`ResultMetadata`/`CacheMetadata`/`RuntimeDiagnostic` tanpa DataFrame, tidak Codable, status + diagnostics dari import/override; audit Mirror. UI wiring saat card `[UI]`. |

## Checklist P2-003 — hasil eksekusi (2026-12-01)

| Area (card) | Status | Bukti / residual |
|---|---|---|
| (a) Handle lifecycle / artifact | **CLOSED** | Tombstone metadata (schema/order/counts/config/runtime snapshot), `pin`/`unpin`/`evict`/`reload`, `ExportArtifact`; query data pada evicted → `datasetEvicted` eksplisit. |
| (b) Budget/cost-aware memory policy | **CLOSED** | Estimasi footprint typed + source frame; budget LRU configurable (`0` = unlimited); pinned & non-recomputable tidak pernah dievict; `MemoryStatus` over-budget. Count FIFO dihapus (test lama diganti, alasan di commit). |
| (c) Large-file preflight/limitation | **CLOSED (estimated)** | `preflightImport` sniff 128 KB → estimasi rows/columns/resident bytes vs budget + rekomendasi; bukan jaminan RAM (sesuai §5.6). Benchmark 1M row → P6. |
| (d) Export artifact + safety/parity | **CLOSED** | Encoding/null/overwrite policy; source path selalu ditolak (canonical); atomic write; parity round-trip + source unchanged; `ExportArtifact` row/column/bytes. |

## P2 Gate Readiness

Status: **READY FOR INDEPENDENT REVIEW — belum lulus.** Dokumen lengkap: `docs/phase-2/gate-readiness.md`.

| Exit criterion | Buki | Status |
|---|---|---|
| Import/profile/export integration | `P2IntegrationTests`, total 167/167 | PASS |
| Main-thread responsiveness | ticker guard import/full profile/export | PASS |
| Sampled vs exact labeling | kontrak + fixture 10k | PASS |
| Memory/handle + source safety | lifecycle tests + export bytes check | PASS |

Gate wajib sesi/agent berbeda (§7); reviewer tidak mengubah kode. Keterbukaan: P2-DESIGN/UI belum, benchmark 1M row belum, settings belum dipersist ke project, `reload` tanpa fingerprint, export formatting terbatas.

## Backlog

| Item | Catatan |
|---|---|
| N-15 residual (dark, idle chip pada baris terpilih) | Kontras 3.86:1 (< AA 4.5) pada kombinasi `st-idle` di atas selected row dark; light 4.51:1 borderline. State tidak tampil di shell saat ini. Follow-up kecil sebelum FROZEN berikutnya / REM. Sumber: `docs/phase-1/gate-report-round4.md`. |
| P2-001 residual: persist/replay settings | `CSVImportConfig` belum disatukan dengan `Persistence.ImportConfiguration` dan belum ditulis ke `*.dataprep`; replay dari project belum terbukti. Belum ada card; kandidat wiring P3/project lifecycle. |
| P2-001 residual: `sourceFrame` memory | Import menyimpan typed frame + string source frame (duplikasi); estimasi sudah masuk budget P2-003, pengukuran nyata → benchmark P6/phase berikutnya. |
| P2-001 residual: large-file/perf | Import fixture 10k×10 (`small.csv`) ±5–10 dtk di debug build sesi ini (termasuk profiling); belum release/1M-row benchmark → P6/phase berikutnya. |
| P2-002 residual: preview query scaling | Filter/sort mengevaluasi indeks baris atas seluruh dataset per request (output bounded, sort O(n log n)); benchmark 1M row/UI latency → P6/phase berikutnya. |
| P2-003 residual: eviction uses estimates | Budget memakai estimasi footprint, bukan RSS terukur; spec §5.6 melarang klaim ceiling tanpa benchmark. Validasi angka default 256 MB → P6. |
| P2-003 residual: reload tanpa fingerprint | `reload` menghitung ulang dari source+config, tetapi belum membandingkan fingerprint source; file yang berubah akan tampak sebagai versi generation lama. Fingerprint/staleness → P3. |
| P2-003 residual: export formatting | Tanggal selalu ISO8601 dan decimal memakai representasi Double; opsi format tanggal/decimal di dialog §4.8 belum ada. |
| P2-003 residual: 1M-row benchmark | Preflight memakai heuristik 16 byte/value + ukuran file; belum ada benchmark release/1M row untuk memvalidasi estimasi dan waktu import. → P6. |
| P2-002 residual: default profiling thresholds | Default 100k/10k diwarisi scaffold; belum divalidasi benchmark. Configurable, tetapi angka final menunggu pengukuran P6. |
| P2-002 residual: UI wiring | Preview/profiling/metadata contract belum dikonsumsi UI; menunggu Design Spike Explore FROZEN + card `[UI]`. |

## Card Berikutnya

1. **TASK-P2-GATE — review independen P2** (sesi/agent berbeda, §7): uji `docs/phase-2/gate-readiness.md` terhadap exit criteria, coba patahkan determinisme/null semantics/eviction/export safety; temuan masuk STATE, bukan diperbaiki di sesi review. Reviewer juga memutuskan apakah gate engine boleh lulus sementara P2-DESIGN/UI masih TODO.
