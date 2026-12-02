# Laporan Gate UI P2 (round 2) — Explore (konfirmasi independen)

- **Tanggal:** 2026-12-02 (Asia/Jakarta)
- **Reviewer:** agent independen `gate-visual` (sesi yang sama dengan r1; tidak menulis kode yang direview). Laporan r1: `ui-gate-report-round1-visual.md`. Tidak membaca `ui-gate-report-round2-contract.md`.
- **Baseline:** `be9c524` (REM-5) + ledger `18ee58f` di atas `4891ca4`; HEAD `18ee58f`; tidak ada perubahan produk (`git diff` kosong; hanya laporan reviewer yang untracked).
- **Design acuan:** `docs/design/FROZEN.md` + `docs/design/explore/*` FROZEN 2026-12-02. **Tidak berubah:** `git diff --stat a82a543..HEAD -- docs/design` → kosong.
- **Sifat:** read-only. Tidak menjalankan build/test. Probe di `/tmp/uigate2/` + satu probe Foundation di `/tmp/dirprobe` (lihat B-01). Hanya file ini yang ditulis.
- **Keputusan:** rekomendasi reviewer; PASS/FAIL diratifikasi owner.

## VERDICT: **FAIL** (round 2) — P3 belum boleh dimulai

Round 1: 8 temuan (2 blocking/6 major). **7 dari 8 tertutup dan terverifikasi**; satu major (M-04) sebagian terbuka dan satu **blocking baru** ditemukan saat memverifikasi bukti 30: destination berupa **folder** diperlakukan sebagai "existing file", dan konfirmasi "Replace file" memanggil `replaceItemAt` yang (terbukti di /tmp) **mengganti/menghapus folder beserta isinya**. Ini data-loss pada alur export P2. Selain itu, state P1 "export write failure" masih tidak terbukti (30 bukan write failure) dan 31 tidak menampilkan policy yang diklaim.

## 1. Metode

```
git log/status/diff --stat a82a543..HEAD -- docs/design
git diff 4891ca4..be9c524 -- Sources/ExploreUI Tests/ExploreUITests
PIL: 32 ukuran, diff light/dark, geometri (240/718/320 @1280; 240/538/320 @1100; toolbar 52)
PIL: crop enabled vs disabled (21/22, 16/18), ring 17/32, seleksi baris 26, border box `""`
/tmp/dsh-probe/ocr: 03,05,07,08,09,10,11,12,13,16,18,20,21,22,23,24,25..32 + crop 5×
JXA/Foundation probe replaceItemAt pada direktori (/tmp, bukan produk)
```

Tidak dijalankan: build/test/verify 241/241 (bukan scope; reviewer lain).

## 2. Penutupan temuan round 1

