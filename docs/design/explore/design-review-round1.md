# Review UX/Visual Independen — Explore (P2), Ronde 1

> **Reviewer:** sesi/agent berbeda (`p2-design-reviewer`) — C6 `docs/EXECUTION_PROTOCOL.md` §4a.
> **Tanggal:** 2026-12-01 (Asia/Jakarta). **Basis kontrak:** engine P2 `p2-engine-gate` (`Sources/DataEngine/*.swift`, read-only), Spek §3.1–§3.8/§4.2/§4.3/§4.8/§5.3/§7.1, Design Foundation FROZEN (`tokens.md`, `shell.html`).
> **Cakupan:** seluruh `docs/design/explore/` (`README.md`, `flow.md`, `wireframes.html`, `directions.md`, `state-inventory.md`, `token-mapping.md`, `prototype-hooks.md`, `review-checklist.md`).
> **Bukan FROZEN.** Laporan ini adalah input untuk owner. Tidak ada file lain yang diubah; tidak ada commit; tidak ada `swift build`/`swift test`.

## VERDICT: FAIL

**Alasan verdict (bukan karena D1–D12 belum disetujui — D1–D12 justru sudah diratifikasi):** ada **enam temuan blocking** yang merupakan kontradiksi kontrak engine dan/atau fitur yang dirender seolah ada padahal masih *needs contract*. Verdict FAIL di sini berarti **desain belum layak FROZEN**, bukan penolakan arah A/D1–D12. Setelah temuan blocking ditutup, review dapat diulang; major/minor tetap harus dicatat.

**Metode bukti:** membaca semua artefak; membaca kontrak engine (tanpa menjalankan build/test); menghitung ulang kontras WCAG 2.1; mem-parse HTML; mengukur ukuran frame/sheet dan overflow dengan Chromium headless (Google Chrome) memuat `file://.../wireframes.html` pada viewport 1280×820 (ukuran frame/sheet dipatok CSS, jadi tidak berubah oleh viewport). Angka ukur di bawah adalah hasil mesin review, bukan klaim penulis.

---

## 1. Ringkasan eksekutif

**Yang sudah baik (dipertahankan):**

- Arah A (table-first, profile di inspector) konsisten dengan §3.1 dan `shell.html`; D1/D2/D8/D10/D11/D12 tercermin.
- Copy produk berbahasa Inggris dan memakai istilah engine (`sampled`, `invalid`, `preview-only`, `pinned`, `evicted`) — D12 terpenuhi di permukaan produk.
- Null / empty / invalid dibedakan dengan **teks + ikon + bentuk**, bukan warna saja (konsepnya benar; lihat F-03 untuk contoh kolom yang salah).
- Source protection, overwrite dua langkah, “estimate, not a guarantee”, “byte hanya setelah artifact”, dan penolakan relink/histogram/confidence **tidak** dirender sebagai fitur palsu (kecuali kebocoran needs-contract di F-04/F-05). Klaim “source unchanged” di hasil export (W9) benar; versi di header grid W4 dibahas di F-15.
- Light/dark memakai `var(--ds-*)`; tidak ada warna hard-code baru di permukaan produk. Kontras pasangan yang dipakai lolos AA (hitung ulang: `text-secondary` 6.35/6.39 di surface, 5.43/4.87 di `accent-muted`; `accent-text` 5.80/6.56, 4.96/5.00 di `accent-muted`; `success-text` 5.98/7.61 di tint 12%; `warning-text` 5.64/7.64; `error-text` 5.09/6.04; putih di `accent-control` 5.59/5.13).
- N-15 **tidak dipakai** di Explore; tidak ada chip `idle` di baris terpilih.
- HTML valid: 0 tag mismatch, 11 ID unik (tidak ada duplikat), navigasi W1–W10 menuju target yang ada.
- W4 pada 1100: grid 538 px dengan horizontal scroll internal (tabel 820 px), bukan scroll halaman; status bar tidak terpotong.

**Yang menjatuhkan verdict:** angka profile sampled yang **tidak mungkin** dihasilkan engine (F-02); laporan import melanggar invariant engine (F-01); “empty string” pada kolom decimal yang **tidak mungkin** (F-03); “raise the budget in settings” yang tidak ada kontraknya (F-04); diagnostic `missingValueRate` + `basis` yang tidak ada di `RuntimeDiagnostic` (F-05); state “0-row dataset” yang tidak dapat dicapai lewat import P2 (F-06).

---

## 2. Tabel temuan

### 2.1 Blocking — harus ditutup sebelum FROZEN

