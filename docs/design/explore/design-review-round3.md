# Review UX/Visual Independen — Explore (P2), Ronde 3 (tertarget)

> **Reviewer:** sesi/agent berbeda (`p2-design-reviewer`) — C6 `docs/EXECUTION_PROTOCOL.md` §4a.
> **Tanggal:** 2026-12-02 (Asia/Jakarta). **Revisi yang direview:** commit `b398cbc` + `design-review-round2-response.md`.
> **Basis:** `design-review-round2.md`, engine P2 `p2-engine-gate` + REM-4 `6bbdc59` (204/204), `Sources/DataEngine/*.swift` (read-only), Design Foundation FROZEN.
> **Bukan FROZEN.** Tidak ada file lain yang diubah; tidak ada commit; tidak ada `swift build`/`swift test`.

## VERDICT: PASS-WITH-CAVEATS

**Alasan:** ketiga major r2 — **F-08/R2-01** (klaim kolom), **R2-02** (fake progress), **F-14/R2-03** (`Unpin` dataset aktif) — sudah **fixed** dan terverifikasi. Tidak ada blocking baru. Yang tersisa adalah caveat yang memang direncanakan: **F-21** bukti native `[UI]` (kontrak sudah lengkap) dan **F-09** D6 conditional/future yang harus dicatat di FROZEN, plus **owner visual sign-off** 1280×820 + 1100×700 dan entri FROZEN. Karena itu bukan PASS penuh, tetapi tidak ada alasan FAIL.

---

## 1. Status targeted

| Item | Status | Bukti / penilaian |
|---|---|---|
| **F-08 / R2-01** | **fixed** | W4 `:1255` “Columns 8 selected / 12”; `:1264` “5 of 8 selected fit · scroll → for items, order_date, note”; `:1356` “8 of 12 selected · 5 fully visible”. W4b `:1493` “7 of 8 selected fit · scroll → for note”; `:1508` “8 of 12 selected · 7 fully visible”; caption `:1536` “7 muat penuh; note lewat scroll; 4 hidden tidak ada di DOM”. W10 `:2327` mengukur 5@538 / 7@718. Tidak ada lagi “8 visible” atau “scroll 4 more”. |
| **R2-02 / fake progress** | **fixed** | W5 `:1583–1586` “Loading next page … indeterminate” + “Preview queries have no progress API; no percentage is claimed”; bar 62% dihapus. `state-inventory.md:95` juga “indeterminate tanpa persentase”. |
| **F-14 / R2-03** | **fixed** | W8 `:2151–2154`: “orders.csv is the active dataset, so it stays pinned”; tombol `Unpin (switch first)` **disabled** + `title` + alasan; hanya dataset non-aktif dapat di-unpin. `flow.md:218–221`, `prototype-hooks.md:349`, `:368` konsisten. |
| **F-21 / R2-06** | **partial (proof `[UI]`)** | W4b rows kini `aria-rowindex` 1–6 (`:1498–1503`); selected row memakai `aria-selected="true"` (`:1289`, `:1499`), bukan `aria-current`; W10 `:2280`, `:2315`; `prototype-hooks.md:212`; `token-mapping.md:25`. **Residual minor:** `aria-current` masih ada pada selected profile column (`:1386`, `:1519`) — lihat R3-01. Bukti native sheet/grid/VoiceOver tetap `[UI]`. |
| **F-09** | **conditional (recorded)** | W7e `:2031–2037` jelas “Mock only — not a P2 state”; “D6 is not a P2 acceptance criterion; FROZEN records it as conditional/future and `[UI]` must not implement”. `review-checklist.md:99`, `:282`. Tidak disalahartikan sebagai state nyata. FROZEN **belum** memuat catatan conditional ini; harus ditulis saat entri FROZEN. |
| **R2-04** | **fixed** | W1 `:679` “Empty unquoted field is kept as empty string; only string columns can store it (numeric columns then fail conversion → null/invalid)”. |
| **R2-05** | **fixed** | Badge “⚠ 2 categories” konsisten di W4 `:1365`, W4b `:1511`, W6 `:1799`, W10 `:2316`; tidak ada “2 warnings”. |
| **R2-06** | **fixed (kecuali R3-01)** | `aria-selected` untuk row, `aria-rowindex` W4b, `aria-current` untuk source aktif; residual col-row. |
| **R2-07** | **fixed** | `design-review-round1-response.md:65`: overwrite/source **720×290,9 / 289,8** (body 183/182), bukan 403/401. |
| **R2-08** | **fixed** | `state-inventory.md:12` tidak lagi memakai `rowCount == 0`; empty = belum ada source atau `totalRows == 0` setelah filter; header-only = `emptyFile`. |
| **R2-09** | **fixed** | `README.md:34–35` memetakan `rowsRead`=read, `rowsImported`=loaded, `rowsSkipped`=skipped, `rowsQuarantined`=quarantined, `rowsOmitted`=not loaded. |
| **R2-10** | **fixed** | W3b `:967` “Row issues 12 + conversion 1 · showing 4”; `:991` “4 of 13 are shown (12 row + 1 conversion)”. |
| **R2-11** | **fixed** | W4b caption `:1536` “Cuplikan: 6 dari 100 baris dan 3 dari 5 top values”; W4 caption `:1422` tetap 10/100. |
| **R2-12** | **fixed** | `review-checklist.md:13` instruksi viewport ≥1328 untuk W4b; caption `:1536` mencatat batas frame-wrap 48 px. |

