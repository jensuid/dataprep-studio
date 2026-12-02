# Laporan Gate UI P2 (round 3) — Explore (konfirmasi independen)

- **Tanggal:** 2026-12-02 (Asia/Jakarta)
- **Reviewer:** agent independen `gate-visual` (tidak menulis kode yang direview). Laporan r1/r2: `ui-gate-report-round{1,2}-visual.md`. Tidak membaca `ui-gate-report-round3-contract.md`.
- **Baseline:** `ffd7339` (REM-6) + ledger `8984ff1`; HEAD `8984ff1`; tidak ada perubahan produk (`git diff` kosong; hanya laporan reviewer untracked). Riwayat: `ffd7339` ← `05a2dad` ← `4891ca4`.
- **Design acuan:** `docs/design/FROZEN.md` + `docs/design/explore/*` FROZEN 2026-12-02. **Tidak berubah:** `git diff --stat a82a543..HEAD -- docs/design` → kosong.
- **Build tree:** `git ls-files | grep -c '\.build'` = **0**; `.gitignore` memuat `/.build*/`; hanya `.build` lokal yang ignored.
- **Sifat:** read-only; tanpa build/test (milik contract reviewer). Probe di `/tmp/uigate3/`. Hanya file ini yang ditulis.
- **Keputusan:** rekomendasi reviewer; PASS/FAIL diratifikasi owner.

## VERDICT: **PASS-WITH-CAVEATS** — **P3 boleh dimulai** setelah ratifikasi owner

Tidak ada blocking/major tersisa. Semua temuan blocking/major r1 dan r2 tertutup dan diverifikasi ulang secara independen (kode + test + OCR/piksel), termasuk B-01 folder-destination yang di r2 menyebabkan FAIL. Sisa temuan bersifat minor/dokumentasi + item yang memang didefer ke P4 (F-21).

## 1. Metode

```
git log/status; git ls-files | grep -c '\.build'; git diff --stat a82a543..HEAD -- docs/design
git diff 05a2dad..ffd7339 -- Sources/ExploreUI Tests/ExploreUITests
PIL: 33 ukuran, diff light/dark, bbox seleksi 26, border `""`, piksel disabled (21/22,16/18)
PIL/OCR: 30,31,33,26,27,28,03,05,16,18,22,25 (+ crop 4× status bar/strip)
Baca: ExportDraft/DataEngine/ExportSheetView/SnapshotRunner/ImportSheetView/README/a11y/STATE
```

Tidak dijalankan: `swift build`/`swift test`/`verify.sh` 245/245.

## 2. Penutupan temuan round 2

| r2 | Status | Bukti r3 |
|---|---|---|
| **B-01** folder destination → data loss | **FIXED** | `ExportDraft.destinationIsDirectory` (`:109`), `existingFileInfo` nil (`:116`), `validate` (`:182-183`), `canExport` (`:165`), `export` guard (`:208`); engine `DataEngine.swift:648-651` melempar `invalidOperation` **sebelum** cek overwrite. Test `ExploreModelTests.swift:591-619`: `canExport=false`, `existingFileInfo=nil`, `artifact=nil`, `awaitingOverwrite=false`, engine `invalidOperation`, folder tetap ada. Tidak ada jalur ke "Replace existing file?". |
| **M-01** write-failure evidence | **FIXED** | 30: banner "Could not write the export file / You don't have permission … dataprep-ui-readonly … No artifact was created; the source is unchanged." di atas form; bukan panel overwrite; sukses = tidak ada. Snapshot memakai parent read-only nyata (`chmod 0555`, `SnapshotRunner.swift:310-327`). |
| **M-02** policy evidence | **FIXED** | 31: Null tokens (NA, N/A, null, NULL, nil, NaN), empty-string policy (kedua radio), Malformed (Fail/Skip/Quarantine + deskripsi), Invalid values (convert to null). 33: 12 column types + conversion warning. Anchor+settle 600 ms. |
| **m-01** loading strip `.combine` | **FIXED** | `PreviewGridView.swift:385` `.contain`; tak ada lagi `.combine` yang membungkus tombol (grep). |
| **m-02** false empty saat load | **FIXED** | `content` memakai `loadingState` bila `isPreviewLoading && page == nil` (`:393-410`); pager "Loading rows…" (`:634`). 27/28: pager "Rows 1-100 of 180", "1 of 2"; tidak ada "Rows 0 of 0"/"No rows to preview". |
| **m-03** 26 selected NULL | **FIXED** | 26: baris terseleksi = baris 2 (bg `#E0EFFE`, y=209-236) berisi box `""` (border 23×18, x 493-515); NULL di baris 3 (teks NULL + dashed). README:57 akurat. |
| **m-04** 25 "raw-text banner" | **FIXED (doc)** | README:56 kini "8 quarantined, 0 skipped, invariant … (counts; raw text is in the report model, not rendered)" — akurat. |
| **m-05** menu Evict <24 | **FIXED** | `ExploreRootView.swift:263` `.frame(minHeight: 24)`. |
| **m-06** A1 walkthrough | **FIXED (wording)** | a11y:13 "PASS (implementation; live walkthrough P4)". |
| **m-07** A7 wording | **FIXED** | a11y:20 "measures the documented pairs … no measured pair fails". |
| **m-08** D11 desimal | **OPEN (minor/caveat)** | Sel masih `1999.85`/`0.1` (STATE backlog: keputusan kontrak/P4; jangan hard-code di view). |
| **m-09** invalid cell copy | **OPEN (minor/caveat)** | Masih `⚠ <original>` vs copy deck `⚠ n/a`; detail menyimpan original. |
| **m-10** toolbar title | **OPEN (accepted)** | "Explore" vs project name shell; tidak ada project di P2 (honest), perlu catatan C2. |
| **m-11** test B-02 clean preview | **FIXED** | `ExploreModelTests.swift:623-631` asserts `"preview · 3 loaded / 3 read"`. |

