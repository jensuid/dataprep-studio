# Respons Review UX/Visual Ronde 2 — Explore (P2)

> **Status: REVISION 2 — r2 PASS-WITH-CAVEATS; FROZEN pending sign-off.**
> Basis: `design-review-round2.md` (PASS-WITH-CAVEATS, 2026-12-02), engine P2 + REM-4 `6bbdc59` (204/204).
> Perubahan hanya di `docs/design/explore/`. Tidak ada perubahan kode/test/FROZEN/STATE/TASKS; tidak ada
> `swift build`/`swift test`.

## 1. Ringkasan

R2-01/F-08, R2-02 (fake progress), dan R2-03/F-14 (`Unpin` dataset aktif) sudah diperbaiki. F-09 tetap
**conditional/future** dan kini dicatat eksplisit untuk FROZEN. F-21 tetap **partial sampai `[UI]`** untuk
bukti native, tetapi kontrak `aria-selected`/`aria-rowindex` sudah dilengkapi. Minor R2-04..R2-12 sudah
diperbaiki.

## 2. Tabel temuan r2 → status

| ID | Status | Bukti / perubahan |
|---|---|---|
| **R2-01 / F-08** | **fixed** | W4 `:1255` “Columns 8 selected / 12”; `:1264` “5 of 8 selected fit · scroll → for items, order_date, note”; `:1356` “8 of 12 selected · 5 fully visible”; W4b `:1487`, `:1493`, `:1508` (7 of 8); caption W4 `:1422`, W4b `:1536`; W10 `:2327` (5 @538 / 7 @718; 4 hidden tidak ada di DOM). **Tidak ada lagi klaim “8 visible” atau “scroll 4 more”.** |
| **R2-02** | **fixed** | W5 `:1580–1586`: “Loading next page … **indeterminate**”, “Preview queries have no progress API; no percentage is claimed.” Bar 62% dihapus. `state-inventory.md:95` juga “indeterminate tanpa persentase”. |
| **R2-03 / F-14** | **fixed** | W8 `:2151–2154`: dataset aktif selalu pinned; tombol **“Unpin (switch first)” disabled** + alasan; hanya dataset non-aktif yang dapat di-unpin. `flow.md:219`; `prototype-hooks.md:349`, `:368`. |
| **R2-04** | **fixed** | W1 `:679`: “Empty unquoted field is kept as empty string; only string columns can store it (numeric columns then fail conversion → null/invalid).” Policy tidak diubah. |
| **R2-05** | **fixed** | Badge disamakan: W4 `:1365`, W6 `:1799`, W10 `:2316` memakai **“⚠ 2 categories”** (bukan “warnings”). |
| **R2-06** | **fixed** | W4b rows kini `aria-rowindex` 1–6 (`:1498–1503`); W4/W4b selected row memakai `aria-selected="true"` (`:1289`, `:1499`), bukan `aria-current`; W10 `:2280`, `:2315`; `prototype-hooks.md:212`; `token-mapping.md:25`. `aria-current` tinggal untuk source aktif. |
| **R2-07** | **fixed** | `design-review-round1-response.md` §3: overwrite / source protection = **720 × 290,9 / 289,8** (body 183/182), bukan 403/401. |
| **R2-08** | **fixed** | `state-inventory.md:12`: definisi `empty` tidak lagi memakai `rowCount == 0`; hanya “belum ada source” atau `totalRows == 0` setelah filter; header-only = `emptyFile`. |
| **R2-09** | **fixed** | `README.md:34–35`: pemetaan `rowsRead`=read, `rowsImported`=loaded, `rowsSkipped`=skipped, `rowsQuarantined`=quarantined, `rowsOmitted`=not loaded. |
| **R2-10** | **fixed** | W3b `:967` “Row issues 12 + conversion 1 · showing 4”; `:991` “4 of 13 are shown (12 row + 1 conversion)”. Tidak lagi “Issues 12”. |
| **R2-11** | **fixed** | W4b caption `:1536`: “Cuplikan: 6 dari 100 baris dan 3 dari 5 top values.” |
| **R2-12** | **fixed** | `review-checklist.md` langkah 2: gunakan viewport ≥1328 untuk W4b; pada 1280 frame-wrap scroll 48 px. Caption W4b `:1536` mencatat batas yang sama. |
| **F-09** | **conditional (recorded)** | W7e `:2031–2037`: mock berlabel “contractual/future”; teks menegaskan **D6 bukan acceptance criterion P2**, `[UI]` tidak boleh mengimplementasikan “Export anyway” sampai ada sumber `.error`. `review-checklist.md:99`; FROZEN akan mencatat D6 conditional. |
| **F-21** | **partial (proof pending `[UI]`)** | Kontrak lengkap: 10 sheet `role=dialog`/`aria-modal`/`aria-labelledby`; grid `role=grid` + `aria-rowcount/colcount`; W4b `aria-rowindex`; row selection `aria-selected`/`.isSelected` (W10 `:2280`, `:2315`). Bukti native sheet/grid/VoiceOver tetap `[UI]`. |

## 3. Ukuran terukur (Chromium headless, border-box)

| Elemen | Terukur |
|---|---|
| Frame W4 | **1100 × 700**, grid **538** |
| Frame W4b | **1280 × 820**, grid **718** |
| Kolom terpilih vs muat penuh | **8 selected; 5 penuh @538; 7 penuh @718**; 4 hidden tidak ada di DOM |
| Import sheet W1/W2 | **920 × 668** (body 560; scroll internal) |
| Export sheet W7a | **720 × 660** (body 551; scroll internal) |
| Overwrite | **720 × 290,9** (body 183) |
| Source protection | **720 × 289,8** (body 182) |
| Halaman | 1440/1280/1100: `scrollWidth == innerWidth` |

HTML: **0 tag mismatch, 0 duplicate ID**; tidak ada console error. Kontras tidak berubah (token sama):
`text-secondary` 6.35/6.39; `accent-text` di accent-muted 4.96/5.00; warning 5.64/7.64; error 5.09/6.04;
success 5.98/7.61; putih di `accent-control` 5.59/5.13. N-15 tidak dipakai.

## 4. Sisa open items (bukan blocking baru)

| Item | Pemilik | Catatan |
|---|---|---|
| F-09 D6 conditional | Owner/FROZEN | Catat **D6 = conditional/future**, bukan acceptance P2; mock W7e tidak boleh masuk `[UI]` |
| F-21 bukti native | `[UI]`/P4 | `aria-selected`, rowindex, VoiceOver/focus; kontrak W10 sudah ada |
| Owner visual sign-off | Owner | 1280×820 + 1100×700; frame W4b tersedia |
| A11y sign-off | `[UI]`/P4 | A1–A12 menunggu bukti implementasi |
| Entri FROZEN | Owner | Belum ditulis; tidak ada klaim FROZEN |

## 5. Pertanyaan untuk r3/owner

1. Apakah copy “8 selected; 5 penuh @538 / 7 penuh @718; scroll untuk sisa terpilih; 4 hidden via popover”
   sudah cukup jujur, atau perlu mengurangi lebar kolom agar 8 benar-benar muat?
2. Apakah `Unpin (switch first)` disabled sudah cukup, atau perlu aksi terpisah “Switch dataset…”?
3. Apakah F-09 cukup dicatat di FROZEN sebagai conditional, atau mock W7e harus dihapus dari artefak?
4. Apakah F-21 boleh ditutup sebagai kontrak dan bukti native dipindahkan sepenuhnya ke `[UI]`?