| r1 | Status | Bukti r2 |
|---|---|---|
| **B-01** disabled tampak enabled | **FIXED** | `Components.swift:99,117-128` baca `isEnabled`; crop Export 21 vs 22 dan Load full 16 vs 18 **tidak lagi identik** (22/16 abu `surfaceMuted` + teks tertiary; 21/18 biru). |
| **B-02** angka import karangan | **FIXED** | `ImportDraft.swift:143-149` (`partial` hanya bila `isPartial`), `ImportSheetView.swift:691-697` (loaded/generation dari `ImportReport`); 18 = `partial · 5,000 loaded / 8,000 read`, `5,000 loaded · generation 0`. Kasus 180 baris = kode (`preview · 180/180`); tak ada PNG. |
| **M-01** cancel copy "quick" vs exact | **FIXED** | `InspectorView.swift:242` "previous profile is unchanged"; `ExploreModel.swift:925` mempertahankan mode; 09 = `~ sampled 2,000/7,992`, mode Quick, banner benar. |
| **M-02** aksi banner tak terjangkau | **FIXED (sesuai r1)** | `InlineBanner` `.contain` (`Components.swift:284`), no-match (`PreviewGridView.swift:435`), empty (`ExploreRootView.swift:339`), reading card (`ImportSheetView.swift:725`). Residual baru: grid loading strip (m-01). |
| **M-03** ring sheet demo-only | **FIXED** | `ImportSheetView.swift:201` + `ExportSheetView.swift:460` = `demo || focus == …`; 17/32 punya ring aksen 2 px light+dark (bbox 9..127 × 96..125, piksel aksen `(0,126,246)` / `(0,135,247)`). |
| **M-04** state P0/P1 tanpa bukti | **PARTIAL** | 25/26/27/28/29 benar (dengan catatan); **30 salah state** (S5a overwrite, bukan write error); **31 hanya type override**, bukan policy. |
| **M-05** target < 24 | **FIXED (mayoritas)** | `DSButtonStyle` clamp 24; pager/dismiss/search-clear/filter-sort/delimiter/segment 24; sisa menu "Evict dataset…" (m-05). |
| **M-06** tertiary untuk teks bermakna | **FIXED** | `grep`: tertiary hanya disabled (`Components.swift:118`) + separator dekoratif (`PreviewGridView.swift:195,199`). |
| m-01 "Profile first column" | FIXED | label kini "Profile this column". |
| m-02 Clear view reset kolom | FIXED | `ExploreModel.swift` clearView tidak lagi `hiddenColumns=[]`. |
| m-03 `＋` / simbol `~` | FIXED | "+ Filter"; `icon: nil` untuk sampled. |
| m-04 strip terpotong @1100 | FIXED | `lineLimit(2)`; 05 menampilkan "…source unchanged." |
| m-05 empty state + inspector/Export | FIXED | 01: inspector & Export hilang, satu aksi utama. |
| m-06 sample table type `.string` | FIXED | `ImportSheetView.swift` meneruskan `types`. |
| m-07 import error sample lama | FIXED | 20: chip "previous preview". |
| m-08 format byte/angka | FIXED | "16 bytes"/"0 MB"; path sumber export mono. |
| m-09 error focus | FIXED | `.focusable()` + `.focused(equals: .error)` + onChange. |
| m-11 focus restore grid | FIXED | `.sheet(onDismiss:)` → `requestGridFocus`. |
| m-10 invalid cell `⚠ n/a` | **OPEN (minor)** | masih menampilkan original mentah (`Components.swift:598-613`). |

## 3. Exit criteria

### 3.1 DoD card

| Kriteria | Status | Bukti |
|---|---|---|
| App target + shell; golden path | PASS (build tak dijalankan) | target ada; shell/geometry terukur. |
| State P0/P1 terimplementasi | PARTIAL | P0 semua ada; P1 export write failure tidak terbukti (30 salah). |
| Tanpa DataFrame; pin/evict/reload | PASS | tests + kode; regresi non-active reload tertutup. |
| Null/empty/invalid; sampled/exact; source protection | PASS | 26 (`""` + NULL), 03/07; 09; 22. |
| A11y A1–A12; screenshot 1280/1100 light+dark | PASS dengan caveat | A4/A5 → P4 (F-21); A1 tanpa rekaman walkthrough. |
| verify 241/241; ledger/evidence | PARTIAL | tidak direproduksi; evidence masih memuat klaim salah (30/31/26/25). |

### 3.2 FROZEN D1–D12 + copy

D1–D10, D12 PASS. D11 **PARTIAL** (desimal sel masih `1999.85`/`0.1` — residual lama di STATE backlog). Copy deck: partial banner, malformed, null/empty, export warning, overwrite, success, pin, evicted/changed/missing ✓; sisa: invalid cell (m-09) dan copy S5a untuk folder (B-01).

### 3.3 State P0/P1 (fokus set baru)

| State | Status | Bukti |
|---|---|---|
| empty / fail / skip / partial / null / invalid / sampled / protection / overwrite / success / evicted / changed / missing | PASS | 01,20,18,12,03/07,03,22,23,24,13,14,15 |
| quarantine > 0 (P0) | PASS | 25: skipped 0 · quarantined 8; invariant 5,000+0+8+2,992=8,000. |
| empty string `""` (P0) | PASS (klaim salah) | 26: box `""` 23×18 di baris ke-2 + NULL di baris ke-3; **yang terseleksi NULL**, bukan `""`. |
| diagnostics empty (P1) | PASS (kualitas) | 27: "No issues found in this import"; grid masih "Loading preview…". |
| over budget (P1) | PASS | 28: "61.4 KB of 1.02 KB", Evict menu; grid masih loading. |
| reload running (P1) | PASS | 29: banner + Stop waiting; state-only (disclosed). |
| **export write failure (P1)** | **FAIL** | 30 = "Replace existing file?" untuk direktori, bukan error tulis. |
| pin / cache-hit / lower form | PARTIAL | 03/12/26 (cache note); 31 hanya type override. |