| ID | Severity | Lokasi | Bukti | Expected vs actual | Saran |
|---|---|---|---|---|---|
| **F-01** | blocking | `wireframes.html:782` (Rows read 5,000), `:836` (Read 5,000), `:947`, `:745` (partial 5,000 of 89,214), `:1114`, `:1856` (`84,214 rows were not read`); `prototype-hooks.md:454`; `flow.md:181`; `review-checklist.md:149`; `state-inventory.md:153` | Engine: `rowsRead` = **semua** baris data yang dipindai, termasuk yang di-omit; invariant `rowsRead == rowsImported + rowsSkipped + rowsQuarantined + rowsOmitted` (`DataEngineModels.swift:307`), test limit preview: 5 baris + limit 2 → `rowsRead == 5`, `rowsImported == 2`, `rowsOmitted == 3` (`Tests/DataEngineTests/ImportContractTests.swift:457–460`). Untuk 89.214 baris + limit 5.000: `rowsRead 89,214`, `imported 4,988`, `skipped 12`, `omitted 84,214` (89.214 = 4.988+12+0+84.214). | **Expected:** “Rows read **89,214**”, partial “**4,988 of 89,214** rows loaded / 84,214 omitted by the 5,000-row preview limit”. **Actual:** “Rows read 5,000”, “5,000 of 89,214 rows loaded”, “84,214 rows were not read” (padahal baris itu justru dibaca untuk dihitung omitted). Ini melanggar invariant yang ditulis sendiri di `wireframes.html:871`. | Perbaiki semua copy + test hook `EX-IMP-REPORT`; bedakan “read/scanned”, “imported/loaded”, “omitted”. Tambahkan test invariant di hook. Jangan meminta implementasi menampilkan `rowsRead` 5.000. |
| **F-02** | blocking | `wireframes.html:1296` (`missing 12,406 (5.0%)`), `:1309` (`Distinct 18,204`), `:1325` + `:1316–1324` (Top 5 values `total`), `:1510`, `:1566`; `README.md:73`; `state-inventory.md:174–179` | Engine quick profile 248.310 baris memakai sample 10.000 (`ProfilingConfiguration.quickSampleSize=10_000`, `DataProfiler.swift:64–74`). `distinctCount` = `seen.count` pada sample (`DataProfiler.swift:248–283`) → **≤ 10.000**; `missingCount` dihitung hanya pada `sampleIndices` (`DataProfiler.swift:234–246`) → **≤ 10.000**; `topDistribution` numerik hanya diisi bila `seen.count <= 20` (`DataProfiler.swift:273–280`), sehingga untuk `total` dengan 18.204 distinct nilainya **nil**. | **Expected:** `~ sampled` berarti count sample (mis. missing ≈500 — 5% dari 10.000 — distinct ≤10.000) atau persentase saja; top values hanya untuk kolom yang kontraknya tersedia (string, atau numerik ≤20 distinct). **Actual:** 12.406 dan 18.204 adalah angka populasi penuh yang tidak dapat berasal dari sample 10.000 (engine tidak melakukan ekstrapolasi); “Top 5 values” untuk `total` tidak mungkin karena `topDistribution == nil`. Ini justru mode kegagalan “sample dianggap populasi” yang dilarang `flow.md:24`. | Tampilkan count sample atau persentase saja; jangan mengeskstrapolasi tanpa label “estimated” dan kontrak baru. Pindahkan contoh top values ke kolom string (`status`/`notes`) atau numerik low-cardinality. Turunkan klaim `README.md:73` (“top values — kontrak ada”) menjadi “top values untuk kolom yang `topDistribution != nil`”. |
| **F-03** | blocking | `wireframes.html:831` (sample grid `discount` `""`), `:1203` (W4 `discount` `""`), `:1456` (W5 cell detail “discount = empty string … type decimal”); `token-mapping.md:29`; `state-inventory.md:174` | `PreviewCell.emptyString` hanya diproduksi untuk `spec.type == .string` (`PreviewPageGenerator.swift:96–101`). Untuk kolom **decimal**, `""` gagal konversi: `.convertToNull` → frame `nil` dengan original `""` → `.invalid(original:"")`; `.keepOriginal` → kolom menjadi string (bukan decimal); `.rejectOperation` → error. Jadi “empty string pada kolom decimal” tidak ada di kontrak. | **Expected:** contoh `""` vs `NULL` memakai kolom **string** (mis. `notes`/`status`); kolom decimal menampilkan blank sebagai `invalid` (dengan original) atau `NULL` sesuai policy. **Actual:** `discount` (decimal) menampilkan `""` sebagai empty string, termasuk di kartu “empty vs null vs invalid” yang menjadi inti JTBD-2. | Pindahkan demonstrasi empty string ke kolom string; untuk `discount` tampilkan `⚠ <invalid>` atau `NULL` beserta policy. Perbarui `token-mapping.md`/copy deck agar tidak mengklaim empty string bisa muncul di kolom numerik. |
| **F-04** | blocking | `wireframes.html:1920` (“or raise the budget in settings”); bertentangan dengan `:1946` (note yang sama), `state-inventory.md:54`, `:223`, `prototype-hooks.md:367`, `:483`, `review-checklist.md:204` | `memoryBudgetBytes` hanya di-set saat init; tidak ada API raise/lower. `review-checklist.md:185` mendaftar “budget settings” sebagai needs contract; `state-inventory.md:54` melarang “Menjanjikan ‘raise budget’ tanpa setting”. Layar yang sama menulis “Budget is fixed for this session; evict a dataset to free memory” (`:1926`) — kontradiksi internal. | **Expected:** hanya “Evict dataset…” / “Memory details”; tidak ada janji setting. **Actual:** copy menyuruh pengguna membuka setting yang tidak ada; note di bawah kartu justru melarangnya. | Hapus frasa “or raise the budget in settings”. Jika owner ingin setting budget, itu DEC-BRIEF + kontrak baru, bukan copy di spike. |
| **F-05** | blocking | `wireframes.html:1604` (`basis: import report (exact)`), `:1612` (`missingValueRate · sampled 10,000 / 248,310`), `:1629` (“null-rate warnings”), `:1725` (export “5.0% null”); bertentangan dengan `:1640` note 5; `prototype-hooks.md:269–271`; `README.md:73` | `RuntimeDiagnostic` hanya `severity`, `code`, `message`, `column` (`RuntimeMetadata.swift:18–31`); tidak ada field `basis`/`evidence`. Diagnostic import dibuat hanya dari `report.issues` (`DataEngine.swift:855–864`); satu-satunya sumber lain adalah type change (`:555–559`, code `type_conversion_failed`), dan `ImportIssue.Kind` hanya `malformedRow`, `unterminatedQuote`, `emptyRow`, `conversionFailed` (`DataEngineModels.swift:242–247`) — **tidak ada `missingValueRate`** dan tidak ada quality rule §7.1. Note W6 sendiri menulis “Evidence, basis, dan suggested action belum ada → … tidak dirender”, tetapi kartu di atasnya merender basis dan rule fiktif. | **Expected:** tampilkan hanya severity/code/message/column; basis hanya bila datang dari `ImportReport`/`ProfileBasis` dan diberi label sumber; tidak ada `missingValueRate`. **Actual:** rule `missingValueRate` dengan basis sampled, dan `basis:` pada item malformed, seolah-olah field engine. | Hapus item `missingValueRate` atau ganti dengan “Null rate: 5.0% (dari profile, bukan diagnostic)” yang eksplisit non-engine. Hapus `basis:` dari item diagnostic, atau pindahkan ke ringkasan “Profile basis” terpisah. Jika quality rule diinginkan, naikkan sebagai DEC-BRIEF/kontrak §7.1 — bukan dirender diam-diam. |
| **F-06** | blocking | `wireframes.html:1361–1362` (“This dataset has 0 rows … A header-only file imports with 0 rows and 12 columns”); `flow.md:193`; `state-inventory.md:94`, `:131`, `:236`; `review-checklist.md:184` | Engine menolak file header-only: `guard !sourceRows.isEmpty else { if rowsRead == 0 { throw .emptyFile } … }` (`CSVImport.swift:249–257`). `ImportResult` tidak pernah berisi `rowCount == 0` untuk import P2. `PreviewPage.totalRows == 0` hanya terjadi setelah filter/search (state “no match”), bukan dataset 0 baris. | **Expected:** state “0-row dataset” tidak ada di P2; header-only = `ImportError.emptyFile`, bukan dataset 12 kolom. **Actual:** W5 menampilkan “Empty dataset — 0 rows” dan mengklaim header-only menghasilkan dataset; warning export 0 baris juga mustahil. | Hapus state 0-row dataset dari P0/P1 Explore, atau tandai eksplisit P3 (hasil transformasi) dan hapus klaim header-only. Ganti copy W5 dengan state `emptyFile` (gagal import) yang memang ada. |

