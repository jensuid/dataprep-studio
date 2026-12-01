# DataPrep Studio — Implementation State Ledger

> Sumber kebenaran status antar-sesi (protokol `docs/EXECUTION_PROTOCOL.md` §5.3/§5.4).
> Baca dulu di awal sesi; update wajib sebelum menutup sesi. Entri maks ±5 baris + link bukti.

## Status Global

| Item | Nilai |
|---|---|
| Milestone aktif | **P2 — Data Engine & Explore (IN-PROGRESS)** — P2-001..P2-004 DONE; gate r1 FAIL → remediasi `4890a0f`; **gate r2 FAIL (0 blocking, 7 major)**; TASK-P2-REM-2 pending keputusan owner. |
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
| TASK-P2-REM-1 | Remediasi gate r1: B-01 nama header unik tanpa trap; B-02 `ProfileStatistic` nilai + `ProfileLabel` basis (sampled min/max tidak pernah exact); B-03 cancellation `schemaOverride` tanpa force-unwrap; B-04 tombstone merekam drop/reorder/override + reload replay; M-01 failure count eksak; M-02 `PreviewCell` null/empty/invalid; M-03 quoted-literal + null/empty/token round-trip; M-04 decimal point + date formats; M-08 pin = kontrak in-use. Commit `4890a0f`; 11 test regresi, total **178/178** via `./scripts/verify.sh` (2026-12-01). |

## Sedang di Tengah

Tidak ada card IN-PROGRESS. Gate r2 **FAIL** (2026-12-01): 0 blocking/7 major/4 minor (`docs/phase-2/gate-report-round2.md`). B-01..B-04 dan M-01/M-02/M-08 FIXED; M-03/M-04 PARTIAL; N-01..N-05 major implementasi + N-06/N-07 gap ratifikasi. TASK-P2-REM-2 belum dimulai; menunggu DEC-BRIEF-12/13 dan lingkup.

## Keputusan Tertunda (DEC-BRIEF)

DEC-BRIEF-8/9/10/11 + lingkup REM-1 **diratifikasi owner 2026-12-01** dan dipindahkan ke `docs/plan/decision-log.md`. Dua keputusan baru menunggu owner:

**DEC-BRIEF-12: Deferral M-05 (reload tanpa fingerprint)**
- Konteks: gate r2 N-06 — M-05 tidak tercantum di DEC-BRIEF-11, padahal STATE mengklaim “M-05..M-10 didefer resmi”. Probe: source 2→4 baris, reload sukses dengan `generation=0`, tanpa diagnostic.
- Opsi: **A** ratifikasi deferral resmi (reload selalu recompute; generation tetap; risiko didokumentasikan); **B** implementasikan fingerprint (size/mtime) + `stale`/diagnostic sebelum gate r3.
- Acuan: §4.2/§5.5.
- Status: **MENUNGGU OWNER**.

**DEC-BRIEF-13: Konvensi “quoted = literal”**
- Konteks: gate r2 N-07 — import memperlakukan field ber-quote sebagai literal (`"NA"` ≠ null, `""` = empty) sehingga quoting mengubah arti `EmptyStringPolicy`/null tokens; belum ada ratifikasi/update dokumentasi.
- Opsi: **A** ratifikasi konvensi + dokumentasikan di kontrak import/Spek; **B** tambah flag kompatibilitas `treatQuotedFieldsAsLiteral` (default lama); **C** revert ke perilaku lama.
- Acuan: §4.2 (null tokens & empty-string policy), A2/§8.
- Status: **MENUNGGU OWNER**.

## Checklist P2-001 — hasil eksekusi (2026-12-01)

> **Catatan gate r1 (2026-12-01):** status di bawah adalah status historis sesi P2-001..P2-003. Gate round 1 membuka kembali item yang bertanda **REOPENED/PARTIAL**; lihat `docs/phase-2/gate-report-round1.md`.

> P2-001 = kontrak **import** (lihat `TASKS.md`). Item non-import ditutup di card lanjutan (P2-002/P2-003); status di bawah adalah status akhir setelah P2-003.