### 3.4 A1–A12

A2/A3/A6/A7/A8/A9/A10/A11/A12 **PASS** (A9: satu menu <24, m-05). A1 **PASS (implementasi)** tetapi masih tanpa rekaman walkthrough (m-06). A4/A5 **PASS (kontrak)**, live VO → P4 sesuai F-21. R3-01 tetap tertutup (`.isSelected`, tanpa current). A7: tidak ada pasangan gagal; klaim "all used pairs" sedikit overbroad (m-07).

## 4. Temuan

### BLOCKING

**B-01 (baru) — Destination berupa folder diperlakukan sebagai "existing file"; konfirmasi Replace dapat menghapus folder.**
Bukti: `ExportDraft.existingFileInfo` (`ExportDraft.swift:106-111`) hanya `fileExists` (true untuk direktori); `canExport` (`ExportDraft.swift:154-156`) tidak memeriksa `isDirectory`; engine juga hanya `fileExists` (`DataEngine.swift:648-649`), lalu `CSVExport.swift:113-118` memanggil `FileManager.replaceItemAt`. Screenshot 30 menunjukkan persis alurnya: destination `.../dataprep-ui-fixtures/` (folder) → "Replace existing file? … 192 bytes … Replace file". Probe Foundation di `/tmp/dirprobe` (API yang sama): `replaceItemAt` pada folder `victim/` (berisi `sub/keep.txt`) **berhasil** dan folder hilang, diganti file. Requirement: §4.8, S5a "destination exists" (file), D9/source safety, DoD data safety. Dampak: data-loss folder bila pengguna mengetik/menempel path folder di field Destination (field editable) lalu menekan Replace. Fix: reject `isDirectory` di `validate()`/`setDestination` + guard di engine, tampilkan "Destination is a folder — choose a file name", jangan masuk S5a; test regresi; regenerate 30.

### MAJOR

**M-01 — P1 "export write failure" masih tidak terbukti; README salah.**
Bukti: 30 adalah panel overwrite (S5a), bukan banner error tulis; `ExportDraft.swift:227-231` (path error) tidak pernah dirender; README:61 "write error, no artifact, source unchanged" → **FALSE**. Tidak ada test write-failure. Dampak: satu-satunya state P1 yang belum punya bukti visual; klaim evidence tidak sah. Fix: destination non-existent di parent read-only (mis. `/System/...` atau `chmod 0555`), render error banner, tambah test.

**M-02 — 31 tidak menampilkan policy yang diklaim README.**
Bukti: 31 hanya menampilkan "Column types" (12 picker) + conversion warning; "Missing values", "Malformed rows", "Invalid values" berada di atas viewport (`demoScrollToBottom` scroll ke `form-types`, `SnapshotRunner.swift:320-332`). README:62 mengklaim keempatnya → **FALSE**. Dampak: §4.2 null tokens/empty policy/malformed policy (P0 import) tetap tanpa bukti visual. Fix: snapshot pada anchor `form-missing`/`form-malformed` (2 gambar) atau perpendek form; koreksi README.

### MINOR

