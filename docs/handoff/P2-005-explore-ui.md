# Handoff — TASK-P2-005 `[UI]` Explore

> **Untuk sesi baru.** Card `[UI]` sudah dibuka: Design Spike `FROZEN` (`p2-explore-frozen`) dan
> `TASK-P2-REM-4` selesai (`6bbdc59`). Engine gate P2 `PASS-WITH-CAVEATS` (`p2-engine-gate`),
> verify terakhir **204/204**. Baca handoff ini, lalu `docs/implementation/STATE.md` + `TASKS.md`.

## 1. Status awal

| Item | Nilai |
|---|---|
| Milestone | P2 — Data Engine & Explore (IN-PROGRESS) |
| Card | **TASK-P2-005 `[UI]` Explore slice (post-FROZEN)** |
| Design | FROZEN 2026-12-02 (`docs/design/FROZEN.md`, `docs/design/explore/`) |
| Engine | `p2-engine-gate`; `DataEngine` import/profile/preview/export/lifecycle |
| Prasyarat | REM-4 export parity `DONE` (`6bbdc59`, 204/204) |
| **Belum ada** | **app/SwiftUI target di `Package.swift`** — ini pekerjaan pertama card |

## 2. Baca dulu (urutan)

1. `docs/EXECUTION_PROTOCOL.md` §2 (loop), §4a (aturan desain/UI), §5 (sesi), §7 (review).
2. `docs/implementation/STATE.md` + `TASKS.md` (card P2-005).
3. `docs/design/FROZEN.md` (keputusan D1–D12 + caveat), `docs/design/tokens.md`, `docs/design/shell.html`.
4. `docs/design/explore/README.md`, `flow.md`, `wireframes.html`, `state-inventory.md`, `prototype-hooks.md`, `review-checklist.md`.
5. Spek §3.1–§3.8 (layout, preview, a11y), §4.2 (import), §4.3 (profiling), §4.8 (export), §5.3 (runtime state), §7.1 (diagnostics).
6. Engine: `Sources/DataEngine/DataEngine.swift`, `DataEngineModels.swift`, `RuntimeMetadata.swift`, `PreviewQuery.swift`, test kontrak.

## 3. Scope card

**Termasuk**
- Scaffolding **macOS SwiftUI app target** + 4-region shell sesuai `shell.html`/token FROZEN.
- Explore slice: **import sheet** (settings §4.2 + live preview draft), **preview grid** (bounded, projection/filter/sort/search, null/empty/invalid cells, row identity, preview-only sort), **profile panel** (quick/full, basis label, progress/cancel), **export sheet** (delimiter/encoding/header/null/date/decimal, source protection, overwrite confirmation, warning), serta state wajib P0/P1 dari `state-inventory.md`.
- Wiring ke engine contract; screenshot evidence + a11y pass + verify hijau.

**Tidak termasuk**
- Workflow canvas/P3, transforms lanjutan, chart histogram library, project persistence `*.dataprep`, multi-format export, perubahan token/Foundation.

## 4. Aturan keras (dari FROZEN + gate)

- **Jangan ubah** `docs/design/**`, `FROZEN.md`, `tokens.md`, `shell.html` tanpa review owner (C5).
- **Jangan hard-code warna/typography**; pakai token FROZEN (SwiftUI mapping).
- **DataFrame tidak boleh masuk view/state UI** — semua via `DataEngine` actor + `ResultHandle`/metadata.
- **Pin dataset aktif** selama dipakai (DEC-BRIEF-9); dataset tampil selalu pinned; `Unpin` hanya setelah pindah.
- Preview: gunakan `PreviewPage.cells` (`.value/.emptyString/.null/.invalid`) — jangan collapse null/empty/invalid menjadi `""`; sort adalah **preview-only**; `rowIDs` = source identity.
- Profile: label `exact` vs `sampled` **selalu benar**; `sampled` bukan warning; progress/cancel hanya untuk full profile (API tersedia).
- Export: default mewarisi delimiter/encoding/quote/date/decimal dari config import (REM-4); **tidak pernah** menimpa source; overwrite butuh konfirmasi eksplisit.
- **D6 conditional:** mock “Export anyway” di wireframe W7e **tidak boleh diimplementasikan** sampai `.error` diagnostic benar-benar ada. Engine P2 hanya menghasilkan warning.
- **F-21:** kontrak a11y (dialog/grid, `aria-selected`, `aria-rowindex`, VoiceOver, focus restore) wajib dibuktikan native; `R3-01` minor (`aria-current` pada kolom profile) diperbaiki/verifikasi.
- **A11y A1–A12** di `review-checklist.md` §7 wajib lulus; screenshot light+dark 1280×820 & 1100×700.

## 5. API engine yang dipakai

