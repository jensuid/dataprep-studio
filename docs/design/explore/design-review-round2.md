# Review UX/Visual Independen — Explore (P2), Ronde 2

> **Reviewer:** sesi/agent berbeda (`p2-design-reviewer`) — C6 `docs/EXECUTION_PROTOCOL.md` §4a.
> **Tanggal:** 2026-12-02 (Asia/Jakarta). **Revisi yang direview:** commit `38ffe11` (+ `design-review-round1-response.md`).
> **Basis kontrak:** engine P2 `p2-engine-gate` + REM-4 `6bbdc59` (204/204), `Sources/DataEngine/*.swift` (read-only); Spek §3.1–§3.8/§4.2/§4.3/§4.8/§5.3/§7.1; Design Foundation FROZEN.
> **Bukan FROZEN.** Laporan ini adalah input owner; tidak ada file lain yang diubah, tidak ada commit, tidak ada `swift build`/`swift test`.

## VERDICT: PASS-WITH-CAVEATS

**Alasan:** F-01..F-06 sudah fixed (termasuk koreksi angka F-01 yang benar), tidak ada blocking baru. Namun masih ada **tiga major** yang harus dicatat/diperbaiki sebelum FROZEN (F-08 physical column fit, F-14 `Unpin…` pada dataset aktif, dan progres preview 62% yang tidak punya API), ditambah **F-09 conditional** dan **F-21 partial** yang harus dicatat eksplisit di FROZEN. Karena itu bukan PASS penuh, tetapi juga bukan FAIL: tidak ada lagi kontradiksi kontrak yang blocking.

**Metode:** membaca ulang seluruh artefak revisi dan response; membaca `CSVImport.swift`/`DataProfiler.swift`/`PreviewPageGenerator.swift`; mem-parse HTML; mengukur ulang frame/sheet/kolom dengan Chromium headless (Google Chrome) pada `file://.../wireframes.html`; menghitung ulang kontras. Ukuran diukur pada viewport 1400×1000 (frame dipatok CSS), lalu dicek juga pada 1280×820 dan 1100×700 untuk overflow halaman.

---

## 1. Ringkasan & koreksi r1

**F-01 — koreksi reviewer r1 (diterima).** Angka r1 saya (`rowsImported 4,988`, `rowsOmitted 84,214`) **salah**; angka desainer benar: **`rowsRead 89,214 · rowsImported 5,000 · rowsSkipped 12 · rowsQuarantined 0 · rowsOmitted 84,202`**. Alasannya ada di kode: malformed/quarantine diproses **sebelum** cek preview limit (`CSVImport.swift:196–215`), dan limit memakai `sourceRows.count` (`:221–223`), yang hanya bertambah untuk baris well-formed; `rowsImported` = `sourceRows.count` (`:314`). Baris malformed tidak memakan slot preview, jadi 12 baris malformed + 5,000 baris well-formed = 5,000 imported dan 84,202 omitted, bukan 4,988/84,214. Invarian `rowsRead == imported + skipped + quarantined + omitted` (`DataEngineModels.swift:307`) terpenuhi: 5,000+12+0+84,202 = 89,214. Saya menerima koreksi ini dan mencatatnya sebagai kesalahan reviewer r1, bukan kesalahan desain.

**Sudah fixed dan terverifikasi:** F-01 (angka + “loaded/not loaded”), F-02 (sample count 500/3,412; top values hanya `status`, bukan `total`), F-03 (empty string hanya `note` string; `discount` NULL/`<invalid>`), F-04 (raise budget dihapus), F-05 (`missingValueRate`/`basis` dihapus; null-rate jadi quality note profile), F-06 (emptyFile, 0-row dataset dikeluarkan), F-07 (filter/sort konsisten), F-10 (badge kategori), F-11 (quote inherit/effective), F-12 (quality note sampled), F-13 (ukuran frame/sheet; body scroll), F-15 (session-only), F-16 (kolom terpilih + “Profile this column”), F-17 (frame quarantine/no-valid/empty/loading), F-18–F-20, F-22–F-27.