- **m-01** Grid loading strip masih `.accessibilityElement(children: .combine)` dan memuat "Stop waiting" (`PreviewGridView.swift:371-386`) → aksi tak terjangkau VO (kelas M-02 r1, state loading).
- **m-02** Saat load awal, grid menampilkan "No rows to preview" + "Rows 0 of 0" bersamaan dengan "Loading preview…" (27/28; `PreviewGridView.swift:392-408`). Tampilkan placeholder loading, bukan empty state; snapshot 27/28 juga tidak menunggu query.
- **m-03** 26: cell `""` ada di baris ke-2, tetapi yang terseleksi baris ke-3 (**NULL**); README:57 "`""` … selected" salah. Bukti `""` tetap ada.
- **m-04** 25: README:56 "raw-text banner" tidak benar — hanya count; raw text quarantine tidak dirender dan sheet tidak punya "View report" (design S1).
- **m-05** Menu "Evict dataset…" (over-budget banner) tinggi ~22 (<24) — sisa A9.
- **m-06** A1 masih "PASS (implementasi)" tanpa rekaman langkah keyboard-only + screenshot per langkah.
- **m-07** A7 "DesignTokenTests measures all used pairs" overbroad (daftar 11 pasangan; tidak ada pasangan gagal yang ditemukan).
- **m-08** D11: sel desimal masih format engine (`1999.85`, `0.1`) — residual lama; jangan di-hardcode di view.
- **m-09** Sel invalid masih menampilkan original mentah, bukan copy `⚠ n/a` + detail (copy deck §4).
- **m-10** Toolbar kini hanya "Explore" (bukan project name di shell FROZEN); deviasi copy C2 tanpa catatan — dapat diterima karena P2 belum punya project, tetapi sebaiknya dicatat.
- **m-11** B-02 tidak punya test unit untuk preview file ≤5.000 baris (hanya kode + 18 yang partial); tambahkan 1 test.

## 5. Overclaim audit (README/a11y r2)

| Klaim | Lokasi | Status |
|---|---|---|
| 30 = write error / destination directory | README:61 | **FALSE** (S5a overwrite; folder). |
| 31 = null/empty, malformed, invalid policy | README:62 | **FALSE** (hanya type overrides). |
| 26 = `""` cell selected | README:57 | **FALSE** (selected = NULL; `""` terlihat di baris atas). |
| 25 = raw-text banner | README:56 | **FALSE** (count saja). |
| A1 PASS | a11y:13 | Qualified — implementasi, tanpa walkthrough. |
| A7 all used pairs | a11y:19 | Overbroad; tidak ada pasangan gagal. |
| A9 PASS | a11y:21 | True kecuali menu Evict (~22). |
| 03/05/08/09/16/20/22/32 | README:34-63 | **TRUE** — diverifikasi OCR/piksel (light/dark, ring, disabled, partial, previous preview). |
| 27/28 clean import / over budget | README:58-59 | State benar; grid masih loading (qualified). |
| 241/241 verify | README:3 | Tidak direproduksi (reviewer lain). |
| D6 absen; R3-01; design untouched | README/STATE | **TRUE**. |

## 6. Verdict & rekomendasi

**FAIL round 2.** Round 1 blockers/majors sebagian besar benar-benar tertutup: disabled kini terlihat (piksel 21/22 ≠), angka import dari report, copy cancel benar, banner/no-match/empty/reading `.contain`, ring sheet nyata light+dark, target 24, tertiary bersih, 8 snapshot baru, `241/241` diklaim. Itu bukan remediasi kosmetik.

Namun gate belum bisa ditutup karena **B-01**: alur export P2 dapat menghapus folder (terbukti pada API yang dipakai engine), dan **M-01/M-02**: state P1 export write failure masih salah bukti serta separuh form §4.2 masih tanpa bukti. Semua perbaikan bersifat lokal: guard `isDirectory` + validasi (B-01), 2 snapshot ulang (30/31), 1 `.contain` (m-01), dan koreksi copy/README (m-02..m-04). Estimasi <1 sesi.

**Rekomendasi:** perbaiki B-01 (wajib, dengan test), M-01/M-02, m-01..m-04; koreksi klaim README 25/26/30/31; lalu **round 3**. **P3 belum dimulai.** Bila owner memutuskan menerima risiko, B-01 tetap harus ditutup sebelum export dipakai pada data nyata.

## 7. Residual/manual

1. `./scripts/verify.sh` 241/241, build app + buka window nyata — reviewer lain.
2. Live VoiceOver (3 sel, progress, aksi banner) dan key-window focus — F-21 → P4.
3. Reduce Motion runtime toggle.
4. Uji manual: destination folder (harus ditolak), unwritable parent, partial export, reload 1M.
5. Desimal sel (`1999.85`, `0.1`) — keputusan kontrak/P4 (STATE backlog).
