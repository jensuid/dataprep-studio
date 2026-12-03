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
| 2026-12-01 | DEC-BRIEF-8 | Gate P2 r1 B-04: **opsi A — rekam drop/reorder/override (tipe+policy) di tombstone dan replay saat reload** | **RATIFIKASI owner** |
| 2026-12-01 | DEC-BRIEF-9 | Gate P2 r1 M-08: **opsi A — `pin` adalah kontrak resmi "currently in use"; UI wajib pin dataset aktif** | **RATIFIKASI owner** |
| 2026-12-01 | DEC-BRIEF-10 | Gate P2 r1 B-02: **opsi A — pisahkan `ProfileStatistic` (nilai) dari `ProfileLabel` (basis)** | **RATIFIKASI owner** |
| 2026-12-01 | DEC-BRIEF-11 | Gate P2 r1: **gate round 2 = gate engine**; M-06 benchmark, M-07 settings persistence, M-09 histogram/confidence, M-10 export preflight didefer ke P3/P6 | **RATIFIKASI owner** |
| 2026-12-01 | P2-REM-1 | Lingkup remediasi: blocking B-01..B-04 + M-01..M-04 + M-08 sebelum gate round 2; minor sisanya backlog | **RATIFIKASI owner** |
| 2026-12-01 | DEC-BRIEF-12 | Gate r2 N-06/M-05: **opsi B — implementasi fingerprint source (size+mtime); reload menolak file yang berubah** | **RATIFIKASI owner** |
| 2026-12-01 | DEC-BRIEF-13 | Gate r2 N-07: **opsi A — ratifikasi konvensi "quoted = literal" + dokumentasi kontrak import** | **RATIFIKASI owner** |
| 2026-12-01 | P2-REM-2 | Lingkup: tutup N-01..N-05 + N-08..N-11 + M-05 fingerprint sebelum gate round 3 | **RATIFIKASI owner** |
| 2026-12-01 | DEC-BRIEF-14 | Gate r3 N-12: **opsi A — perbaiki format desimal fixed-point (tanpa eksponen)**; lingkup REM-3 = N-12..N-18 | **RATIFIKASI owner** |
| 2026-12-01 | DEC-BRIEF-15 | Gate r4 N-21/N-22: **opsi A — terima sebagai minor + TASK-P2-REM-4 wajib sebelum `[UI]` Explore** | **RATIFIKASI owner** |
| 2026-12-01 | DEC-BRIEF-16 | Gate r4: **opsi A — ratifikasi gate P2 engine PASS-WITH-CAVEATS; gate Explore terpisah** | **RATIFIKASI owner** |
| 2026-12-01 | DEC-BRIEF-17 | Design Spike Explore: owner setuju rekomendasi D1–D12 (arah A, 5.000 preview, live sample, re-import, no zebra, netral sampled, mono 12, UI Inggris) + copy/prioritas/needs-contract; FROZEN pending review C6 + visual sign-off | **RATIFIKASI owner (keputusan); FROZEN pending** |
| 2026-12-02 | DESIGN-EXPLORE FROZEN | Design Spike Explore FROZEN: owner visual sign-off light+dark 1280×820 & 1100×700; D1–D12/copy/prioritas; D6 conditional/future; F-21 native evidence `[UI]`; R3-01 minor; a11y evidence `[UI]` | **RATIFIKASI owner** |
| 2026-12-02 | DEC-BRIEF-18 | Gate UI P2 round 3 **PASS-WITH-CAVEATS** (0 blocking/0 major, 245/245): owner meratifikasi C-01 (engine directory guard +5 baris pasca-`p2-engine-gate`), C-02 (`CSVExport` level rendah + TOCTOU → backlog engine), C-03 (minor UI/polish → backlog P4), C-04 (live VoiceOver/key-window focus → P4). Tag `p2-ui-gate`; **P3 boleh dimulai**. | **RATIFIKASI owner (opsi A)** |
| 2026-12-02 | DEC-BRIEF-19 | Design Spike Workspace FROZEN (12 wireframe frames, prototype golden path + 3 supporting crops); **D10 node disabled = bypass** dan **D13 union `_source` = input_1..n** diratifikasi owner; sisa caveat N4–N8 → P4/future | **RATIFIKASI owner** |
| 2026-12-02 | DEC-BRIEF-20 | Gate P3 round 3 **PASS-WITH-CAVEATS** (commit `bd80f35`, 330/330): owner instructed "lanjutkan yang terputus" after the recommended ratification was presented (explicit prompt aborted). Ratified: C-01 compact node status labels (C2 deviation), C-02 `Shift+F10` not implemented (Step actions menu is keyboard path), C-03 state-only frames 11/13 are layout evidence, C-04 mid-run cancel test timing-loose, C-05 preview ABA/no-source-URL residuals. Tag `p3-gate`; P3 closed; P4 next. | **RATIFIKASI owner (via continuation instruction)** |
| 2026-12-03 | DEC-BRIEF-21 | Default P4 **Opsi A**: autosave 2,0 s (drag setelah gesture), undo depth 100, recovery `Application Support/DataPrepStudio/Recovery` + metadata, dibersihkan saat Save/New/Discard; semua terkonfigurasi | **RATIFIKASI owner (pilihan eksplisit)** |
| 2026-12-03 | GATE-P4 | Gate P4 r2 **PASS-WITH-CAVEATS** (0 blocking/0 major) setelah P4-REM menutup minor; verify 356/356, a11y 82/22, packaging + GUI smoke PASS. Owner meratifikasi gate dan menyetujui tag `p4-gate`; P4 CLOSED, P5 breakdown berikutnya. | **RATIFIKASI owner (pilihan eksplisit)** |