**Masih partial/major:** F-08 (angka 8/12 benar, tetapi “8 visible / scroll 4 more” tidak sesuai lebar fisik 538/718), F-14 (copy pin benar, tetapi tombol `Unpin…` masih aktif untuk dataset yang sedang ditampilkan), F-09 (mock D6 conditional/future — perlu dicatat di FROZEN), F-21 (kontrak a11y sudah ada; bukti native tetap `[UI]`).

---

## 2. Status F-01..F-27

| ID | Status | Bukti singkat | Catatan |
|---|---|---|---|
| **F-01** | **fixed** | `wireframes.html:799` read 89,214; `:803` not loaded 84,202; `:807` invariant; `:854` W2 strip; `:965` W3b; `:1096` W3e; `:1217` sidebar; `:2071` W8; `CSVImport.swift:196–223`, `:314`; `DataEngineModels.swift:307` | Angka 5,000/12/84,202 diterima; koreksi r1 reviewer dicatat. |
| **F-02** | **fixed** | `wireframes.html:1393` missing 500 (sample); `:1383` distinct 3,412 (sample); `:1403–1416` top values `status` 7.120+1.240+980+520+140 = 10.000; `:1710`; `:1766` full exact 12,406; `DataProfiler.swift:64–74`, `:234–246`, `:273–280`; `state-inventory.md:172–174` | Tidak ada count sample >10.000; top values tidak lagi untuk `total` (distinct >20 → nil). |
| **F-03** | **fixed** | `wireframes.html:846` `note` `""`; `:1293` `note` `""`; `:1656–1666` W5 detail; `PreviewPageGenerator.swift:96–101`; `state-inventory.md:198` | `discount` decimal kini NULL/`<invalid>`, bukan empty string. |
| **F-04** | **fixed** | `wireframes.html:2136` “Evict a dataset…”; `:2141` “Budget is fixed for this session”; `prototype-hooks.md:379` | “raise the budget” hilang. |
| **F-05** | **fixed** | `wireframes.html:1802–1813` 2 kategori, tanpa `basis:`/`missingValueRate`; `:1929` null-rate sebagai quality note; `prototype-hooks.md:273` | Hanya severity/code/message/column. |
| **F-06** | **fixed** | `wireframes.html:1551–1557` emptyFile; `:1150` header-only ditolak; `review-checklist.md:189`, `:258` 0-row dikeluarkan | Residual minor: `state-inventory.md:12` masih menyebut `rowCount == 0` (R2-08). |
| **F-07** | **fixed** | `wireframes.html:1263` filter+sort; baris semua `paid`; total 999.99→0.00; `:1493` W4b; filtered count 178.942 | Mock konsisten. |
| **F-08** | **partial** | `wireframes.html:1255` “Columns 8/12”, `:1264` “scroll 4 more”, `:1356` “8 of 12 visible”; W4b `:1487`, `:1493`, `:1508`; CSS `:304` min-width 820 | Angka sudah 8/12, tetapi 8 kolom tidak muat di 538 (hanya 5 kolom data penuh) atau 718 (7 penuh); “scroll for 4 more” salah karena 4 kolom hidden tidak ada di DOM. Lihat R2-01. |
| **F-09** | **partial (conditional)** | `wireframes.html:2033–2040` mock “Export anyway” berlabel “Mock only — not a P2 state”; `review-checklist.md:32` D6 conditional; `prototype-hooks.md` export rules | Tidak ada `.error` di engine; mock hanya berguna sebagai future contract. Perlu dicatat di FROZEN. |
| **F-10** | **fixed** | `wireframes.html:1365` `⚠ 2 warnings`; `:1799–1813` `⚠ 2 categories`, 945 issues/2 codes, first 100 retained; `state-inventory.md:98` | Badge = kategori, bukan item; istilah “warnings” vs “categories” masih minor (R2-05). |
| **F-11** | **fixed** | `wireframes.html:1886–1894` quote effective/inherit; `prototype-hooks.md:291`, `:334`; `DataEngine.swift:660–662` | Tidak ada “fixed”; N-22 konsisten. |
| **F-12** | **fixed** | `wireframes.html:1929` quality note 5.0% (quick sample 10,000/248,310 — not a diagnostic); `state-inventory.md:195–196` | Basis sampled eksplisit; bukan diagnostic. |
| **F-13** | **fixed (dengan koreksi bukti minor)** | Terukur: W4 1100×700, W4b 1280×820, grid 538/718, import sheet 920×668, export sheet 720×660; body 560/551; `wireframes.html:148`, `:383–384`; `flow.md:61`; `W10 §10.6` | Sheet muat di 700; body scroll internal. Response §3 salah menyebut overwrite/source 403/401 (terukur 291/290) — R2-07. |
| **F-14** | **partial** | `wireframes.html:2151` copy “Switching datasets pins the new dataset first … unpin only after another dataset is active”; `:2152` tombol `Unpin…` masih aktif; `flow.md:218–221`; `prototype-hooks.md:349` | Copy benar, tetapi aksi `Unpin…` pada dataset aktif masih melanggar “always pinned”. Lihat R2-03. |
| **F-15** | **fixed** | `wireframes.html:1189`/`:1452` “Session only · not saved”; `:1232` “datasets are session-only”; `:2191` source unchanged hanya di W9 | Tidak ada “Saved”/“source unchanged” di header grid. |
| **F-16** | **fixed** | `wireframes.html:1244` “Profile this column”; `:1275` `status` `col-selected`; W4b `:1481`, `:1496`; `directions.md:162–166` | Sinkronisasi kolom terlihat. |
| **F-17** | **fixed** | `wireframes.html:1083–1116` quarantine; `:1131–1165` noValid/empty/loading; `:1551` emptyFile; `state-inventory.md:75–79` | P0 quarantine/empty/loading tersedia. Minor: `Rows read 15` di noValid adalah angka turunan, bukan field error. |
| **F-18** | **fixed** | `wireframes.html:2089` hanya `Reload` + `Re-import…`; tidak ada “Reload now” | — |
| **F-19** | **fixed** | `wireframes.html:1948` “after the engine reports…”; `:2203–2204` pesan error aktual + saran permission/disk | — |
| **F-20** | **fixed** | `wireframes.html:1971` `⚠ Replace file`; `:2040` `⚠ Export anyway` | Ikon ada; D9 konsisten. |
| **F-21** | **partial** | 10 sheet `role="dialog"` + `aria-modal` + `aria-labelledby` valid (`:591`, `:755`, `:909`, `:952`, `:1010`, `:1051`, `:1083`, `:1855`, `:1945`, `:1978`); grid `role="grid"` + `aria-rowcount/colcount` (`:1267`, `:1495`); W10 `:2313–2315` | Bukti native tetap `[UI]`; W4b rows tanpa `aria-rowindex`; row selection memakai `aria-current`, bukan `aria-selected` (R2-06). |
| **F-22** | **fixed** | 24 `data-ex-id`, 0 duplikat (W1/W2/W4/W4b/W7/W8); `prototype-hooks.md §2.1` | Mapping dokumentasi belum memuat semua ID baru, tetapi traceability ada. |
| **F-23** | **fixed** | `wireframes.html:967` “Issues 12 · showing 4”; `:1060–1065` attempted/succeeded dihapus | Minor: 12 skipped + 1 conversion issue bisa berarti ≥13 issues (R2-10). |
| **F-24** | **fixed** | `wireframes.html:1866` `chip` netral “new file by default”; `:1898` `chip` netral “round-trip” | — |
| **F-25** | **fixed** | `wireframes.html:1399` `2026-01-01 … 2026-11-30`; `:1422` caption 10/100; `:620–622` input “Other”; duplicate preview header dihapus | — |
| **F-26** | **fixed** | `directions.md:21`, `:48` 538/718; W10 `:2325–2337`; `token-mapping.md:77`; print `var(--ds-surface)` (`:534`) | — |
| **F-27** | **fixed** | `README.md:3` Revision 1; `review-checklist.md:1–4`, `:213–260`; sign-off r1 FAIL; r2 pending | Status sesuai; bukan FROZEN. |