| # | Area | Status P2-001 | Bukti / residual |
|---|---|---|---|
| 1 | Import settings capture | **CLOSED** | `CSVImportConfig` lengkap (delimiter/header/encoding/quote/escape, decimal/thousands, date format+locale, null tokens, empty-string policy, preview-vs-full limit, override per kolom) + Codable round-trip/replay test; engine menyimpan config (`importConfig(for:)`). Residual: belum dipetakan ke `Persistence.ImportConfiguration`/`*.dataprep` (wiring P2-003). |
| 2 | Malformed rows & parser robustness | **FIXED (B-01) — r2 pending** | Tokenizer quote/escape/multiline/BOM/CRLF; policy fail/skip/quarantine; report invariant teruji. **Gap:** header collision (`a,a,a_2`) memicu duplikat + trap `SIGILL` (B-01). |
| 3 | Schema/type inference + override | **FIXED (B-03/M-01) — r2 pending** | Inference semua baris, source preservation, override policy ada. **Gap:** force-unwrap crash saat cancellation (B-03); `failed` di-cap 5 padahal 7 kegagalan (M-01). |
| 4 | Profiling exact vs sampled | **FIXED (B-02) — r2 pending** | Quick/full, basis, sampling, cache, progress/cancel ada. **Gap:** min/max dari sample tetap `.exact*` (`isExact == true`) — melanggar §4.3 (B-02). |
| 5 | Preview pagination + filter/sort/search | **FIXED (M-02)** | Projection/filter/search/stable sort/`rowIDs` lulus. **Gap:** null vs empty vs invalid collapse menjadi `""` di cell tampilan (M-02). |
| 6 | Layer boundary & runtime separation | **CLOSED (engine) by P2-002** | DataFrame hanya di dalam actor; `DatasetRuntimeMetadata` (status/result/diagnostics/cache/progress type) metadata-only, non-Codable, diaudit via Mirror. Wiring UI menunggu card `[UI]` Explore. |
| 7 | Export parity & source safety | **PARTIAL (M-03/M-04; N-01..N-03)** | Source safety PASS (langsung + symlink), encoding/null/overwrite ada. **Gap:** null vs empty berubah saat round-trip (M-03); date/decimal type regression (M-04). |
| 8 | Main-thread responsiveness | **DEFERRED → P2-004** | Import/profiling berjalan di actor (bukan MainActor), tetapi guard responsivitas terukur baru dibuat di P2-004. |
| 9 | Large-file measured behavior | **PARTIAL (M-06, menunggu owner)** | Preflight estimasi + rekomendasi ada. **Gap:** §4.2 "MUST be measured" belum; benchmark 1M/release belum → ratifikasi DEC-BRIEF-11. |

## Checklist P2-002 — hasil eksekusi (2026-12-01)

| Area (card) | Status | Bukti / residual |
|---|---|---|
| (a) Pagination deterministik + projection + bounded | **CLOSED** | `PreviewQuery`/`PreviewPage` (`totalRows`, `columns`, `rowIDs`); `maxPreviewRows` configurable; offset/limit & kolom divalidasi; 16 test preview. |
| (b) Filter/sort/search deterministik | **CLOSED** | Operator Domain `FilterOperator`; null ≠ empty; search case-insensitive; sort stabil & preview-only (frame tidak berubah); urutan filter → search → sort → page terdokumentasi + test kombinasi. |
| (c) Profiling exact/sampled + basis + configurable | **FIXED (B-02) — r2 pending** | Mode/basis/config/cache ada. **Gap:** min/max sampled masih `.exact*`; test lama hanya cek `statLabel`. |
| (d) Compute background, progress/cancel, cache by version | **CLOSED (contract)** | Profiling di actor (bukan MainActor); progress per kolom; `CancellationError` diuji; cache key generation+mode+config + `fromCache`; test cache invalidation. Guard responsivitas terukur: `P2IntegrationTests.testImportProfileExportDoNotBlockMainActor`. |
| (e) Runtime metadata separation | **CLOSED (engine)** | `DatasetRuntimeMetadata`/`ResultMetadata`/`CacheMetadata`/`RuntimeDiagnostic` tanpa DataFrame, tidak Codable, status + diagnostics dari import/override; audit Mirror. UI wiring saat card `[UI]`. |