### 2.2 Major — harus diperbaiki sebelum `[UI]`; sebagian perlu ditutup sebelum FROZEN

| ID | Severity | Lokasi | Bukti | Expected vs actual | Saran |
|---|---|---|---|---|---|
| **F-07** | major | `wireframes.html:1154` (filter `status = paid`), `:1156` (sort `total ↓`), `:1197/1209/1215` (baris refunded/pending/cancelled), `:1180–1240` (nilai total tidak menurun) | Di layar yang sama: filter aktif “status = paid”, tetapi grid memuat `refunded` (baris 3), `pending` (5, 9), `cancelled` (6); sort “total ↓” tetapi urutan 128.40, 87.00, 0.00, 210.75, … tidak menurun; row ID 1–10 berurutan seolah tanpa sort. | **Expected:** data mock konsisten dengan filter/sort yang aktif (atau chip filter/sort tidak aktif). **Actual:** golden path memperlihatkan filter/sort yang tidak bekerja; reviewer tidak bisa menilai state “preview-only” yang justru inti D8/§3.5. | Perbaiki data mock atau hapus chip filter/sort dari frame ini; sediakan satu frame yang benar-benar terfilter dan satu yang benar-benar tersortir. |
| **F-08** | major | `wireframes.html:1153` (`Columns 12 / 12`), `:1254` (`8 of 12 columns visible`), `:1162` (`Scroll → for 6 more columns`), `:1330` note 8 | Tiga angka berbeda: tombol “Columns 12/12” (12 terlihat), status “8 of 12”, hint “6 more” (berarti 6 terlihat). Tabel benar-benar hanya memuat 8 kolom data + `#`; popover W5 menunjukkan 8 checked. | **Expected:** satu angka konsisten, mis. “Columns 8 / 12” + “Scroll for 4 more”. **Actual:** 12/12, 8/12, dan 6 more sekaligus. | Tetapkan 8/12 (sesuai frame 538 px) dan perbaiki tombol/hint/status. |
| **F-09** | major | `review-checklist.md:92` (D6), `flow.md:238`, `wireframes.html:1648–1842` (W7 tidak punya langkah “Export anyway”) | D6: warning selalu; bila ada diagnostic `severity == .error`, minta konfirmasi “Export anyway”. Di engine **tidak ada** konstruksi `severity: .error`: dua tempat pembuatan `RuntimeDiagnostic` memakai `.warning` (`DataEngine.swift:555`, `:857`); tidak ditemukan `.error` di `Sources/DataEngine`. W7 hanya memperlihatkan warning dan overwrite; tidak ada mock “Export anyway”. | **Expected:** keputusan D6 tercermin di layar (mock) atau dinyatakan tidak berlaku karena engine tidak pernah menghasilkan `.error`. **Actual:** keputusan diratifikasi tetapi tidak dapat dipicu/diuji; tidak ada mock. | Putuskan: (a) hapus D6 sebagai perilaku P2 dan catat di FROZEN, atau (b) definisikan sumber `.error` (kontrak baru) + mock “Export anyway”. Jangan biarkan checklist menyatakan D6 selesai tanpa bukti. |
| **F-10** | major | `wireframes.html:1263` (badge Diagnostics `3`), `:1598–1612` (3 item agregat), `:949` (report `Issues retained 12 of 12`); `prototype-hooks.md:266` | `RuntimeDiagnostic` dibuat **satu per issue**, dibatasi `prefix(100)` (`DataEngine.swift:856`); `ImportReport.issues` dibatasi 1.000 (`CSVImport.swift:74–87`). Dengan 596 baris skipped, `metadata.diagnostics` berisi 100 item, bukan 3. Item “596 malformed rows skipped” adalah agregasi yang tidak dijelaskan; agregasi per `code` hanya menghasilkan 2 kategori (malformed, conversion), bukan 3 (ditambah `missingValueRate` yang fiktif). | **Expected:** definisi badge dan daftar: apakah `diagnostics.count` (100), jumlah kategori, atau “100+”; tampilkan item per issue atau ringkasan + daftar. **Actual:** “3” dan tiga item campuran tanpa aturan agregasi. | Definisikan kontrak tampilan diagnostic: ringkasan per code + daftar item (dengan cap dan `issuesTruncated`), serta arti badge. Perbaiki W4/W6. |
| **F-11** | major | `wireframes.html:1693` (“Quote: `"` (fixed in this engine version)”); `prototype-hooks.md:323–324`; `review-checklist.md:200` (N6), `:239` (N-22) | N-22: `CSVExportSettings.quoteCharacter` **opsional dan mewarisi** config import (`DataEngine.swift:660–662`; field di `DataEngineModels.swift:377–380`). Untuk dataset yang diimpor dengan quote `'`, quote efektif export adalah `'`, bukan `"`. Kalimat “fixed” bertentangan dengan note 1 di layar yang sama (“mewarisi config”) dan dengan N-22. | **Expected:** “Quote: `'` (inherited from import)” atau “Quote: `"` (from import)” sesuai dataset; tidak ada klaim fixed. **Actual:** “fixed in this engine version” + `"`; UI bisa menampilkan nilai efektif yang salah untuk import quote `'`. | Ganti copy menjadi “inherited from import” dan tampilkan nilai efektif dataset; tambahkan bukti N-22 (contoh quote `'`) di W7. Perbaiki `prototype-hooks.md:323` yang menyebut “tidak punya field quote” padahal field-nya ada. |
| **F-12** | major | `wireframes.html:1725` (“3 unresolved warnings: … 5.0% null”); `state-inventory.md:196` (aturan basis), `token-mapping.md:109–119` (label state) | Aturan yang ditulis sendiri: item null/rate berbasis sample **wajib** menyebut `sampled 10.000 / 248.310` dan tidak boleh menyembunyikan label. W7 menampilkan “5.0% null” tanpa label basis; W7 juga menyebut “exact counts” untuk rows/cols sehingga pembaca bisa menyimpulkan seluruh warning exact. | **Expected:** “5.0% null (sampled 10,000 / 248,310)” bila quick; “5.0% null (exact)” bila full. **Actual:** “5.0% null” tanpa basis. | Tambahkan label basis; jika full profile belum dijalankan, tandai sampled. |
| **F-13** | major | `wireframes.html:147–148` (frame 1100), `:370–385` (sheet 920/720), `:1658` (W7 export sheet); `flow.md:61` (Import 900×680, Export 720×620); `review-checklist.md:11` (review 1280×820), `:246` (export sheet 698); `FROZEN.md:79` (sign-off 1280×820 + 1100×700) | Diukur: frame W4 = **1100×702**; grid = 538 (dokumen mengklaim 540); import sheet = **920×691,8**; export sheet W7a = **720×700,3**. Pada window 1100×700, sheet export 700,3 px tidak muat tanpa margin/scroll; frame tidak pernah dirender pada 1280 (tidak ada string “1280” di wireframe; frame dipatok 1100). Klaim tinggi 698 di checklist tidak dapat diverifikasi dan bertentangan dengan `flow.md` 620. | **Expected:** ukuran yang benar + bukti 1100×700 dan 1280×820; sheet export punya max-height/scroll atau muat di 700. **Actual:** tiga angka berbeda (620/698/700,3), tidak ada frame 1280, sheet export berdiri sendiri tanpa window/scrim sehingga risiko overflow tidak terlihat. | Tetapkan ukuran final dan ukur ulang; beri `max-height`/scroll pada sheet atau kecilkan padding; tambahkan frame 1280×820 (atau nyatakan 1280 = 1100 + grid lebih lebar dengan angka terukur). Perbaiki `flow.md`/`review-checklist.md`. Ini juga menghambat butir DoD “owner visual review 1280×820”. |
| **F-14** | major | `wireframes.html:1935` (“Unpin it before evicting or switching datasets”); `flow.md:220–221`; `prototype-hooks.md:345–353`; `README.md:76`; `flow.md:139` | Aturan lifecycle: dataset yang ditampilkan **selalu** di-pin; pindah dataset = pin dataset baru **dulu**, baru unpin yang lama. Copy W8 menyuruh unpin **sebelum** switching, yang akan meninggalkan dataset yang masih ditampilkan dalam keadaan tidak pinned dan bisa di-evict. | **Expected:** “Unpin only after another dataset is shown; switching pins the new dataset first.” **Actual:** “Unpin it before evicting or switching datasets.” | Perbaiki copy; tambahkan urutan yang sama di W8/W4. Ini isu keselamatan lifecycle, bukan sekadar copy. |
| **F-15** | major | `wireframes.html:1086` (`Saved 12:04`), `:1148` (`source unchanged`); `README.md:23` (non-goal persistence), `:74` (M-07), `review-checklist.md:205` (N11) | “source unchanged” di header grid sebelum export: engine hanya membandingkan fingerprint source saat `reload`; tidak ada API yang menyatakan source resident “unchanged”. Bisa dibaca sebagai “file di disk tidak berubah”, padahal itu tidak diverifikasi. “Saved 12:04” di Explore: import config belum dipersist (M-07), reopen project bukan janji Explore; indikator Save bisa menyiratkan dataset/config akan kembali saat reopen. | **Expected:** “Source not modified by DataPrep” (fakta yang bisa dijamin) atau pindahkan “source unchanged” ke hasil export (W9 sudah benar); jelaskan “datasets are session-only; project reopen not part of P2” atau hapus indikator Save. **Actual:** dua klaim assurances yang tidak sepenuhnya didukung kontrak. | Ganti copy atau tambahkan disclosure eksplisit; jangan menampilkan “Saved” bila yang disimpan bukan state Explore. |
| **F-16** | major | `wireframes.html:1306` (`total — selected`), header grid `:1165–1177` (tidak ada kolom terpilih), `directions.md:162–166` (pinjaman “Profile this column”), `review-checklist.md:60` (D2) | D2 mencakup sinkronisasi seleksi kolom → profile dan aksi “Profile this column”. Di W4 profile menunjukkan `total — selected`, tetapi header kolom `total` tidak dibedakan; tidak ada menu/aksi “Profile this column”. Pengguna tidak bisa melihat dari mana seleksi berasal. | **Expected:** header kolom terpilih (atau fokus) terlihat, dan action “Profile this column” ada di menu header. **Actual:** sinkronisasi hanya di sisi inspector. | Tambahkan state kolom terpilih di grid + action header, atau nyatakan pinjaman D2 ini ditunda dan catat di FROZEN. |
| **F-17** | major | `wireframes.html` W3 (hanya fail + skip), `state-inventory.md:76–79` (quarantine), `:77` (noValidRows), `:74` (loading), `flow.md:156–176`; `README.md:44` (“low-fi semua layar/overlay + state error/limitasi”) | State P0/P1 yang dijelaskan tetapi tidak divisualkan: `quarantine` dengan `rowsQuarantined > 0` (W3 hanya 0), `noValidRows`, `emptyFile`, import cancel, dan “Reading file…” indeterminate. Copy untuk quarantine ada (`review-checklist.md:152`) tetapi tidak ada layar. | **Expected:** minimal satu frame quarantine + satu no-valid/empty-file, atau nyatakan wireframe tidak mencakup state itu dan letakkan di state-inventory sebagai kontrak. **Actual:** klaim “semua layar/overlay” tidak terpenuhi untuk state P0 quarantine. | Tambahkan frame quarantine/no-valid (bisa digabung) atau turunkan klaim cakupan. |