## 3. Exit criteria

### 3.1 DoD card

| Kriteria | Status | Bukti |
|---|---|---|
| App target + shell; golden path | PASS (build tak dijalankan) | target & shell; 03/05; 30 error nyata. |
| State P0/P1 terimplementasi | PASS | lihat §3.3; semua P0 + 8 P1 punya bukti. |
| Tanpa DataFrame; pin/evict/reload | PASS | tests; M-02R evicted/reload reset. |
| Null/empty/invalid; sampled/exact; source protection | PASS | 26 (`""`+NULL), 03/07, 09, 22. |
| A11y A1–A12; screenshot 1280/1100 light+dark | PASS | §3.4; P4 residual F-21. |
| verify 245/245; ledger/evidence | PASS (klaim tak direproduksi) | 41 UI test; 33 PNG; ledger akurat (kecuali m-02 di §4). |

### 3.2 FROZEN D1–D12 + copy

D1–D10, D12 PASS; D11 **PASS dengan caveat** (tipografi mono benar; format desimal engine belum dikelompokkan/2dp — backlog). Copy deck PASS; deviasi minor: invalid cell (m-09), toolbar title (m-10). D6 "Export anyway" absen; R3-01 tanpa `aria-current`.

### 3.3 State P0/P1

| State | Bukti |
|---|---|
| empty / fail / skip / quarantine / partial / null / `""` / invalid / sampled / protection / overwrite / success / evicted / changed / missing | 01,20,18,25,12,03/07,26,03,22,23,24,13,14,15 — PASS |
| partial + Load full | 12 (5,000+0+0+500=5,500) — PASS |
| full profile progress/cancel | 08 ("4 of 12", 33%, quick tetap), 09 (`previous profile is unchanged`, sampled) — PASS |
| no-match | 11 — PASS |
| diagnostics empty | 27 (data grid, "No issues found") — PASS |
| over budget | 28 (61.4 KB / 1.02 KB, Evict, menu 24) — PASS |
| pinned | 03/05/12/26 — PASS |
| reload running | 29 (state-only, disclosed) — PASS |
| **export write failure** | 30 (real Cocoa permission error, no artifact, source unchanged) — PASS |

P2: cache-hit (`cached · generation 0` di 26/29), columns popover/cell detail (kode), preflight (catatan, bukan pilihan proceed) — cukup untuk P2.

### 3.4 A1–A12

A1 **PASS (implementasi; live walkthrough P4)**, A2 **PASS** (ring 17/32 piksel aksen 2 px light+dark; sheet memakai `focus == …` nyata), A3 PASS (error focus import), A4/A5 **PASS (kontrak; live VO → P4)**, A6 PASS (NULL/`""`/invalid, 26), A7 PASS (tertiary hanya disabled + separator; pasangan terukur lulus), A8 PASS, A9 PASS (termasuk menu Evict 24), A10 PASS (Cancel + ring 23), A11 PASS, A12 PASS (tanpa animasi).

## 4. Temuan (tidak ada blocking/major)

### MINOR

