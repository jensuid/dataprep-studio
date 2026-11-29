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
| (kosong — P1-001..P1-005 selesai; tersisa TASK-P1-GATE, dieksekusi di sesi/agent terpisah per protokol §7) | — |

**Catatan teknis P1-003/P1-004 (jangan hilang):** (1) content-hash fingerprint = SHA-256 probe head+tail 4KB via CryptoKit — framework sistem, bukan dependency SPM baru (A6 tidak terpicu); (2) atomic write pakai tmp tersembunyi `.uuid.tmp` + `replaceItemAt`; (3) validasi graph saat open (Spek §8.1 "validated on open") belum dipanggil otomatis di `open()` — cakupan card eksklusif (B1); usulan: masukkan ke slice 1.2; (4) backup pra-migrasi (Spek §8.1) wajib saat schemaVersion 2 dibuat; (5) diamond DAG pada matriks item 10 memakai sink `join`/`union` — `output` hanya 1 input (Spek §3.3).

## Keputusan Tertunda (DEC-BRIEF)

```
(kosong — DEC-BRIEF-1/2/3 diratifikasi owner; lihat docs/plan/decision-log.md)
```

## Backlog

| Item | Asal |
|---|---|
| Apple Silicon benchmark (R-1), stress memory ceiling (R-2) | Phase 0 report |
| Desain row lineage (AD-7) | Phase 0 architecture-decisions |

## Card Berikutnya

`TASK-P1-003` — Persistence layer: ProjectModels + ProjectStore (package `*.dataprep`, atomic save/open, schemaVersion gate + migration stub, checkSources/relink). Acuan: Spek §5 (persistence), temuan spike `spikes/PersistenceSpike/` + `docs/phase-0/`. Output: 8 test persistence. Catatan: tambahkan target `Persistence` + `PersistenceTests` ke Package.swift (ditunda dari P1-002).