### 2.3 Minor — dicatat, boleh menyusul (sebelum `[UI]`/P4)

| ID | Severity | Lokasi | Bukti | Expected vs actual | Saran |
|---|---|---|---|---|---|
| **F-18** | minor | `wireframes.html:1873` | Banner evicted punya dua aksi: “Reload” dan “Reload now” (primary). | Satu aksi reload + satu aksi sekunder yang berbeda (mis. “Re-import…”). | Hapus duplikasi; pilih satu label. |
| **F-19** | minor | `wireframes.html:1746`; `:1987–1988` | Overwrite: “This step appears only after you confirm the destination exists” — pengguna tidak mengonfirmasi keberadaan; engine yang mendeteksi (`exportDestinationExists`). Export gagal: “folder is not writable or the disk is full” menyatakan sebab yang belum tentu benar. | “after the engine reports the destination exists”; tampilkan pesan error aktual + saran (permissions/disk). | Perbaiki copy. |
| **F-20** | minor | `wireframes.html:1769` (`btn danger` tanpa ikon); `FROZEN.md` D9; `review-checklist.md:113`; `wireframes.html:1834` note 4 | D9: outline `error-text` + tint 12% + **ikon**. Tombol “Replace file” memakai `btn danger` (warna/tint benar) tetapi tidak ada ikon. | Tambahkan ikon (mis. `trash`/`exclamationmark.triangle`) atau ubah D9. | Perbaiki salah satu; jangan biarkan keputusan dan artefak berbeda. |
| **F-21** | minor | `wireframes.html:1263` (badge Diagnostics hanya “3” berwarna), `:574`/`:1658`/`:1776` (`role="group"` pada sheet), `:1165` (tabel tanpa `role`), W10 `:2077–2095`; `prototype-hooks.md:374–398` | Badge “3” di tab Diagnostics membawa severity hanya lewat warna kuning (tidak ada ikon/teks “warnings”). Sheet memakai `role="group"` + `aria-label`, bukan `role="dialog"`/`aria-modal`/`aria-labelledby`. `role="grid"` hanya muncul sebagai teks di W10, bukan pada tabel W4. W10 tidak menetapkan semantik dialog/sheet, hanya keyboard. | Tambahkan `role="dialog"`/`aria-modal`/`aria-labelledby` (atau serahkan ke sheet native SwiftUI) ke kontrak; badge “⚠ 3 warnings” atau teks; perluas W10 untuk grid/row/column header + sheet. | Perbaiki kontrak a11y; ini tidak bisa dibuktikan dari wireframe non-interaktif, jadi catat sebagai “menunggu [UI]” setelah kontraknya lengkap. |
| **F-22** | minor | `prototype-hooks.md:9–19`, `:55–68` vs `wireframes.html` (0 string `EX-`) | ID scheme menyebut “stabil untuk annotation wireframe, accessibility identifier, dan UI test”, dan tabel memetakan W1–W9 ke `EX-*`; wireframe tidak memuat satu pun `EX-*`/`data-*`. Anotasi memakai angka 1–10. | Tambahkan `data-ex-id`/teks ID pada frame atau nyatakan ID hanya untuk SwiftUI. | Perbaiki reviewability; UI test tidak bisa mengaitkan anotasi ke ID. |
| **F-23** | minor | `wireframes.html:973` (“first 12 are shown”), `:949` (`12 of 12`), `:1046–1047` (Attempted/Succeeded); `prototype-hooks.md:415` | Hanya 4 issue yang terlihat, bukan 12. `ImportError.conversionRejected` hanya membawa `column`, `failed`, `examples` — bukan `attempted`/`succeeded`; angka itu bisa diturunkan dari row count preview tetapi tidak boleh diklaim sebagai field error. | “4 of 12 shown”; label “derived from preview counts” atau hapus attempted/succeeded. | Perbaiki copy; jangan menambah field imajiner. |
| **F-24** | minor | `wireframes.html:1669` (`new file by default` chip warn), `:1697` (`round-trip` chip warn) | Kuning/warning dipakai untuk fakta netral, bukan isu data; melemahkan makna warning yang justru dipakai untuk skipped/conversion/over-budget. | Chip netral untuk fakta; warning hanya untuk isu. | Ganti class chip. |
| **F-25** | minor | `wireframes.html:1302` (`2026-01-01 … 11-30`), `:1245` (`Rows 1–100` tetapi 10 baris), `:685`/`:865` (dua aksi “Preview first 5,000 rows”), `:603` (Other delimiter tanpa input) | Format tanggal tidak konsisten (tahun hilang di batas atas); wireframe menampilkan 10 baris dari 100 tanpa catatan; aksi preview duplikat (header + footer); opsi “Other” tidak punya field karakter. | Konsistenkan format; beri catatan “showing 10 of 100”; satu aksi primer; sediakan input untuk “Other”. | Perbaiki di revisi. |
| **F-26** | minor | `directions.md:21`, `:47–48` (540/720); `token-mapping.md:77` (doc chrome 18–20 px); `wireframes.html:521` (`#fff` print) | Diukur grid 538 (bukan 540) karena border; anotasi review 9 px, bukan 18–20; `#fff` hanya `@media print` (bukan produk, tetapi tetap hard-code di file). | Angka 538 atau “≈540”; perbaiki klaim ukuran dokumen; `#fff` print boleh tapi sebutkan. | Rapikan angka; tidak memblokir. |
| **F-27** | minor | `review-checklist.md:55–138` (checkbox D1–D12 kosong), `:173` (copy belum dicentang), `:268–278` (sign-off kosong); `README.md:49` (“Menunggu owner”), `:84` (“putuskan arah D1–D2”) | FROZEN menyatakan D1–D12 dan copy deck sudah diratifikasi, tetapi checklist/README masih menampilkan status “menunggu owner” dan instruksi memutuskan arah. Pembaca bisa mengira keputusan belum ada. | Sinkronkan status: checklist “decided, see FROZEN”, sign-off diisi, README tidak menyuruh memutuskan ulang. | Perbaiki dokumentasi; bukan blocker desain. |

