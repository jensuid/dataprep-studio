# DataPrep Studio — Implementation State Ledger

> Sumber kebenaran status antar-sesi (protokol `docs/EXECUTION_PROTOCOL.md` §5.3/§5.4).
> Baca dulu di awal sesi; update wajib sebelum menutup sesi. Entri maks ±5 baris + link bukti.

## Status Global

| Item | Nilai |
|---|---|
| Milestone aktif | **P2 — Data Engine & Explore (IN-PROGRESS)** — P2-001 (import contract) DONE; card berikutnya P2-002 (preview/profiling/observability). |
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

## Sedang di Tengah

Tidak ada card IN-PROGRESS. P2-001 ditutup 2026-12-01 (verify 118/118); P2-002 belum dimulai.

## Keputusan Tertunda (DEC-BRIEF)

Tidak ada. (DEC-BRIEF-7/C5 diratifikasi owner — lihat `docs/plan/decision-log.md`.)

## Checklist P2-001 — hasil eksekusi (2026-12-01)

> P2-001 = kontrak **import** (lihat `TASKS.md`). Item checklist yang bukan import dipindah eksplisit ke P2-002/P2-003 dan **tidak** diklaim selesai di sesi ini.

| # | Area | Status P2-001 | Bukti / residual |
|---|---|---|---|
| 1 | Import settings capture | **CLOSED** | `CSVImportConfig` lengkap (delimiter/header/encoding/quote/escape, decimal/thousands, date format+locale, null tokens, empty-string policy, preview-vs-full limit, override per kolom) + Codable round-trip/replay test; engine menyimpan config (`importConfig(for:)`). Residual: belum dipetakan ke `Persistence.ImportConfiguration`/`*.dataprep` (wiring P2-002/003). |
| 2 | Malformed rows & parser robustness | **CLOSED** | Tokenizer quote/escape/multiline/BOM/CRLF; policy fail/skip/quarantine (counted, raw text); blank line dihitung; `ImportReport` read/skipped/quarantined/omitted + issues (cap 1000 + flag truncated). |
| 3 | Schema/type inference + override | **CLOSED** | Inference memindai semua baris (bukan nilai pertama); int/decimal/boolean/date/datetime dengan separator/format eksplisit; `sourceFrame` mempertahankan nilai asli; override dari sumber (`0001`→1→`0001`); `ColumnConversionReport` success/failed/examples; policy keepOriginal/convertToNull/reject. |
| 4 | Profiling exact vs sampled | **DEFERRED → P2-002** | Scaffold ada (ambang 100k/10k, label sampled). Belum: quick/full mode, cancel/progress, cache per versi dataset, basis UI-ready. |
| 5 | Preview pagination + filter/sort/search | **DEFERRED → P2-002** | Pagination + bounded page ada; filter/sort/search/projection belum. |
| 6 | Layer boundary & runtime separation | **PARTIAL** | Import-side: DataFrame hanya di dalam actor, handle/config/report immutable. Runtime metadata lengkap (progress/cancel/diagnostics/cache) → P2-002. |
| 7 | Export parity & source safety | **DEFERRED → P2-003** | Export atomic + delimiter/header ada; encoding, overwrite-confirm, parity, dan source-unchanged test belum. |
| 8 | Main-thread responsiveness | **DEFERRED → P2-002/P2-004** | Import berjalan di actor (bukan MainActor), tetapi guard terukur belum dibuat. |
| 9 | Large-file measured behavior | **DEFERRED → P2-003** | Belum ada preflight/limit signal/benchmark; `sourceFrame` menambah memori (lihat Backlog). |

## Backlog

| Item | Catatan |
|---|---|
| N-15 residual (dark, idle chip pada baris terpilih) | Kontras 3.86:1 (< AA 4.5) pada kombinasi `st-idle` di atas selected row dark; light 4.51:1 borderline. State tidak tampil di shell saat ini. Follow-up kecil sebelum FROZEN berikutnya / REM. Sumber: `docs/phase-1/gate-report-round4.md`. |
| P2-001 residual: persist/replay settings | `CSVImportConfig` belum disatukan dengan `Persistence.ImportConfiguration` dan belum ditulis ke `*.dataprep`; replay dari project belum terbukti. Target wiring P2-002/P2-003. |
| P2-001 residual: `sourceFrame` memory | Import menyimpan typed frame + string source frame (duplikasi); perlu diukur terhadap budget/preflight P2-003. |
| P2-001 residual: large-file/perf | Import fixture 10k×10 (`small.csv`) ±5–10 dtk di debug build sesi ini (termasuk profiling); belum release/1M-row benchmark → P2-003/P2-004. |

## Card Berikutnya

1. **TASK-P2-002 — Preview/profiling contract + runtime observability**: pagination + projection/filter/sort/search deterministik; profiling quick vs full + ambang eksplisit, cancel/progress, cache per versi dataset; model runtime metadata terpisah dari graph config. Baca Spek §4.3/§3.5/§5.3/§5.4 sebelum eksekusi.