---

## 3. Temuan baru / residual

### 3.1 Major

| ID | Severity | Lokasi | Bukti | Expected vs actual | Saran |
|---|---|---|---|---|---|
| **R2-01** | **major** | `wireframes.html:1255` (Columns 8/12), `:1264` (scroll 4 more), `:1356` (8 of 12 visible), `:1487`/`:1493`/`:1508` (W4b), CSS `:304` (`min-width: 820px`) | Diukur: W4 grid client 538, table 820; hanya 5 kolom data yang benar-benar penuh (order_id, customer_id, total, status, discount); `items` mulai di x=529,8 dan terpotong. W4b client 718; 7 kolom penuh sampai `order_date` (x=714,3), `note` terpotong. “Scroll → for 4 more columns” salah: 4 kolom hidden tidak ada di DOM tabel, jadi scroll tidak akan memunculkannya; scroll hanya menampilkan sisa 3/1 dari 8 kolom terpilih. W4b caption `:1536` (“8/12 karena 4 disembunyikan, bukan karena lebar”) juga tidak benar karena lebar 820 > 718. | **Expected:** salah satu dari (a) 8 kolom benar-benar muat (kurangi lebar kolom/hide 4 lagi), atau (b) copy jujur: “8 dari 12 dipilih; 5/7 muat penuh; scroll untuk sisanya; 4 kolom hidden lewat popover”. **Actual:** “8 of 12 visible” + “scroll for 4 more” + caption “bukan karena lebar”. | Perbaiki copy dan/atau lebar kolom; tambahkan pengukuran “kolom penuh yang terlihat” ke W10 §10.6. Ini membuat F-08 belum fixed penuh. |
| **R2-02** | **major** | `wireframes.html:1583–1586` (W5 “Loading next page”, `.progress` 62%); `state-inventory.md:95` (“progress tipis/intermediate”); `DataEngine.preview` tidak punya progress (`DataEngine.swift:424–427`) | W5 menampilkan progress bar determinate **62%** untuk query preview. Engine `preview(handle:query:)` mengembalikan `PreviewPage` dan tidak menerima callback progress; tidak ada `PreviewProgress`. State-inventory sendiri menulis “intermediate”. | **Expected:** indikator indeterminate (spinner/bar tanpa persentase) + “Stop waiting”; **Actual:** 62% determinate, seolah ada progres terukur. | Ganti dengan indeterminate; jika ingin progress, tambahkan kontrak baru (needs contract) dan jangan tampilkan angka. Ini isu kejujuran state, bukan kosmetik. |
| **R2-03** | **major** | `wireframes.html:2151–2152` (W8 pinned); `flow.md:218–221`; `prototype-hooks.md:349`; DEC-BRIEF-9 | Copy sudah benar: “unpin only after another dataset is active”. Tetapi banner yang sama masih menampilkan tombol **`Unpin…` yang aktif** tanpa membedakan dataset aktif vs tidak. Untuk `orders.csv` yang sedang ditampilkan (W4), klik itu membuat dataset aktif tidak pinned dan bisa di-evict, melanggar aturan “dataset yang ditampilkan selalu di-pin”. | **Expected:** `Unpin…` disabled saat dataset aktif, atau aksi diganti “Switch dataset first…”; hanya dataset lama yang boleh di-unpin setelah dataset baru aktif. **Actual:** tombol aktif tanpa guard. | Disable/relabel tombol; tambahkan state `isActive` ke kontrak aksi pin. F-14 belum fixed penuh. |