---

## 3. Status D1–D12

| # | Keputusan | Status | Bukti / catatan |
|---|---|---|---|
| D1 | IA Explore: central preview + inspector Profile/Diagnostics | **implemented** | W4: center grid, inspector tab Profile/Diagnostics (`wireframes.html:1261–1264`); `flow.md:65–68`. |
| D2 | Arah A, table-first, sync seleksi kolom→profile, live sample import | **implemented** (gap F-16) | W4 grid + profile `total — selected`; W2 live sample. Gap: header kolom terpilih tidak terlihat dan “Profile this column” tidak ada (F-16). |
| D3 | Import satu sheet + live preview draft | **implemented** | W1/W2; `wireframes.html:830–866`; `flow.md:99–113`. |
| D4 | Preview 5.000 baris, selalu label partial | **implemented** (cacat angka F-01) | Chip `partial` ada, tetapi “5.000 loaded” vs `rowsImported 4.988` vs `rowsRead` (F-01). |
| D5 | Draft handle diganti saat full; draft dihapus setelah sukses | **implemented** | `flow.md:113`, `:211–216`; `prototype-hooks.md:127–137`; W2 copy “temporary … replaced” (`:862`). |
| D6 | Warning selalu; konfirmasi “Export anyway” bila severity `.error` | **unclear** | Tidak ada `.error` di engine; tidak ada mock “Export anyway” (F-09). Keputusan diratifikasi tetapi tidak dapat dipicu/diuji. |
| D7 | Source changed/missing: Re-import saja; relink tidak ditampilkan | **implemented** | W8 `Re-import…`, tanpa “Locate…” (`:1885–1906`); `flow.md:226–229`; `prototype-hooks.md:365–366`. |
| D8 | Tabel tanpa zebra; header `surface-muted`, pemisah `border`, hover/seleksi `accent-muted` | **implemented** | CSS `table.grid` tanpa nth-child; `tr.sel-row` `accent-muted` (`wireframes.html:303–330`); W4. |
| D9 | Tombol destruktif outline `error-text` + tint 12% + ikon | **contradicted** (minor) | `.btn.danger` benar (`:192`); “Replace file” tanpa ikon (F-20). |
| D10 | Chip `sampled` netral (`text-secondary`, `~`) | **implemented** | `.chip` netral pada W4/W6; tidak ada `chip warn` untuk sampled. |
| D11 | Path/format string `type/mono` 12 | **implemented** | W1 path (`:589`), W7 source/destination, W9 path; `.mono` 12 px. |
| D12 | Bahasa UI Inggris (istilah engine) | **implemented** | Permukaan produk berbahasa Inggris; istilah `sampled`, `invalid`, `preview-only`, `pinned`, `evicted` konsisten. Doc chrome tetap Indonesia (wajar). |

