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
| Draft kode P1 | `docs/phase-1/draft/` (Package.swift + 3 file Domain) — **belum dieksekusi, wajib direview sebelum dipakai** |

## Selesai & Terverifikasi

| Item | Bukti |
|---|---|
| Evaluasi harness ClusterLab | `docs/plan/02-harness-evaluation.md` |
| Decision log | `docs/plan/decision-log.md` (C-1..C-4 + distribusi diratifikasi owner) |

## Sedang di Tengah

| Item | Detail |
|---|---|
| (kosong — handoff bersih; sesi perencanaan ditutup, eksekusi P1 mulai di SESI BARU) | — |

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

`TASK-P1-001` — git init + `.gitignore` + baseline commit + `scripts/verify.sh` (build+test skeleton).
Eksekusi P1 **di sesi baru** (owner menyetujui; protokol S6). Sesi baru: baca STATE.md + TASKS.md + bagian Spek terkait card (§5.4), bukan seluruh Spek.