### 3.2 Minor

| ID | Severity | Lokasi | Bukti | Expected vs actual | Saran |
|---|---|---|---|---|---|
| **R2-04** | minor | `wireframes.html:679` (“Empty unquoted field = empty string (string columns only)”) | `emptyStringPolicy` berlaku untuk semua kolom; hanya kolom string yang dapat **menyimpan** empty string; pada decimal, blank kemudian gagal konversi (null/`invalid`). Label saat ini bisa dibaca sebagai “policy hanya untuk kolom string”. | “Empty unquoted field is kept as empty string; numeric columns then fail conversion (null/invalid)” atau “result only representable in string columns”. | Perjelas copy; jangan mengubah policy. |
| **R2-05** | minor | `wireframes.html:1365` (`⚠ 2 warnings`), `:1799` (`⚠ 2 categories`), `:1813` (badge counts categories), W10 `:2315` | Satu badge menyebut “warnings”, yang lain “categories”; W6 menjelaskan badge = kategori. Pengguna bisa mengira 2 issue, padahal 945 issue/2 kategori. | Gunakan “2 categories” konsisten, atau “2 categories (945 issues)”. | Samakan copy. |
| **R2-06** | minor | `wireframes.html:1499` (W4b rows tanpa `aria-rowindex`), `:1289`/`:1356` (`aria-current` untuk row selection), W10 `:2314` | W10 menetapkan `aria-rowindex` mengikuti posisi tampilan; W4 rows punya `aria-rowindex` 1–10, W4b tidak. Row selection memakai `aria-current`, bukan `aria-selected`/`.isSelected` yang lazim untuk grid. | Tambahkan rowindex W4b; gunakan `aria-selected`/`.isSelected` untuk seleksi baris, `aria-current` untuk item aktif (mis. source). | Perbaiki kontrak; bukti native tetap `[UI]`. F-21 partial. |
| **R2-07** | minor | `design-review-round1-response.md:64` (“Overwrite / source protection 720 × ≈403 / 401”) vs pengukuran | Terukur `.sheet` overwrite 720×290,9 dan source protection 720×289,8 (body 183/182), bukan 403/401. Tidak memengaruhi fit karena keduanya <400. | Perbaiki angka bukti; jangan mencampur tinggi sheet dengan tinggi body. | Perbaiki response table; bukan blocker. |
| **R2-08** | minor | `state-inventory.md:12` | Definisi `empty` masih memakai `rowCount == 0`, padahal 0-row dataset sudah dikeluarkan dari P2 dan import header-only = `emptyFile`. | Hapus `rowCount == 0` atau tandai “tidak reachable di P2; hanya P3”. | Bersihkan definisi agar tidak memicu state palsu. |
| **R2-09** | minor | `README.md:35` vs `wireframes.html:799–803`/copy deck | README menyebut istilah engine “Rows read / imported / skipped / quarantined / omitted”; UI memakai “loaded / not loaded”. Pemetaan istilah tidak dijelaskan. | Tambahkan pemetaan: `rowsImported` = “loaded”, `rowsOmitted` = “not loaded”; atau pakai istilah engine. | Perjelas di README/copy deck. |
| **R2-10** | minor | `wireframes.html:967` (“Issues 12 · showing 4”), `:965` (`Skipped 12`), `:987` (conversionFailed) | Engine menambah satu issue per baris skipped/quarantined **dan** satu issue per kolom conversionFailed (`CSVImport.swift:283–290`). Dengan 12 skipped + 1 conversion, `issues.count` minimal 13, bukan 12. Jika “Issues 12” berarti 12 baris, daftar yang menampilkan conversionFailed mencampur dua satuan. | “12 row issues + 1 conversion issue · showing 4” atau samakan definisi. | Perbaiki label/count. |
| **R2-11** | minor | `wireframes.html:1499–1506`, `:1519–1525` (W4b) | W4b hanya menggambar 6 baris dan 3 top values, tanpa caption “6 of 100”/“3 of 5”; W4 menggambar 10 dan caption 10/100. | Tambahkan caption yang sama, atau nyatakan W4b adalah cuplikan. | Konsistenkan reviewability. |
| **R2-12** | minor | Frame W4b 1280; `.wrap max-width: 1340`; `wireframes.html` caption `:1536` | Pada viewport 1280, `.frame-wrap` client 1232 vs frame 1280 → scroll horizontal 48 px; halaman tidak overflow. Caption sudah menyebut <1328 scroll. Owner perlu browser >1328 untuk melihat frame 1280 utuh. | Catat batas ini di instruksi review; atau kurangi padding review doc. | Reviewability, bukan desain produk. |