---

## 4. Status needs-contract

| Fitur | Status di artefak | Penilaian |
|---|---|---|
| Histogram/bin distribution | Tidak dirender; hanya top values (`W4:1316–1325`) | **OK** — ditandai needs contract; tidak ada chart palsu. |
| Type confidence/evidence | Tidak dirender; type list tanpa confidence (`W2:846–860`) | **OK** — ditandai needs contract. |
| Relink source | Tidak dirender; hanya `Re-import…` (`W8:1885–1906`) | **OK** — D7 konsisten; `ProjectStore.relink` adalah lapisan P3, bukan `DataEngine`. |
| Import progress/cancel | Tidak ada progress palsu; state “Reading file…” hanya di `state-inventory.md:74`, tidak divisualkan | **OK sebagian** — tidak ada fitur palsu; bukti visual minim (F-17). |
| Export progress/cancel | Tidak ada cancel selama write; `state-inventory.md:132`; `prototype-hooks.md:327–329` | **OK** — jujur; tidak ada progress palsu. |
| Export byte estimate | “Output size reported after write” (`W7:1721`), byte hanya dari artifact (`W9:1977`) | **OK** — tidak ada estimasi byte palsu. |
| Raise budget | **Dirender** sebagai “raise the budget in settings” (`W8:1920`) | **FAIL** — kontrak tidak ada; bertentangan dengan note sendiri (F-04). |
| Diagnostics evidence/actions | **Dirender** `basis:` dan `missingValueRate` (`W6:1604`, `:1612`); tidak ada tombol suggested action | **FAIL** untuk evidence/basis (F-05); actions tidak dirender (OK). |
| Project persistence | “Saved 12:04” (`W4:1086`); tidak ada disclosure session-only | **Tidak jelas** — M-07/N11 (F-15). |
| Quality rules §7.1 (high null rate, numeric-looking, dst.) | `missingValueRate` dirender seolah diagnostic | **FAIL** — rule tidak ada di engine; hanya import/conversion diagnostics yang boleh tampil (F-05). |
| 0-row dataset | Dirender sebagai state P1 (`W5:1361–1362`) | **FAIL** — tidak dapat dicapai lewat import P2 (F-06). |

**N-15:** tidak dipakai. Tidak ada chip `idle` di baris terpilih; status dataset memakai `pinned`/`evicted`/`partial`/`sampled` dengan teks. Kontras dark idle 3.86:1 tetap known issue backlog P1 dan tidak boleh “diakali” di view. **Status: OK untuk Explore.** Klaim N-15 residual di `token-mapping.md:144–154` konsisten dengan `FROZEN.md:7`.

---

## 5. A11y & responsif

### 5.1 Yang bisa dibuktikan dari artefak

