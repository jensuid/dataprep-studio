# DataPrep Studio — Implementation State Ledger

> Sumber kebenaran status antar-sesi (protokol `docs/EXECUTION_PROTOCOL.md` §5.3/§5.4).
> Baca dulu di awal sesi; update wajib sebelum menutup sesi. Entri maks ±5 baris + link bukti.

## Status Global

| Item | Nilai |
|---|---|
| Milestone aktif | **P1 — Application Foundation** (plan + protokol diratifikasi; eksekusi mulai di SESI BARU) |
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

## Sedang di Tengah

| Item | Detail |
|---|---|
| TASK-P1-GATE (lanjutan pasca round 3 FAIL) | Round 3 **FAIL** (`56524cc`, `docs/phase-1/gate-report-round3.md`). Sesi ini (lanjutan terputus) menerapkan remediasi di working tree: **N-17/TASK-P1-REM-2** (kode) — `GraphValidator.parseInputPortIndex` kanonik ASCII ketat dipakai bersama validator+`FlowGraph.connect`; test duplikat logis/grammar/overflow/persistence reopen-save ditambah. `swift build` **PASS**. `swift test`/`scripts/verify.sh` **belum lulus di sandbox ini** karena `no such module 'XCTest'` (artefak env sama seperti gate r3) — verifikasi wajib di env full-access. **N-14/N-15/N-16/N-18/TASK-P1-005c** (desain) — chip disembunyikan <1376px + toggle `flex:0 0 auto`; token N-15 opsi reviewer diterapkan + chip/row bg via `color-mix`; tabpanel/aria-labelledby/roving tabindex/Home-End/`aria-current`; aturan collapse gabungan sidebar+inspector. Kontras terkomposit dihitung ulang: semua pasangan N-15 ≥ 4.5. **C5/DEC-BRIEF-7 DIRATIFIKASI owner.** Belum ada commit remediasi ini. |

## Keputusan Tertunda (DEC-BRIEF)

Tidak ada. (DEC-BRIEF-7/C5 diratifikasi owner — lihat `docs/plan/decision-log.md`.)

## Backlog

| Item | Catatan |
|---|---|
| TASK-P1-GATE | Verdict round 3 **FAIL**. Remediasi N-14/15/16/17/18 sudah diterapkan di working tree (belum commit, belum verify penuh). Blocker tersisa: `scripts/verify.sh` hijau di env full-access; gate round 4 oleh sesi/agent berbeda. C5/DEC-BRIEF-7 sudah diratifikasi owner. |

## Card Berikutnya

1. **Verifikasi full-access** — jalankan `bash scripts/verify.sh` di env dengan XCTest tersedia; konfirmasi test hijau termasuk N-17. Jika hijau, commit remediasi TASK-P1-REM-2 + TASK-P1-005c (pisah atau terstruktur sesuai protokol) dan perbarui status re-freeze #3 di `docs/design/FROZEN.md`.
2. **Gate round 4 (sesi/agent berbeda)** — reviewer independen memeriksa N-14/N-15/N-16/N-17/N-18 dengan bukti terukur (toolbar 1100/1280, kontras terkomposit, ARIA/keyboard, parser kanonik, collapse gabungan) + regresi N-1..N-13. Verdict PASS baru boleh tag `p1-gate`.
