# Respons Review UX/Visual Ronde 1 — Explore (P2)

> **Status: REVISION 1 — review r1 FAIL; D1–D12 decided; FROZEN pending r2.**
> **Historis:** revisi aktif ada di `design-review-round2-response.md` (r2 PASS-WITH-CAVEATS).
> Basis kontrak: engine P2 `p2-engine-gate` + REM-4 `6bbdc59` (verify 204/204); Design Foundation FROZEN.
> Cakupan perubahan: hanya `docs/design/explore/`. Tidak ada perubahan kode/test/FROZEN/STATE/TASKS.
> Tidak ada `swift build`/`swift test`.

## 1. Ringkasan

Enam blocking (F-01..F-06), sebelas major (F-07..F-17), dan sepuluh minor (F-18..F-27) sudah dipetakan.
Semua blocking **fixed**. Major fixed, kecuali F-09 yang **conditional by design** (D6 hanya berlaku bila
kontrak `.error` ada; P2 engine hanya `.warning`). Minor fixed, kecuali bukti implementasi F-21 (semantik
wireframe sudah diperbaiki; bukti native sheet/grid menunggu `[UI]`). Tidak ada item yang di-defer tanpa catatan.

**Catatan F-01 — perbedaan angka reviewer:** angka reviewer `4,988 loaded / 84,214 not loaded` mengasumsikan
preview limit dihitung **sebelum** malformed policy. Engine menghitung `rowsRead` untuk setiap baris, menerapkan
malformed policy lebih dulu (`CSVImport.swift:196–215`), lalu hanya menambah `rowsOmitted` ketika
`sourceRows.count >= previewLimit` (`CSVImport.swift:221–223`). Jadi untuk 89.214 baris, limit 5.000, dan 12
malformed: **rowsRead 89.214 · rowsImported 5.000 · rowsSkipped 12 · rowsQuarantined 0 · rowsOmitted 84.202**.
Invarian `DataEngineModels.swift:307` terpenuhi: 5.000 + 12 + 0 + 84.202 = 89.214. Ini bukan pilihan desain;
mengikuti perilaku engine aktual dan instruksi lead.

## 2. Tabel F-ID → status