- **Kontras:** semua pasangan yang dipakai dihitung ulang dan cocok dengan klaim (selisih pembulatan ≤0.04): `text-secondary` 6.35/6.39 di surface, 5.43/4.87 di `accent-muted`; `accent-text` 5.80/6.56, 4.96/5.00 di `accent-muted`; `success-text` 5.98/7.61 di tint 12%; `warning-text` 5.64/7.64; `error-text` 5.09/6.04; putih di `accent-control` 5.59/5.13. `text-tertiary` 2.87 hanya placeholder/disabled. Focus ring `accent` di putih 4.02:1 (≥3:1).
- **Status tidak hanya warna:** NULL (`⊘ NULL`), empty (`""`), invalid (`⚠ n/a`), sampled (`~ sampled`), pinned (`⚑ pinned`), evicted, partial, over budget semuanya punya teks/ikon. **Pengecualian:** badge Diagnostics “3” hanya warna (F-21) — minor.
- **Light/dark:** token `html[data-theme="dark"]` lengkap; toggle mengubah `data-theme` dan `aria-pressed` (script `:2114–2120`); semua warna produk memakai `var(--ds-*)`. Tidak ada hard-code warna produk baru; `#fff` hanya `@media print` (F-26).
- **Layout 1100:** frame 1100×702; sidebar 240, inspector 320, center 538; tabel 538 vs 820 → horizontal scroll internal; status bar muat; halaman tidak overflow horizontal. Grid detail inspector `scrollHeight 341` vs `clientHeight 253` → scroll internal (top values butuh scroll).
- **Struktur HTML:** 0 tag mismatch, 11 ID unik, TOC W1–W10 valid; tidak ada duplikat ID.
- **Target/fokus:** W10 mendefinisikan focus ring 2 px accent offset 1, target 24×24 dengan area klik diperluas, baris 28 px, checkbox 13 px di area 24×24. Ini **rencana**, bukan bukti.
- **Keyboard:** W10 memuat urutan Tab per layar, `Esc`, `⌘↩`, `⌘.`, arrow/Space/Home/End; `prototype-hooks.md:394–400` memuat fokus awal sheet, error summary, dan announcement. Ini kontrak, bukan bukti implementasi.

### 5.2 Yang menunggu implementasi `[UI]` (tidak bisa dibuktikan sekarang)

- Urutan fokus nyata, focus trap sheet, `Esc`/`⌘↩`, dan pemulihan fokus setelah sheet tertutup.
- VoiceOver: label sel null/empty/invalid, row/column header, progress `accessibilityValue`, announcement import/profile/export.
- Target size 24×24 nyata; kontrol visual 22 px + hit area belum terbukti.
- Semantik grid/tabel (`role=grid`, `aria-rowindex`, header association) dan sheet (`role=dialog`, `aria-modal`, `aria-labelledby`) — kontrak W10 belum menyebut yang terakhir (F-21).
- Dynamic type, Reduce Motion, Increase Contrast, dan perilaku light/dark pada material/vibrancy asli.
- Layout 1280×820: tidak ada frame 1280; hanya 1100. Klaim 720 px grid pada 1280 (`directions.md:47–48`) tidak dapat diverifikasi; yang terukur 538 pada 1100.
- Export sheet 720×700,3 pada window 700: fit/scroll belum terbukti (F-13).

### 5.3 Angka responsif terukur

| Elemen | Terukur | Klaim dokumen | Catatan |
|---|---|---|---|
| Frame W4 | 1100×702 | 1100×700 (minimum) | 702 termasuk border 1 px; konten 700. |
| Sidebar / inspector | 240 / 320 | 240 / 320 | Cocok. |
| Grid center | 538 | 540 (`directions.md:21`) | Selisih border; angka dokumen dibulatkan. |
| Tabel preview | 538 vs 820 (scroll) | “8 dari 12 terlihat” | Scroll benar; angka kolom di UI salah (F-08). |
| Import sheet | 920×691,8 | 900×680 (`flow.md:61`) | Lebar +20, tinggi +11,8. |
| Export sheet (W7a) | 720×700,3 | 720×620 (`flow.md:61`); 698 (`review-checklist.md:246`) | Melebihi 700; tiga angka berbeda. |
| Frame 1280 | tidak ada | review 1280 (`review-checklist.md:11`) | Tidak dapat direview pada 1280. |

---

## 6. Kualitas reviewability lain

- **HTML:** valid; tidak ada duplikat ID; `href="#w1"`–`#w10` semua punya target.
- **Navigasi:** W1–W10 lengkap; W1–W3 import, W4–W5 preview, W6 profile, W7 export, W8 lifecycle, W9 result, W10 a11y.
- **Istilah engine:** `sampled`, `invalid`, `preview-only`, `pinned`, `evicted` konsisten; `rowsRead`/`rowsImported`/`rowsOmitted` dipakai tetapi **angkanya** salah (F-01). `sampled` tidak pernah dipakai untuk exact, kecuali angka ekstrapolasi (F-02).
- **Bahasa:** permukaan produk Inggris; doc chrome Indonesia. D12 terpenuhi. Satu heading doc W8 memuat “relink belum ada” — jelas sebagai catatan review, bukan copy produk.
- **Traceability:** `EX-*` tidak ada di wireframe (F-22); anotasi angka 1–10 hanya bisa dipetakan manual.
- **Status dokumen:** `FROZEN.md` benar menyatakan belum FROZEN dan `[UI]` BLOCKED; `review-checklist.md`/`README.md` masih stale (F-27).

---

## 7. DoD FROZEN — status

| Butir DoD | Status | Bukti |
|---|---|---|
| D1–D12 diputuskan | **Selesai** (dengan D6 unclear, D9 partial) | `FROZEN.md:59–75`. |
| Copy deck §4 disetujui | **Selesai, tetapi copy-nya perlu dikoreksi** | `FROZEN.md:73`; copy memuat “rows were not read” (F-01) dan “5.0% null” tanpa basis (F-12). |
| Prioritas state §5 disetujui | **Selesai, tetapi 0-row state tidak valid** | `review-checklist.md:182–185`; F-06. |
| Needs contract §6 diterima; tidak ada gap dirender | **Belum terpenuhi** | `missingValueRate` + basis (F-05), raise budget (F-04). |
| REM-4 selesai | **Selesai** (`6bbdc59`, 204/204) | `review-checklist.md:259`; `TASKS.md:39`. |
| Review UX/visual independen (C6) | **Selesai — hasil FAIL** | Laporan ini. |
| Owner visual review light+dark 1280×820 + 1100×700 | **Belum**; artefak tidak punya 1280 | F-13; `FROZEN.md:79`; `review-checklist.md:11`, `:261`. |
| A11y sign-off bukti implementasi | **Menunggu `[UI]`** | A1–A12 `review-checklist.md:215–230`; W10 adalah rencana. |
| Entri FROZEN final | **Belum** | `FROZEN.md:77–82`. |