---

## 4. Verifikasi ukuran, HTML, dan a11y

### 4.1 Ukuran (Chromium headless, border-box)

| Elemen | Terukur | Klaim revisi | Status |
|---|---|---|---|
| Frame W4 | **1100 × 700** | 1100×700 | Cocok |
| Frame W4b | **1280 × 820** | 1280×820 | Cocok |
| Grid W4 / W4b | **538 / 718** | 538 / 718 | Cocok |
| Sidebar / inspector | 240 / 320 | 240 / 320 | Cocok |
| Import sheet | **920 × 668** (body 560; konten 930/831) | 920×668; body scroll | Cocok |
| Export sheet | **720 × 660** (body 551; konten 678) | 720×660; body scroll | Cocok |
| Overwrite / source protection | **720 × 290,9 / 289,8** | response: 720×≈403/401 | **Tidak cocok**; tidak memengaruhi fit (R2-07) |
| Halaman | 1280 → scrollWidth 1280; 1100 → 1100 | tidak ada page horizontal scroll | Cocok |
| Frame 1280 di viewport 1280 | frame-wrap 1232 vs 1280 | caption <1328 scroll | Cocok dengan catatan (R2-12) |

**Catatan:** pada 1100 viewport, frame W4 (1100) juga berada di frame-wrap 1052 sehingga perlu scroll horizontal 48 px untuk melihat seluruh frame; ini chrome dokumen review, bukan UI produk. Tidak ada overflow halaman.

