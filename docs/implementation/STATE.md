# DataPrep Studio — Implementation State Ledger

> Sumber kebenaran status antar-sesi (protokol `docs/EXECUTION_PROTOCOL.md` §5.3/§5.4).
> Baca dulu di awal sesi; update wajib sebelum menutup sesi. Entri maks ±5 baris + link bukti.

## Status Global

| Item | Nilai |
|---|---|
| Milestone aktif | **P1 selesai (gate PASS, §7 dikonfirmasi owner, tag `p1-gate`)** — siap mulai P2 sesuai plan |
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

Tidak ada item aktif.

## Keputusan Tertunda (DEC-BRIEF)

Tidak ada. (DEC-BRIEF-7/C5 diratifikasi owner — lihat `docs/plan/decision-log.md`.)

## Backlog

| Item | Catatan |
|---|---|
| N-15 residual (dark, idle chip pada baris terpilih) | Kontras 3.86:1 (< AA 4.5) pada kombinasi `st-idle` di atas selected row dark; light 4.51:1 borderline. State tidak tampil di shell saat ini. Follow-up kecil sebelum FROZEN berikutnya / REM. Sumber: `docs/phase-1/gate-report-round4.md`. |

## Card Berikutnya

1. **Mulai P2** — tentukan card P2 pertama sesuai `docs/plan/01-implementation-plan.md` dan `docs/implementation/TASKS.md`; baca bagian Spek relevan sebelum eksekusi (protokol §5.4).