**Kesimpulan DoD:** FROZEN belum dapat ditutup. `[UI]` TASK-P2-005 tetap **BLOCKED**.

---

## 8. Harus ditutup sebelum FROZEN vs boleh menyusul

### 8.1 Harus ditutup sebelum FROZEN

1. **F-01** — `rowsRead`/partial counts dan copy “loaded/read”.
2. **F-02** — angka sampled yang tidak mungkin (distinct, missing, top values).
3. **F-03** — empty string pada kolom decimal → pindahkan ke kolom string.
4. **F-04** — hapus “raise the budget in settings”.
5. **F-05** — hapus `missingValueRate` + `basis:` fiktif.
6. **F-06** — hapus/benahi state 0-row dataset + klaim header-only.
7. **F-07/F-08** — mock W4 harus konsisten dengan filter/sort dan hitungan kolom.
8. **F-09/F-10** — putuskan D6 dan definisikan agregasi/badge diagnostics.
9. **F-11/F-12** — quote inheritance N-22 dan label basis pada warning export.
10. **F-13** — ukuran sheet final + frame 1280×820 + bukti fit; perbaiki klaim 900×680/720×620/698.
11. **F-14** — copy pin/unpin agar sesuai lifecycle.
12. **F-15** — disclosure “source unchanged”/“Saved” atau hapus klaim.
13. **F-16** — tampilkan sinkronisasi kolom yang dijanjikan D2, atau nyatakan ditunda.
14. **Copy deck** — koreksi `review-checklist.md:149` dan semua turunan F-01/F-12.
15. **Owner visual sign-off** pada 1280×820 dan 1100×700 setelah artefak diperbaiki.

### 8.2 Boleh menyusul (sebelum `[UI]` atau P4)

- F-17 (frame quarantine/no-valid/empty-file/loading) — sebaiknya sebelum `[UI]` karena P0, tetapi bisa menyusul FROZEN bila dicatat.
- F-18–F-27 (minor): duplicate Reload, copy overwrite/write-error, ikon D9, semantik dialog/grid, `EX-*` IDs, issue count, warn chip, format tanggal, stale checklist, angka 540/538, print `#fff`.
- Seluruh bukti implementasi A1–A12, screenshot 1280/1100, VoiceOver, target size, Reduce Motion — dilakukan di `[UI]`, bukan di spike.

### 8.3 Keputusan owner yang masih terbuka

1. **D6** — dihapus dari P2 (karena engine tidak punya `.error`) atau ditambah sumber `.error` + mock “Export anyway”.
2. **0-row dataset** — dikeluarkan dari Explore P2 (rekomendasi review) atau ditambah kontrak engine; jangan dipertahankan sebagai state P1 yang tidak dapat dicapai.
3. **Raise budget** — dihapus dari copy atau dinaikkan menjadi DEC-BRIEF/fitur setting.
4. **Presentasi sample** — tampilkan count sample (4.988/10.000) atau estimasi populasi berlabel “estimated”; pilihan ini mengubah arti `~ sampled` dan perlu keputusan owner, bukan improvisasi UI.
5. **Ukuran sheet final** — terima body scroll internal pada 700 px atau kecilkan sheet; tentukan angka final (720×620 vs 698 vs 700,3).
6. **Sign-off 1280×820** — tambah frame 1280 atau ubah butir DoD secara eksplisit; jangan memberi sign-off 1280 dari artefak yang hanya 1100.
7. **“Saved”/session-only** — tambahkan disclosure bahwa dataset/config Explore belum dipersist (M-07), atau hapus indikator Save.
8. **D9/D2 kecil** — ikon pada tombol destruktif dan “Profile this column”: implementasikan atau catat sebagai ditunda.

---

## 9. Tiga hal terpenting

1. **Angka sampled tidak mungkin berasal dari engine.** `Distinct 18.204` dan `missing 12.406` pada sample 10.000 (F-02) bukan hanya “salah angka”: itu persis mode kegagalan “sample dianggap populasi” yang dilarang `flow.md:24`, dan `top values` untuk `total` tidak tersedia karena `topDistribution == nil` saat distinct >20. Ini menyentuh JTBD-4 dan seluruh klaim kejujuran profile.
2. **Laporan import melanggar invariant yang ditulis sendiri.** `rowsRead 5.000` vs `imported 4.988 + skipped 12 + omitted 84.214 = 89.214` (F-01); copy “84.214 rows were not read” juga salah karena baris itu justru dipindai. Tanpa perbaikan, implementasi harus memalsukan `rowsRead` atau menampilkan angka yang bertentangan dengan engine.
3. **Kebocoran needs-contract, state mustahil, dan klaim kontrak yang salah.** “raise the budget in settings” (F-04), `missingValueRate`/`basis` (F-05), quote “fixed” yang seharusnya inherit (F-11), dan state 0-row/header-only (F-06) semuanya dirender seolah fitur/kontrak ada. Yang paling merusak makna produk adalah kombinasi F-02 + F-03: contoh “null vs empty vs invalid” memakai kolom decimal yang tidak bisa menampung empty string.

**Catatan penutup:** D1–D12 sudah disetujui owner dan tidak perlu diputuskan ulang; yang perlu diperbaiki adalah **eksekusi visual/copy** terhadap kontrak engine. Setelah F-01–F-06 dan major yang terkait ditutup, review ronde 2 dapat dilakukan. Review ini **bukan** FROZEN dan tidak membuka `[UI]`.