### 4.2 HTML & warna

- **0 tag mismatch**, **46 ID unik / 0 duplikat**, semua anchor TOC `w1`–`w4b`–`w10` valid.
- **0 hex/rgba di body**; warna dari `var(--ds-*)`. `#fff` print diganti `var(--ds-surface)` (`wireframes.html:534`). Token root tetap nilai FROZEN.
- Kontras yang dipakai tetap lolos AA; `col-selected` memakai `accent-text` di `accent-muted` (4,96/5,00), badge warning 5,64/7,64, error 5,09/6,04, success 5,98/7,61, putih di `accent-control` 5,59/5,13. N-15 tidak dipakai.
- **Data-ex-id:** 24, unik. **ARIA:** 10 sheet `role="dialog"` + `aria-modal` + `aria-labelledby` valid; grid `role="grid"` + `aria-rowcount/colcount`; W4 rows `aria-rowindex`.

### 4.3 A11y — terbukti vs menunggu `[UI]`

**Terbukti dari artefak:** struktur role/aria sheet dan grid, label tidak hanya warna (kecuali istilah badge R2-05), kontras, focus ring, target 24×24 sebagai rencana, keyboard flow W10, `Esc`/`⌘↩`, session-only disclosure.

**Menunggu `[UI]`:** urutan fokus nyata, focus trap sheet, VoiceOver untuk grid/sheet/progress, target size aktual, dynamic type, Reduce Motion, native SwiftUI Table/Sheet semantics, W4b `aria-rowindex` (R2-06), row selection `aria-selected` vs `aria-current`.

---

## 5. Jawaban 6 pertanyaan desainer