---

## 2. Temuan baru (hanya satu, minor)

| ID | Severity | Lokasi | Bukti | Expected vs actual | Saran |
|---|---|---|---|---|---|
| **R3-01** | **minor** | `wireframes.html:1386` (W4) dan `:1519` (W4b): `<div class="col-row on" role="listitem" aria-current="true">` | W10 `:2280`/`:2315` dan response menyatakan “`aria-current` hanya untuk source aktif”, tetapi selected profile column masih memakai `aria-current`. Total `aria-current` = 4: 2 source aktif + 2 selected col-row. | Pilih satu: (a) kontrak mengizinkan `aria-current` untuk selected item di daftar kolom, atau (b) ganti dengan `aria-selected` pada listbox/option dan sisakan `aria-current` hanya untuk source. | Perjelas kontrak; tidak blocking, tetapi jangan mengklaim “hanya source” bila markup masih memakai col-row. |

Tidak ada regresi fungsional lain: filter/sort W4/W4b tetap konsisten (semua `paid`, total menurun), angka partial F-01 tetap 89,214/5,000/12/84,202, empty string tetap hanya `note` string, quote tetap inherit, quality note tetap sampled.

---

## 3. Verifikasi ukuran, HTML, kontras

| Elemen | Terukur ulang | Klaim revisi | Status |
|---|---|---|---|
| Frame W4 | **1100 × 700** | 1100×700 | Cocok |
| Frame W4b | **1280 × 820** | 1280×820 | Cocok |
| Grid W4 / W4b | **538 / 718** | 538 / 718 | Cocok |
| Import sheet W1/W2 | **920 × 668** (body 560; konten 930/831) | 920×668; body scroll | Cocok |
| Export sheet W7a | **720 × 660** (body 551; konten 678) | 720×660; body scroll | Cocok |
| Overwrite / source protection | **720 × 290,9 / 289,8** | 290,9 / 289,8 | Cocok (sudah dikoreksi dari 403/401) |
| Halaman 1440/1280/1100 | `scrollWidth == innerWidth` | sama | Cocok |
| W4b di viewport 1280 | frame-wrap 1232 vs frame 1280 → scroll 48 px | butuh ≥1328 | Cocok dengan catatan reviewability |

- **HTML:** 0 tag mismatch, **46 ID unik / 0 duplikat**, 24 `data-ex-id` unik, semua anchor TOC valid, 0 console error (Chromium).
- **ARIA:** 10 sheet `role="dialog"` + `aria-modal` + `aria-labelledby` valid; grid `role="grid"` + `aria-rowcount/colcount`; W4b 6 baris `aria-rowindex` 1–6; selected row `aria-selected`.
- **Kontras:** tidak berubah; `text-secondary` 6,35/6,39; `accent-text` di `accent-muted` 4,96/5,00; warning 5,64/7,64; error 5,09/6,04; success 5,98/7,61; putih di `accent-control` 5,59/5,13. N-15 tidak dipakai.
- **Catatan:** W4b 1280×820 **dapat diterima sebagai artefak review** meskipun butuh viewport ≥1328 untuk melihat frame utuh; frame sendiri benar 1280×820 dan halaman tidak overflow. Ini batas chrome dokumen, bukan desain produk, dan sudah diinstruksikan di `review-checklist.md:13`.