| ID | Status | Bukti / perubahan | Catatan |
|---|---|---|---|
| **F-01** | **fixed** | `wireframes.html:799–808` (W2 read 89.214 / loaded 5.000 / skipped 12 / not loaded 84.202 + invarian); `:855` report strip; `:947–966` W3b; `:1083–1116` W3e; `:2082–2087` W8; W4 sidebar `:1213` “5,000 loaded / 89,214 read”; `flow.md` §5.2; `state-inventory.md` §3/§4; `prototype-hooks.md` test hook; `review-checklist.md` copy deck | “Not loaded”, bukan “not read”; 4.988/84.214 reviewer diganti sesuai semantik engine (lihat §1). |
| **F-02** | **fixed** | W4 `:1393` missing **500 (5.0% of sample)**; `:1430` distinct **3,412** (note); profile memilih `status` (string) untuk top values `:1416`; W6 quick `:1710` 500; W4 top values status 7.120/1.240/980/520/140 = 10.000; `total` tidak punya top values (distinct >20 → nil) | Tidak ada ekstrapolasi; count sample ≤10.000. `README.md` M-09 dan `state-inventory.md` §5.1 diperbaiki. |
| **F-03** | **fixed** | W2 sample `:847–851`: `note` = `""` (string), `discount` = NULL/`⚠ <invalid>`; W4 `:1289–1301`: empty hanya di `note`, invalid di `items`; W5 cell detail `:1667–1677`; `token-mapping.md` sel empty; `state-inventory.md` §5.2 butir 7 | `PreviewCell.emptyString` hanya string; decimal blank = NULL/invalid. |
| **F-04** | **fixed** | W8 `:2146` copy “Evict a dataset…”; frasa “raise the budget in settings” dihapus; note `:2151` “Budget is fixed for this session” | `memoryBudgetBytes` init-only; tidak ada janji setting. |
| **F-05** | **fixed** | W6 diagnostics `:1810–1829`: 2 item hanya `malformedRow`/`conversionFailed`, tanpa `basis:`/`missingValueRate`; W4 teaser `:1416`; W7 quality note `:1940` dipisah sebagai profile; `prototype-hooks.md` §6 | Hanya severity/code/message/column; null-rate bukan diagnostic. |
| **F-06** | **fixed** | W5 `:1561–1570` state `emptyFile`; klaim header-only/0-row dihapus; `flow.md` §5.3; `state-inventory.md` S2/S5; `review-checklist.md` P1 | 0-row dataset tidak ada di P2. Filter no-match tetap ada. |
| **F-07** | **fixed** | W4 `:1268–1330`: semua baris `paid`; total 999.99 → 0.00; filter `status = paid`; sort `total ↓`; filtered count 178.942 | Mock konsisten dengan filter/sort. W4b juga konsisten. |
| **F-08** | **fixed** | W4 `:1256` **Columns 8 / 12**; `:1265` scroll 4 more; statusbar `:1356` 8 of 12; W5 popover 8 checked + 4 hidden `:1630–1637`; note W4 #8 | Tidak ada lagi 12/12 atau “6 more”. |
| **F-09** | **partial (conditional)** | W7e `:2044–2051` mock “Export anyway” berlabel **contractual/future**; `review-checklist.md` D6; `prototype-hooks.md` export rules | Tetap D6 decided; P2 engine hanya `.warning`; tidak ada klaim `.error` nyata. |
| **F-10** | **fixed** | W4 badge `⚠ 2 warnings` `:1366`; W6 `:1810–1829` badge 2 categories, “945 issues across 2 codes, first 100 retained”; W3b `:966` “Issues 12 · showing 4”; hooks §6 mendefinisikan agregasi badge | Badge = jumlah kode, bukan item; cap 100/1.000 jelas. |
| **F-11** | **fixed** | W7 quote field `:1896` “Quote character … effective” + hint `:1900` “inherit… dataset imported with `'` exports with `'` (N-22 fixed)”; W9 `:2190` delimiter/encoding/quote; `prototype-hooks.md` §7 quote optional/inherits | Tidak ada “fixed in this engine version”; sesuai REM-4. |
| **F-12** | **fixed** | W7 `:1940` “Quality note: 5.0% … (quick profile, sampled 10,000 / 248,310 — not a diagnostic)”; W6 quick 500; state-inventory §5 basis matrix | Rate bukan diagnostic; label sampled eksplisit. |
| **F-13** | **fixed** | Terukur: W4 **1100×700**, W4b **1280×820**, grid **538/718**, import sheet **920×668**, export sheet **720×660** (body scroll); W10 §10.6 `:2333–2337`; `flow.md:61`; `review-checklist.md` §1/§9 | Frame 1280 benar-benar dirender; sheet muat di 700. |
| **F-14** | **fixed** | W8 pin `:2161` “Switching pins the new dataset first; unpin only after another dataset is active”; W4 note #1; `flow.md` §6 aturan 1 | Urutan pin/unpin aman. |
| **F-15** | **fixed** | W4 toolbar `:1189` “Session only · not saved”; grid header “source unchanged” dihapus; sidebar footer `:1231` “session-only”; W9 tetap “Source unchanged” setelah export | M-07 disclosure; tidak ada indikator Save palsu. |
| **F-16** | **fixed** | W4 header `status` `col-selected` `:1270`; action “Profile this column” `:1244`; W4b `:1492`; note #11 `:1434` | Sinkronisasi seleksi kolom → profile terlihat. |
| **F-17** | **fixed** | W3e quarantine `:1083–1116`; W3f `noValidRows`/`emptyFile`/“Reading file…” `:1131–1165`; W5 emptyFile; state-inventory S1 states | Frame P0 quarantine + empty/no-valid/loading tersedia. |
| **F-18** | **fixed** | W8 evicted hanya “Reload” + “Re-import…” `:2099`; tidak ada “Reload now” | — |
| **F-19** | **fixed** | W7b `:1954` “after the engine reports…”; W9 write error memakai pesan aktual + saran permission/disk `:2213–2215` | — |
| **F-20** | **fixed** | W7b “⚠ Replace file” `:1981`; D9 konsisten | Ikon ditambahkan. |
| **F-21** | **partial** | Sheets `role=dialog` + `aria-modal` + `aria-labelledby` (W1 `:591`, W2 `:755`, W3a–e, W7 `:1866`, W7b/c); W4 grid `role=grid` + `aria-rowcount/colcount` `:1268`; badge teks `⚠ 2 warnings`; W10 §10.5 `:2322–2331` | Bukti implementasi native sheet/grid menunggu `[UI]`; kontrak a11y lengkap. |
| **F-22** | **fixed** | `data-ex-id` pada W1 sheet/delimiter/preview, W2 load/update, W4 root/search/columns/sort/grid/profile, W7 sheet/destination/primary, W8 reload; peta di `prototype-hooks.md` §2.1 | Reviewer dapat `grep data-ex-id`. |
| **F-23** | **fixed** | W3b “Issues 12 · showing 4” `:966`; W3d attempted/succeeded dihapus, hanya Failed/Examples/Policy `:1090–1094` | Tidak ada field imajiner. |
| **F-24** | **fixed** | W7 “new file by default” `chip` netral `:1877`; “round-trip” `chip` netral `:1905` | Warning hanya untuk isu data. |
| **F-25** | **fixed** | W4 order_date `2026-01-01 … 2026-11-30` `:1401`; caption “10 dari 100 baris” `:1440`; W1 duplicate preview header dihapus; “Other” delimiter punya input `char` `:619–622` | — |
| **F-26** | **fixed** | `directions.md` 538/718; W10 §10.6 ukuran; `token-mapping.md` T5 doc chrome 20/18/9 px; `#fff` print diganti `var(--ds-surface)` | — |
| **F-27** | **fixed** | `README.md` status Revision 1; `review-checklist.md` D1–D12 ☑ decided, copy ☑, sign-off r1 FAIL, DoD; response file ini | FROZEN tetap pending r2, bukan diklaim. |