| Kebutuhan | API |
|---|---|
| Import + report/settings | `engine.importCSV(url:config:)` → `ImportResult` (report, settings, profileBasis) |
| Preflight large file | `engine.preflightImport(url:config:)` → `ImportPreflight` (estimate, bukan jaminan) |
| Preview | `engine.preview(handle:query:)` → `PreviewPage` (`cells`, `rowIDs`, `totalRows`) |
| Profil | `engine.profileResult(handle:request:progress:)`; quick setelah import; full on demand; `CancellationError` |
| Export | `engine.exportCSV(handle:to:settings:)` → `ExportArtifact`; `CSVExportSettings` opsional inherit |
| Lifecycle | `pin/unpin/evict/reload`, `runtimeMetadata`, `memoryStatus`, `importConfig(for:)` |
| Config replay | `importConfig(for:)` untuk menampilkan/meneruskan settings terekam |

Tipe penting: `PreviewCell`, `ProfileBasis/ProfileLabel/ProfileStatistic`, `ImportReport` invariant `rowsRead = imported+skipped+quarantined+omitted`, `RuntimeDiagnostic` hanya severity/code/message/column.

## 6. Urutan implementasi yang disarankan

1. **App target**: tambah `.executableTarget` + product; `@main` SwiftUI app; shell 4-region dengan token; `swift build`/`swift run`; screenshot baseline.
2. **Import**: sheet §4.2, live draft (preview 5.000, draft handle dipin), report strip dengan angka `rowsRead/imported/skipped/quarantined/omitted` yang benar, malformed policy, emptyFile/noValidRows.
3. **Preview grid**: bounded page, horizontal scroll, column visibility (selected vs fully visible), filter/sort/search, `PreviewCell` statuses, preview-only banner, row selection/identity.
4. **Profile panel**: quick (sampled) vs full (exact), progress/cancel, top values hanya bila `topDistribution != nil`, diagnostics (hanya kode nyata).
5. **Export**: sheet settings (inherit defaults), source protection, overwrite, warning; artifact success; byte count post-write.
6. **Lifecycle/errors**: pinned/evicted/reload/source changed/missing, over-budget (Evict only), session-only disclosure.
7. **A11y & visual QA**: keyboard walkthrough, VoiceOver, focus trap/restore, Reduce Motion, target 24×24, contrast; screenshots 1280/1100 light+dark.
8. **Evidence**: `docs/phase-2/ui-evidence/` (screenshot + checklist), update STATE/TASKS, verify, commit.

## 7. Verifikasi

```bash
./scripts/verify.sh          # build + 204 test (harness normal)
swift run DataPrepApp        # app target; buka window
# screenshot manual 1280×820 & 1100×700 light/dark + a11y pass
```

Catatan harness: di sandbox DSH, `./scripts/verify.sh` bisa gagal karena `sandbox-exec` manifest; fallback `swift build --disable-sandbox` + `swift test --disable-sandbox`, laporkan keduanya.

## 8. Known gaps / jangan dikarang

- Import/export progress API belum ada → indeterminate, bukan persentase.
- Histogram/type confidence belum ada di engine → top values saja; jangan placeholder chart.
- Relink source belum ada → hanya Re-import.
- Project persistence `*.dataprep` belum; Explore session-only.
- Preview query O(n) → debounce/loading; “Stop waiting” boleh, hasil telat dibuang.
- Export byte estimate baru tersedia setelah artifact.
- Budget hanya init-only → hanya Evict; jangan janjikan setting.
- R3-01 minor (`aria-current` kolom) dan F-21 native evidence harus ditutup di UI.

## 9. DoD card

- [ ] App target + shell build/run; Explore golden path import→preview→profile→export.
- [ ] State P0/P1 `state-inventory.md` terimplementasi; P2 boleh menyusul.
- [ ] Tidak ada DataFrame di view/state; pin/evict/reload contract benar.
- [ ] Null/empty/invalid terbedakan; sampled/exact benar; source protection.
- [ ] A11y A1–A12 lulus; screenshot 1280/1100 light+dark.
- [ ] `./scripts/verify.sh` hijau; STATE/TASKS/evidence diupdate; commit menyebut `TASK-P2-005`.

---

### Prompt singkat untuk sesi baru
> Kerjakan **TASK-P2-005 `[UI]` Explore** di repo ini. Baca `docs/handoff/P2-005-explore-ui.md` dulu, lalu `STATE.md`/`TASKS.md`, `docs/design/FROZEN.md`, dan `docs/design/explore/`. Scope: scaffold macOS SwiftUI app target + 4-region shell (token FROZEN), lalu Explore slice import/preview/profile/export dengan wiring `DataEngine` (tanpa DataFrame di view, pin dataset aktif, `PreviewCell`, sampled/exact, source safety). Jangan ubah design artifacts/token; D6 “Export anyway” tidak diimplementasikan sampai `.error` ada. Selesaikan dengan screenshot 1280×820/1100×700 light+dark, a11y pass, `./scripts/verify.sh` hijau, dan update STATE/TASKS.