## Checklist P2-003 — hasil eksekusi (2026-12-01)

| Area (card) | Status | Bukti / residual |
|---|---|---|
| (a) Handle lifecycle / artifact | **PARTIAL (B-04 fixed; N-05 edge)** | Tombstone/pin/evict/reload ada. **Gap:** reload mengabaikan drop/reorder/policy dan mengembalikan data lama secara diam-diam (B-04). |
| (b) Budget/cost-aware memory policy | **CLOSED (pin contract DEC-BRIEF-9)** | Estimasi footprint typed + source frame; budget LRU configurable (`0` = unlimited); pinned & non-recomputable tidak pernah dievict; `MemoryStatus` over-budget. Count FIFO dihapus (test lama diganti, alasan di commit). |
| (c) Large-file preflight/limitation | **CLOSED (estimated)** | `preflightImport` sniff 128 KB → estimasi rows/columns/resident bytes vs budget + rekomendasi; bukan jaminan RAM (sesuai §5.6). Benchmark 1M row → P6. |
| (d) Export artifact + safety/parity | **CLOSED** | Encoding/null/overwrite policy; source path selalu ditolak (canonical); atomic write; parity round-trip + source unchanged; `ExportArtifact` row/column/bytes. |

## P2 Gate Readiness

Status: **FAIL r1 → REMEDIATED (commit `4890a0f`); gate round 2 PENDING.** Laporan r1: `docs/phase-2/gate-report-round1.md`. Dokumen `gate-readiness.md` adalah snapshot pra-review.

| Exit criterion | Buki | Status |
|---|---|---|
| Import/profile/export integration | `P2IntegrationTests`, total 167/167 | PASS |
| Main-thread responsiveness | ticker guard import/full profile/export | PASS |
| Sampled vs exact labeling | `sampledValue` + regresi test; tidak pernah exact | **FIXED (B-02)** |
| Memory/handle + source safety | reload replay OK untuk skenario r1; edge `rejectOperation` gagal (N-05) | **PARTIAL (B-04/N-05)** |

**Gate r2 (2026-12-01): FAIL** — 0 blocking/7 major/4 minor (`docs/phase-2/gate-report-round2.md`). FIXED: B-01..B-04, M-01/M-02/M-08. PARTIAL: M-03 (N-01/N-02), M-04 (N-03). Major baru: N-04 (cancellation commit), N-05 (reload reject), N-06 (M-05 deferral tak diratifikasi), N-07 (konvensi quoted=literal). Round 3 setelah REM-2.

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
| Gate r2 N-01/N-02 | Export null vs empty: policy `.emptyString` dan `nullRepresentation` kustom belum round-trip; target REM-2. |
| Gate r2 N-03 | Export belum menghormati `decimalSeparator`/`thousandsSeparator`; target REM-2. |
| Gate r2 N-04 | `schemaOverride` meng-commit mutasi sebelum `CancellationError`; target REM-2 (atomik/rollback). |
| Gate r2 N-05 | Reload gagal untuk config `.rejectOperation` + override `.keepOriginal`; target REM-2. |
| Gate r2 N-08..N-11 | Minor: invalid display, schema vs columnOrder, import preview 100, assertion cancellation state; target REM-2. |
| P2-002 residual: default profiling thresholds | Default 100k/10k diwarisi scaffold; belum divalidasi benchmark. Configurable, tetapi angka final menunggu pengukuran P6. |
| P2-002 residual: UI wiring | Preview/profiling/metadata contract belum dikonsumsi UI; menunggu Design Spike Explore FROZEN + card `[UI]`. |

## Card Berikutnya

1. **TASK-P2-REM-2 — remediasi gate r2** (setelah owner memutuskan DEC-BRIEF-12/13 + lingkup): tutup N-01..N-05 + N-08..N-11 dengan test regresi yang meng-assert nilai/state, lalu gate round 3 independen.
