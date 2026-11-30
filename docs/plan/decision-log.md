# DataPrep Studio — Decision Log

Owner decisions recorded during sessions. Append-only.

| Date | ID | Decision | Status |
|---|---|---|---|
| 2025-11-29 | DPS-DEC-01 | Minimum OS: macOS 13+ | Confirmed (environment + spec) |
| 2025-11-29 | DPS-DEC-02 | Primary engine: TabularData behind mandatory adapter (Phase 0 findings) | Confirmed (Conditional Go) |
| 2025-11-29 | DPS-DEC-03/04 | MVP formats: CSV/TSV in, CSV out | Confirmed |
| 2025-11-29 | DPS-DEC-05 | MVP joins: Inner + Left | Confirmed |
| 2025-11-29 | DPS-DEC-07/08/09 | DAG non-destructive workflow; incremental cancellable execution; versioned package persistence | Confirmed |
| 2025-11-29 | C-1 | Accept 5 specification changes from Phase 0 report (adapter fast paths; malformed-CSV policy; string-date conversion layer; measured baselines; new Phase 1 unit tests) | **Owner approved** |
| 2025-11-29 | C-3 | Accept measured Phase 2 performance baselines (benchmarks §4) as acceptance criteria | **Owner approved** |
| 2025-11-29 | C-4 | Proceed to Phase 1 on Conditional Go verdict | **Owner approved** |
| 2025-11-29 | C-2 / NEW | Distribution: **local development without Developer ID for now**; no sandbox signing; persistence stays bookmark-ready | **Owner approved (temporary)** |
| 2025-11-29 | Phase 1 execution | Phase 1 stops at **plan only**; no implementation until owner confirms | **Owner instruction** |
| 2025-11-29 | MECH-1 | Adopsi protokol eksekusi adaptasi ClusterLab (draft `docs/EXECUTION_PROTOCOL.md` + `docs/design/README.md` + ledger/board P1) | **RATIFIKASI owner — normatif** |
| 2025-11-29 | DEC-BRIEF-1 | EXECUTION_PROTOCOL.md + design/README.md normatif | **RATIFIKASI owner** |
| 2025-11-29 | DEC-BRIEF-2 | git init + baseline commit = card pertama eksekusi P1 | **RATIFIKASI owner** |
| 2025-11-29 | DEC-BRIEF-3 | Draft `docs/phase-1/draft/` dipakai setelah review saat eksekusi P1-002 | **RATIFIKASI owner** |
| 2025-11-29 | SESSI | Eksekusi P1 di **sesi baru** (protokol S6 + konteks perencanaan panjang); sesi ini ditutup dengan handoff | **Owner menyetujui rekomendasi** |
| 2025-11-30 | DEC-BRIEF-4 | Gate round 1 B-1: **implementasi validasi graph di open/save SEKARANG** (opsi A) — blocking error vs warning dipisah + test *reopen → validate* | **RATIFIKASI owner** |
| 2025-11-30 | DEC-BRIEF-5 | Gate round 1 M-1: **tambah `sourcePortID`/`targetPortID` ke FlowEdge** (opsi A) — skema tetap v1 (belum ada proyek di lapangan); join kiri/kanan representable | **RATIFIKASI owner** |
| 2025-11-30 | DEC-BRIEF-6 | Gate round 1 M-2: **jadwalkan package-level atomicity** (opsi A) — implementasi di card remediasi, bukan ratifikasi batasan | **RATIFIKASI owner** |
| 2025-11-30 | DEC-BRIEF-7 | Gate round 3 N-15: nilai token kontras terkomposit mengikuti opsi rekomendasi reviewer (`text-secondary` light `#5F5F64`, `success-text` light `#1A6B2B`, `accent-text` dark `#5CB0FF`); chip/tag bg dari token via `color-mix` (gate-report-round3.md §5 N-15) | **RATIFIKASI owner (C5)** |