1. **F-01 — ya, saya menerima `rowsImported 5,000` / `rowsOmitted 84,202`.** Engine menerapkan malformed/quarantine lebih dulu (`CSVImport.swift:196–215`), lalu hanya menambah `rowsOmitted` untuk baris well-formed saat `sourceRows.count >= previewLimit` (`:221–223`); `rowsImported` = `sourceRows.count` (`:314`). Baris malformed tidak memakan slot preview. Jadi 12 malformed + 5,000 well-formed = 5,000 imported, 84,202 omitted, 89,214 read. Angka r1 saya (4,988/84,214) salah; koreksi ini diterima dan dicatat.
2. **F-09 — mock conditional memadai, tetapi hanya sebagai future contract.** Label “Mock only — not a P2 state” jujur dan tidak mengklaim `.error` nyata. Agar aman: FROZEN harus mencatat **D6 = conditional/future, bukan acceptance criterion P2**, dan `[UI]` tidak boleh mengimplementasikan “Export anyway” sampai ada sumber `.error`. Jika FROZEN tetap mencantumkan D6 sebagai perilaku P2, mock ini harus dihapus/ditandai “not applicable”. Jadi statusnya **partial/conditional, bukan blocker**.
3. **F-13 — 720×660 + body scroll dapat diterima.** 660 < 700 (margin 40 px), footer fixed, body 551 vs konten 678; import 668 < 700. Tidak perlu dua kolom atau sheet lebih pendek. Syarat `[UI]`: scroll body dapat dijangkau keyboard/VoiceOver, scrollbar terlihat, fokus tidak terperangkap di area scroll, dan tombol primer selalu terlihat.
4. **F-17 — frame W3 sudah cukup untuk P0.** Quarantine (`W3e`), noValid/emptyFile/reading (`W3f`), serta W5 emptyFile/no-match/loading/evicted menutup state P0. Catatan: `noValidRows` menampilkan “Rows read 15” yang merupakan angka turunan (error hanya membawa skipped/quarantined), dan dialog “Discard preview?” untuk cancel import masih hanya di `state-inventory.md`, belum frame. Tidak blocking.
5. **F-21 — native SwiftUI sheet/table dapat diterima sebagai ganti role HTML.** Wireframe role/aria adalah ilustrasi; produksi memakai native sheet/Table adalah default yang benar. Namun kontrak harus menyebut: seleksi baris memakai `.isSelected`/`aria-selected` (bukan hanya `aria-current`), W4b memakai rowindex setara, dan bukti VoiceOver/focus tetap `[UI]`. Jadi **kontrak memadai untuk FROZEN, status bukti tetap partial sampai `[UI]`**; tidak perlu custom overlay hanya demi role HTML.
6. **F-27 — status “Revision 1 — r1 FAIL; D1–D12 decided; FROZEN pending r2” akurat.** Tidak ada D1–D12 yang perlu diputuskan ulang. Owner masih perlu: (a) menyetujui koreksi copy (5,000 loaded/84,202 not loaded; 2 categories; D6 conditional), (b) visual sign-off 1280×820 + 1100×700, (c) sign-off a11y berbasis bukti `[UI]`. FROZEN belum boleh ditulis.

---

## 6. DoD FROZEN

| Butir | Status | Bukti |
|---|---|---|
| D1–D12 diputuskan | **Selesai** | `FROZEN.md`; D6 conditional dicatat di response/checklist. |
| Copy deck disetujui + koreksi | **Selesai, perlu acknowledgment owner** | `review-checklist.md:151`; koreksi F-01/F-02/F-03/F-05/F-12. |
| Prioritas state §5 | **Selesai** | 0-row dikeluarkan; P0/P1 dipetakan. |
| Needs contract §6 | **Selesai dengan catatan D6** | N6 closed; D6 future/conditional; tidak ada fitur P2 palsu. |
| REM-4 | **Selesai** (`6bbdc59`, 204/204) | `review-checklist.md:259`. |
| Review UX/visual r2 (C6) | **Selesai — PASS-WITH-CAVEATS** | Laporan ini. |
| A11y sign-off | **Menunggu `[UI]`** | A1–A12 belum dicentang; kontrak W10 sudah ada. |
| Owner visual sign-off 1280×820 + 1100×700 | **Belum** | `review-checklist.md:261`; frame W4b sudah ada, tetapi owner belum menandatangani. |
| Entri FROZEN final | **Belum** | `FROZEN.md:77–82`. |