## 3. Bukti ukuran (Chromium headless, border-box)

| Elemen | Terukur | Catatan |
|---|---|---|
| Frame W4 | **1100 × 700** | window minimum; grid 538 |
| Frame W4b | **1280 × 820** | design target; grid 718 |
| Sidebar / inspector | 240 / 320 | token |
| Import sheet (W1/W2) | **920 × 668** | body client 560; konten 930/831 → scroll internal |
| Export sheet (W7a) | **720 × 660** | body client 551; konten 678 → scroll internal |
| Overwrite / source protection | 720 × 290,9 / 289,8 (body 183/182) | tidak perlu scroll |
| Halaman | 1280 = innerWidth | tidak ada horizontal page scroll |

HTML: **0 tag mismatch**, **0 duplicate ID**, semua anchor TOC valid. Kontras dihitung ulang: `text-secondary`
6.35/6.39 di surface; `accent-text` 5.80/6.56; tint warning 5.65/7.67; error 5.11/6.05; success 5.99/7.65;
putih di `accent-control` 5.59/5.13. N-15 tetap known issue (3.86 dark idle) dan tidak dipakai.

## 4. Deferred / masih terbuka

| Item | Alasan | Kapan |
|---|---|---|
| F-09 D6 | P2 engine tidak punya `.error`; mock berlabel contractual | Bila kontrak baru menambah `.error`, sebelum `[UI]` |
| F-21 bukti implementasi | role/aria hanya bisa dibuktikan di `[UI]`; kontrak sudah tertulis | `[UI]` + P4 a11y |
| F-13 owner visual sign-off | Butuh review owner pada 1280×820 + 1100×700 | Sebelum FROZEN |
| F-27 r2 | Status sudah sync; verdict r2 belum ada | Review r2 |

## 5. Pertanyaan untuk reviewer r2

1. **F-01:** Apakah Anda menerima `rowsImported 5.000` / `rowsOmitted 84.202` berdasarkan semantik limit
   engine (`CSVImport.swift:221–223`) — bukan 4.988/84.214? Jika tidak, mohon tunjukkan test/kontrak yang
   menyatakan limit dihitung sebelum malformed policy.
2. **F-09:** Apakah mock W7e berlabel “contractual/future” cukup, atau D6 harus dihapus dari P2 dan dicatat
   sebagai future contract?
3. **F-13:** Apakah 720×660 dengan body scroll internal dapat diterima untuk window 700, atau perlu sheet
   yang lebih pendek/dua kolom?
4. **F-17:** Apakah frame quarantine/no-valid/empty/loading di W3 sudah cukup sebagai bukti P0?
5. **F-21:** Apakah pemakaian native SwiftUI sheet/table (dengan semantik W10 §10.5) dapat diterima sebagai
   ganti role HTML, atau perlu custom overlay?
6. **F-27:** Mohon konfirmasi bahwa status “Revision 1 — r1 FAIL; D1–D12 decided; FROZEN pending r2” sudah
   sesuai, dan tidak ada keputusan owner yang perlu diulang.
