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
| TASK-P1-GATE | — | Gate P1 | Independent review (sesi/agent berbeda, §7) terhadap exit criteria P1; QA visual Foundation (C6) | — | Laporan gate + tag `p1-gate` | IN-PROGRESS — round 1 **FAIL** (`docs/phase-1/gate-report.md`), round 2 **FAIL** (`gate-report-round2.md`), round 3 **FAIL** (`gate-report-round3.md`). Remediasi N-14..N-18 committed (`9f54da0`,`747de84`,`82e61e8`) & **verified** (`scripts/verify.sh` 70/70, 2026-11-30). **Menunggu gate round 4 (sesi/agent berbeda).** |
| TASK-P1-005c | D | Remediasi desain gate r3 | N-14 chip disembunyikan <1376px + `.theme-toggle { flex:0 0 auto }`; N-15 nilai token rekomendasi reviewer diterapkan (`text-secondary` light `#5F5F64`, `success-text` light `#1A6B2B`, `accent-text` dark `#5CB0FF`, chip/row bg via `color-mix`) + **re-freeze #3 final** (verify hijau + FROZEN.md update); N-16 tabpanel/aria-labelledby/roving tabindex/Home-End + `aria-current` baris terpilih; N-18 aturan collapse gabungan. **C5/DEC-BRIEF-7 DIRATIFIKASI owner.** | Layar fitur | **DONE — verify hijau; menunggu gate round 4 PASS untuk tag `p1-gate`** |
| TASK-P1-REM-2 | B | Remediasi kode gate r3 | N-17: `GraphValidator.parseInputPortIndex` (kanonik ASCII ketat, tanpa leading zero/sign) dipakai bersama oleh validator + `FlowGraph.connect`; test duplikat logis/grammar/overflow + persistence reopen/save rejection ditambah. **`swift build` PASS + `scripts/verify.sh` hijau** (70/70 tests, N-17 tertutup). | Slice 1.2 | **verify hijau di env full-access; temuan N-17 tertutup** | DONE |
| TASK-P1-REM-1 | B | Remediasi kode gate r1 | DEC-BRIEF-4/5/6 opsi A: validasi graph di open/save (blocking vs warning) + test *reopen→validate*; port ID di FlowEdge (skema tetap v1); package-level atomicity + recovery; perbaiki komentar kontrak; item matriks lemah (source-ghost, edgeChanged) | Slice 1.2 lifecycle/undo | verify hijau; temuan B-1/M-1/M-2/M-6 tertutup | DONE (commit 1ea9e7b + lanjutan r3 7072c52; 64/64 test) |

## P2 — Data Engine & Explore (planned, breakdown saat gate P1)

Draf card: engine adapter (import/profile/export + fast paths dari temuan Phase 0), Design Spike Explore (D), card [UI] Explore, gate P2.

## P3 — Visual Workflow & MVP Transformations (planned)

Draf card: execution engine integration, Design Spike Workspace (D), canvas + inspector + operasi MVP, gate P3.

## P4 — Reliability & UX Completion (planned)

Undo/redo, autosave+recovery, aksesibilitas, QA visual penuh, packaging.