**Kesimpulan:** FROZEN belum dapat ditutup. `[UI]` TASK-P2-005 tetap **BLOCKED**; review r2 tidak membuka `[UI]`.

---

## 7. Sisa syarat sebelum FROZEN vs boleh saat `[UI]`

### 7.1 Harus ditutup sebelum FROZEN

1. **R2-01/F-08** — perbaiki klaim 8/12 + “scroll 4 more” sesuai lebar fisik, atau ubah lebar/hide kolom; sertakan angka “kolom penuh yang terlihat” (538: 5; 718: 7). Ini major.
2. **R2-02** — ganti progress 62% di W5 dengan indeterminate (atau tambah kontrak progress preview).
3. **R2-03/F-14** — disable/relabel `Unpin…` saat dataset aktif; pastikan hanya dataset lama yang bisa di-unpin.
4. **F-09** — catat D6 sebagai conditional/future di FROZEN, atau hapus mock dari scope P2.
5. **F-21** — catat row selection `aria-selected`/`.isSelected` dan rowindex W4b di kontrak; status bukti tetap `[UI]`.
6. **R2-04/R2-05/R2-07–R2-12** — minor yang mudah; minimal R2-04 (copy empty policy), R2-05 (badge), R2-10 (issue count), R2-08 (state-inventory).
7. **Owner visual sign-off** 1280×820 + 1100×700 setelah butir 1–3 diperbaiki.
8. **Entri FROZEN** final (tanggal + daftar layar + D6 conditional + catatan a11y pending).

### 7.2 Boleh saat `[UI]` / P4

- Bukti fokus, VoiceOver, target 24×24, Reduce Motion, dynamic type, native sheet/Table semantics (A1–A12).
- W4b `aria-rowindex`/row selection implementation; sheet body scroll usability.
- Review pada browser >1328 untuk frame 1280 (R2-12).
- W4b caption 6/100 + 3/5 (R2-11), README terminology (R2-09), response measurement correction (R2-07).

---

## 8. Tiga hal terpenting

1. **F-08 masih partial dan itu major.** Angka 8/12 sudah benar sebagai *jumlah kolom terpilih*, tetapi pada 538 px hanya 5 kolom data yang muat penuh dan pada 718 px hanya 7; “Scroll → for 4 more columns” salah karena 4 kolom hidden tidak ada di tabel, dan caption W4b “bukan karena lebar” bertentangan dengan `min-width: 820px`. Ini menyangkut kejujuran §3.5 dan harus diperbaiki sebelum FROZEN.
2. **F-14 belum aman sepenuhnya.** Copy “unpin only after another dataset is active” sudah benar, tetapi tombol `Unpin…` untuk `orders.csv` yang sedang ditampilkan masih aktif; klik itu melanggar aturan “dataset yang ditampilkan selalu di-pin” dan membuka jalan eviction. Perlu guard `isActive`.
3. **Satu fake progress baru: W5 memakai bar 62% untuk query preview.** `DataEngine.preview` tidak punya progress API; state-inventory sendiri menyebut “intermediate”. Ganti dengan indeterminate. Selebihnya, F-01..F-06 sudah fixed dan koreksi angka F-01 dari desainer **diterima** — kesalahan ada di review r1 saya, bukan di revisi.

**Catatan penutup:** D1–D12 tidak perlu diputuskan ulang. Tidak ada blocking baru; verdict PASS-WITH-CAVEATS karena F-08/F-14 major dan W5 progress major, sementara F-09/F-21 tetap conditional/partial. FROZEN tetap milik owner dan belum boleh ditulis; `[UI]` tetap BLOCKED.
