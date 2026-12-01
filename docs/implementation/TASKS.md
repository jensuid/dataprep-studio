# DataPrep Studio — Task Board

> Satu card = satu unit eksekusi (protokol `docs/EXECUTION_PROTOCOL.md` §1–2).
> Status: `TODO | IN-PROGRESS | DONE | BLOCKED`. Update bersamaan dengan STATE.md.
> Urutan dikunci: P1 → P2 → P3 → P4 (→ P5). Dua jalur per milestone: **B** (domain/infra) dan **D** (design).
> Card `[UI]` TIDAK boleh dibuka sebelum Design Spike milestone terkait `FROZEN` (C1).

---

## P1 — Application Foundation

| Card | Jalur | Judul | Cakupan | Di-luar-cakupan | Kriteria Selesai | Status |
|---|---|---|---|---|---|---|
| TASK-P1-001 | B | Repo baseline | `git init`, `.gitignore`, baseline commit; `scripts/verify.sh` (build + test) | CI remote | verify hijau; commit baseline ada | DONE (commit bcc5044) |
| TASK-P1-002 | B | Package + Domain models | Package.swift (P1 targets); Domain: Models/FlowGraph/GraphValidator (review draft `docs/phase-1/draft/` dulu) | Engine, UI | verify hijau | DONE (commit 91de1fb, 23 test) |
| TASK-P1-003 | B | Persistence layer | ProjectModels + ProjectStore (package `*.dataprep`, atomic save/open, schemaVersion gate + migration stub, checkSources/relink) | Bookmarks sandbox | verify hijau; 8 test persistence | DONE (commit 2469903) |
| TASK-P1-004 | B | Test matrix P1 | 12 test domain + 8 test persistence (plan §4) | UI tests | semua hijau via verify.sh | DONE (43/43 test) |
| TASK-P1-005 | D | Design Foundation | `docs/design/tokens.md` + `shell.html` (4 region §3.1, light+dark, data dummy) | Layar fitur | review owner → FROZEN | DONE (FROZEN — owner setuju + revisi label node; `docs/design/FROZEN.md`) |
| TASK-P1-005b | D | Remediasi desain gate r1 | M-3: layout adaptif 1100×700 (collapse/resize); M-4: koreksi klaim kontras tokens.md (ukur ulang, perbaiki nilai); M-5: tab keyboard-accessible + focus ring → re-freeze (FROZEN.md update) | Layar fitur | C6 lolos di gate round 3 | DONE (commit 50aff2c + lanjutan N-5/N-6/N-7; re-freeze #2 tercatat) |
| TASK-P1-GATE | — | Gate P1 | Independent review (sesi/agent berbeda, §7) terhadap exit criteria P1; QA visual Foundation (C6) | — | Laporan gate + tag `p1-gate` | **DONE** — r1-r3 FAIL; r4 PASS (`docs/phase-1/gate-report-round4.md`, 2026-12-01). Owner mengonfirmasi independensi §7 untuk review r4. N-15 caveat residual dark idle-chip selected row (3.86:1, state tidak tampil) dicatat di backlog. Tag `p1-gate` dibuat. |
| TASK-P1-005c | D | Remediasi desain gate r3 | N-14 chip disembunyikan <1376px + `.theme-toggle { flex:0 0 auto }`; N-15 nilai token rekomendasi reviewer diterapkan (`text-secondary` light `#5F5F64`, `success-text` light `#1A6B2B`, `accent-text` dark `#5CB0FF`, chip/row bg via `color-mix`) + **re-freeze #3 final** (verify hijau + FROZEN.md update); N-16 tabpanel/aria-labelledby/roving tabindex/Home-End + `aria-current` baris terpilih; N-18 aturan collapse gabungan. **C5/DEC-BRIEF-7 DIRATIFIKASI owner.** | Layar fitur | **DONE — verify hijau; gate r4 PASS, §7 dikonfirmasi owner, tag `p1-gate`** |
| TASK-P1-REM-2 | B | Remediasi kode gate r3 | N-17: `GraphValidator.parseInputPortIndex` (kanonik ASCII ketat, tanpa leading zero/sign) dipakai bersama oleh validator + `FlowGraph.connect`; test duplikat logis/grammar/overflow + persistence reopen/save rejection ditambah. **`swift build` PASS + `scripts/verify.sh` hijau** (70/70 tests, N-17 tertutup). | Slice 1.2 | **verify hijau di env full-access; temuan N-17 tertutup** | DONE |
| TASK-P1-REM-1 | B | Remediasi kode gate r1 | DEC-BRIEF-4/5/6 opsi A: validasi graph di open/save (blocking vs warning) + test *reopen→validate*; port ID di FlowEdge (skema tetap v1); package-level atomicity + recovery; perbaiki komentar kontrak; item matriks lemah (source-ghost, edgeChanged) | Slice 1.2 lifecycle/undo | verify hijau; temuan B-1/M-1/M-2/M-6 tertutup | DONE (commit 1ea9e7b + lanjutan r3 7072c52; 64/64 test) |

## P2 — Data Engine & Explore (planned, breakdown saat gate P1)

Draf card: engine adapter (import/profile/export + fast paths dari temuan Phase 0), Design Spike Explore (D), card [UI] Explore, gate P2.

## P2 — Data Engine & Explore

> Spek acuan: §4.2 (Ingestion & Inspection), §4.3 (Profiling), §4.6/FR-15 (Export), §5.2 (Data Engine), §5.3 (Domain boundary), §5.6 (Performance), §7.1 (Guardrails), §11.1 (V1 slices). Exit P2: import/profile/export integration tests hijau, main-thread responsiveness guard lulus, sampled-vs-exact labeling benar, memory/handle contract terbukti.

| ID | Stream | Card | Tujuan (DoD) | Non-goals | Verifikasi wajib | Status |
|---|---|---|---|---|---|---|
| TASK-P2-001 | B | Engine contract hardening — import | Bekukan dan eksekusi kontrak import sesuai audit §4.2/§5.2/§5.3: (a) import settings capture lengkap (delimiter, header, encoding, quote/escape, decimal/thousands where applicable, date format/locale where needed, missing tokens, empty-string policy, preview-vs-full explicit choice) tersimpan reproducible; (b) CSV/TSV parse quote/escape robust; malformed-row policy eksplisit fail/skip-with-count/quarantine-report, never silently discard; (c) schema inference string/int/decimal/boolean/date/datetime + override; preserve original source values until explicit conversion; (d) ImportResult/report memuat rows read/skipped/quarantined + errors. | Profiling stats, preview filter/sort/search UI, export, workflow canvas. | `swift build`, `swift test`, fixture clean/malformed/type-override/quarantine, import settings round-trip/reproducible, `./scripts/verify.sh` hijau. | **DONE** — commit `b84ba94`, `./scripts/verify.sh` hijau **118/118** (2026-12-01); 27 test kontrak import; residual non-import dicatat di STATE (deferred ke P2-002/P2-003). |
| TASK-P2-002 | B | Preview/profiling contract + runtime observability | Kontrak preview/profiling sesuai §4.3/§3.5/§5.3: (a) pagination deterministik offset/limit/column projection, bounded rows; (b) filter/sort/search preview contract (API + deterministik semantics); (c) profiling exact vs sampled dengan ambang eksplisit, basis row count/statistic label, quick profile after load + full on demand, configurable sampling; (d) compute background, progress/cancellation contract, cache by dataset version; (e) runtime metadata model terpisah dari graph config (execution status, result metadata, diagnostics, dataset handle/snapshot ref, profile result, progress/cancellation, cache metadata) — no DataFrame in persistent/Equatable/SwiftUI-observed graph state. | UI charting/rendering, transform execution, export parity, workflow canvas. | Test pagination deterministik + filter/sort/search; test exact/sampled labeling + basis; test cancellation/progress contract; boundary audit DataFrame tidak bocor ke graph/UI state; `./scripts/verify.sh` hijau. | **DONE** — commit `0256c9f`, `./scripts/verify.sh` hijau **149/149** (2026-12-01); 31 test baru (preview 16, profiling 11, runtime metadata 4); residual scaling/benchmark dicatat di STATE (P2-004). |
| TASK-P2-003 | B | Result handles + memory budget policy + export | Memory/lifecycle/export sesuai §5.3/§5.4/§5.6/§4.8: (a) DatasetResultHandle/artifact store dengan lifecycle eksplisit; (b) memory policy berbasis budget/footprint/cost-aware (bukan count FIFO saja), never evict in-use result, metadata terpisah, evicted recomputable from source+config; (c) large-file preflight/limitation signal sebelum load penuh bila tidak aman; (d) CSV export menulis artifact baru, source unchanged, confirm-before-overwrite contract, round-trip/parity tests. | Workflow canvas, multi-format export, UI polish. | Test handle lifecycle + in-use eviction protection + budget eviction; test export parity + source unchanged + overwrite guard; test/benchmark evidence large-file behavior atau documented limitation; `./scripts/verify.sh` hijau. | **DONE** — commit `41fcc6c`, `./scripts/verify.sh` hijau **163/163** (2026-12-01); 14 test lifecycle/memory/export; preflight memakai estimasi 128 KB + documented limitation (benchmark 1M row → P2-004). |
| TASK-P2-DESIGN | D | Design Spike Explore (D) | Spike Explore per `docs/design/README.md`: problem frame, JTBD, IA, 3 directions, recommendation, token mapping, a11y, prototype hook points; state inventory import/preview/profile/error. | Implementasi UI produksi | Artefak spike di `docs/design/explore/`; reviewable; tidak ada [UI] Explore sebelum FROZEN | TODO |
| TASK-P2-004 | B | Integration tests + P2 gate | Integration: import → profile → preview page → export round-trip; main-thread responsiveness guard (no blocking work on main actor during import/profile/export on representative fixture); sampled-vs-exact labeling verified; memory/handle contract checks; source unchanged on export. | New transforms, UI polish. | `swift test` integration suite, fixture corpus, `./scripts/verify.sh` hijau, gate note in STATE. | TODO |
| TASK-P2-005 | D→UI | [UI] Explore slice (post-FROZEN) | Implement Explore screen dari spike FROZEN: import flow, preview grid, profiling panel, export action; wiring ke engine contract. | Workflow canvas, transforms lanjutan | Screenshot evidence + a11y pass + verify hijau; hanya dibuka setelah TASK-P2-DESIGN FROZEN | BLOCKED (menunggu P2-DESIGN FROZEN) |

## P3 — Visual Workflow & MVP Transformations (planned)

Draf card: execution engine integration, Design Spike Workspace (D), canvas + inspector + operasi MVP, gate P3.

## P4 — Reliability & UX Completion (planned)

Undo/redo, autosave+recovery, aksesibilitas, QA visual penuh, packaging.