---

## 4. Jawaban pertanyaan response r2

1. **Copy kolom** “8 selected; 5 penuh @538 / 7 penuh @718; scroll untuk sisa terpilih; 4 hidden via popover” **sudah cukup jujur**. Tidak perlu memaksa 8 kolom muat; justru klaim lama yang dipaksa “8 visible” yang salah. Pertahankan copy ini dan angka W10 §10.6.
2. **`Unpin (switch first)` disabled** sudah cukup; tidak perlu aksi terpisah “Switch dataset…” selama copy menjelaskan “switch first” dan `flow.md`/`hooks` konsisten. Alternatif “Switch dataset…” boleh, tetapi bukan syarat.
3. **F-09** cukup **dicatat di FROZEN sebagai conditional/future**, dan mock W7e **tidak perlu dihapus** selama label “Mock only — not a P2 state” dipertahankan dan `[UI]` tidak mengimplementasikannya. Jika FROZEN tidak mau mencatat conditional, mock harus dikeluarkan dari artefak P2; jangan dibiarkan ambigu.
4. **F-21** boleh ditutup sebagai **kontrak**; bukti native (VoiceOver, focus trap, sheet/grid) dipindahkan sepenuhnya ke `[UI]`/P4. Perbaiki dulu R3-01 agar klaim “aria-current hanya source” benar.

---

## 5. DoD FROZEN — setelah revisi 2

| Butir | Status | Catatan |
|---|---|---|
| D1–D12 diputuskan | **Selesai** | D6 conditional perlu ditulis di entri FROZEN. |
| Copy deck + koreksi | **Selesai** | F-01/F-02/F-03/F-05/F-12; R2-09 mapping. |
| Prioritas state | **Selesai** | 0-row dikeluarkan. |
| Needs contract | **Selesai dengan catatan D6** | Mock W7e future; tidak ada fitur P2 palsu. |
| REM-4 | **Selesai** (`6bbdc59`) | 204/204. |
| Review r3 (C6) | **Selesai — PASS-WITH-CAVEATS** | Laporan ini. |
| A11y sign-off | **Menunggu `[UI]`** | A1–A12; kontrak W10 lengkap; R3-01 minor. |
| Owner visual sign-off 1280×820 + 1100×700 | **Belum** | Frame W4b tersedia; butuh viewport ≥1328. |
| Entri FROZEN | **Belum** | Harus memuat D6 conditional, r3 verdict, dan catatan a11y `[UI]`. |

**Rekomendasi eksplisit:** **FROZEN boleh ditutup setelah owner visual sign-off 1280×820 + 1100×700**, dengan syarat entri FROZEN mencatat: (a) D6 = conditional/future, bukan acceptance P2, W7e tidak diimplementasikan sampai ada `.error`; (b) F-21 = kontrak selesai, bukti native `[UI]`/P4; (c) r3 PASS-WITH-CAVEATS dan R3-01 minor. **Tidak ada blocker desain tersisa.** Saya tidak menutup FROZEN; itu keputusan owner.

---

## 6. Tiga hal terpenting

1. **Ketiga major r2 sudah fixed dan terukur:** F-08 kini jujur (8 selected; 5/7 fully; scroll untuk sisa; 4 hidden tidak di DOM), F-14 `Unpin (switch first)` disabled, dan W5 indeterminate tanpa 62%. Tidak ada fake progress/klaim kolom yang tersisa.
2. **F-21 tinggal satu minor:** `aria-current` masih dipakai pada selected profile column di W4/W4b, padahal kontrak/response mengatakan hanya source aktif. Perbaiki kontrak atau markup; bukti native tetap `[UI]`. F-09 sudah jelas conditional, tetapi **belum tercatat di `FROZEN.md`**.
3. **FROZEN boleh ditutup setelah owner visual sign-off**, bukan sebelumnya. Yang tersisa hanya sign-off owner 1280/1100, a11y `[UI]`, entri FROZEN (D6 conditional + F-21 proof pending), dan R3-01 minor. Tidak ada alasan FAIL; verdict **PASS-WITH-CAVEATS**.

**Catatan penutup:** `[UI]` TASK-P2-005 tetap **BLOCKED** sampai entri FROZEN final ditulis. Review ini bukan FROZEN.