- **r3-m-01 (D11/copy):** sel desimal masih format engine (`1999.85`, `0.1`) vs copy deck `1,999.85`/2dp. Sudah tercatat di STATE backlog sebagai keputusan kontrak/P4; jangan hard-code di view. Dampak kosmetik pada tabel.
- **r3-m-02 (ledger):** baris `TASK-P2-005` di `TASKS.md:45` masih "37 test UI / 32 PNG", sedangkan REM-6 = 41 UI / 33 PNG; baris REM-6 sudah benar. Stale historical row, bukan regresi.
- **r3-m-03 (copy):** sel invalid menampilkan original mentah (`⚠ unknown`) vs `⚠ n/a` + detail; lebih informatif, tetapi deviasi copy deck. Owner dapat menerima atau minta `⚠ n/a` dengan original di detail.
- **r3-m-04 (a11y):** error tulis export (`ExportDraft.swift:243-247`) tidak di-announce dan fokus tidak pindah ke banner (S5 "fokus ke field error"); banner terlihat di atas form, tetapi VO/keyboard tidak diberi tahu. Tambah `AccessibilityAnnouncer.announce` + focus banner.
- **r3-m-05 (copy/affordance):** import sheet menulis "listed in the report", tetapi tidak ada tombol "View report" di sheet dan raw quarantined text tidak dirender di mana pun (design S1); README sudah jujur. Tambah aksi atau ubah copy.
- **r3-m-06 (C2):** toolbar memakai "Explore" alih-alih project name shell; diterima karena P2 belum punya project, tetapi belum dicatat sebagai deviasi.

Tidak ada temuan blocking, major, data-loss, atau regresi visual baru.

## 5. Overclaim audit (r3)

| Klaim | Lokasi | Status |
|---|---|---|
| 30 = real write error, no artifact, source unchanged | README:61 | **TRUE** (OCR banner; form, bukan success). |
| 31 = null/empty/malformed/invalid policy | README:62 | **TRUE** (OCR: Null tokens, 2 empty radios, Fail/Skip/Quarantine, Invalid values). |
| 33 = column types + conversion warning | README:64 | **TRUE** (12 tipe + warning items). |
| 26 = `""` selected, NULL adjacent | README:57 | **TRUE** (bg seleksi baris 2 + box `""`; NULL baris 3). |
| 27/28 = preview awaited, no loading placeholder | README:58 | **TRUE** (data 180 baris; "Rows 1-100 of 180"). |
| 25 = counts, raw text not rendered | README:56 | **TRUE**. |
| 08/09/16/22/32 | README | **TRUE** (diverifikasi r2; tidak berubah). |
| A1/A7 wording | a11y:13,20 | **TRUE** (qualified). |
| 33 PNG, ukuran 1280×820/1100×700/920×668/720×660 | README:4 | **TRUE** (33/33), light/dark berbeda. |
| 245/245 | commit/ledger | Tidak direproduksi reviewer ini (contract reviewer). |
| .build 0 tracked; design untouched | — | **TRUE**. |

## 6. Verdict & rekomendasi

**PASS-WITH-CAVEATS.** Semua blocking/major r1–r2 tertutup dengan bukti yang saya verifikasi sendiri: folder destination ditolak di tiga lapis + test, 30 menampilkan error tulis nyata, 31/33 menampilkan policy/tipe, 26 memilih `""`, 27/28 tidak lagi memalsukan empty state, target 24, dan tidak ada `.build` terlacak. Geometri 4-region (52/240/718/320 dan 52/240/538/320), 7/8 kolom @718, 5/8 @538, tanpa zebra, D6 absen, R3-01 tertutup tetap benar.

**P3 boleh dimulai** setelah owner meratifikasi verdict ini. Caveat non-blocking:
1. **P4/F-21:** live VoiceOver (3 sel, progress, aksi banner), screenshot focus key-window nyata, Reduce Motion runtime, live keyboard-only walkthrough (A1).
2. **Backlog/visual:** D11 format desimal (`1999.85`, `0.1`) — butuh keputusan kontrak/P4; copy sel invalid; announce/focus error export; "View report" import; stale TASK-P2-005 row; catatan deviasi toolbar.

Tidak ada yang perlu remediasi round 4; caveat di atas cukup dicatat di STATE/backlog dan dikerjakan di P3/P4.

## 7. Residual manual (pemilik)

1. `./scripts/verify.sh` 245/245 + buka app di window nyata (contract reviewer).
2. Live VoiceOver + key-window focus + Reduce Motion (P4).
3. Uji manual folder destination (ditolak), read-only parent (error), partial export, reload 1M.
4. Desimal sel (`1999.85`, `0.1`) — keputusan kontrak/P4 (STATE backlog).
