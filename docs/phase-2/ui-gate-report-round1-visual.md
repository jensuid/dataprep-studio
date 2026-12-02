# Laporan Gate UI P2 (round 1) — Explore (visual / UX / a11y)

- **Tanggal:** 2026-12-02 (Asia/Jakarta)
- **Reviewer:** agent independen `gate-visual` — sesi baru, tidak menulis kode yang direview, tidak membaca `ui-gate-report-round1-contract.md` (§7).
- **Commit yang direview:** `4891ca4` (TASK-P2-005, UI) di atas ledger `05a2dad`; HEAD `05a2dad`, tree bersih (`git status --short` kosong).
- **Design acuan:** `docs/design/FROZEN.md` (D1–D12 + caveat), `docs/design/explore/*` FROZEN 2026-12-02; artefak desain **tidak berubah** sejak freeze: `git diff --stat a82a543..HEAD -- docs/design` → kosong (0 file).
- **Sifat:** read-only. Tidak menjalankan `swift build`/`swift test` (milik reviewer lain). Satu-satunya file yang ditulis: laporan ini. Probe di `/tmp/uigate/`.
- **Keputusan:** rekomendasi reviewer; PASS/FAIL tetap diratifikasi owner.

## VERDICT: **FAIL** (round 1) — P3 belum boleh dimulai

Dua **blocking** + enam **major** terbuka. Arsitektur dan sebagian besar perilaku inti benar (pin/evict/reload, null vs invalid, sampled≠exact, source safety di engine, geometri 4-region persis desain), tetapi gate visual/a11y belum bisa lulus karena: (a) affordance disabled tidak terlihat sama sekali pada state P0 source-protection, (b) angka import sheet dikarang untuk file ≤5.000 baris, (c) banner cancel full-profile menyatakan "quick" padahal panel menampilkan exact, (d) aksi recovery di banner/no-match tidak terjangkau VoiceOver, (e) bukti focus ring sheet adalah demo, dan (f) state P0/P1 kunci tidak punya bukti visual.

## 1. Scope & metode

Diperiksa: 4-region shell (dimensi/token), D1–D12 + copy deck, state inventory P0/P1, A1–A12, R3-01/F-21/D6, responsif 1100×700, dan seluruh 24 PNG.

Perintah utama (read-only):

```
git log/status/diff --stat a82a543..HEAD -- docs/design
python3 + PIL  : ukuran, diff light/dark, geometri border (x=240/960, toolbar 52), sampling warna
/tmp/dsh-probe/ocr <png>  : OCR semua 24 PNG + crop 3× (status bar, strip, header, topbar 1100, ring)
python3        : hitung WCAG contrast dari tabel token (verifikasi A7)
grep/read      : Sources/ExploreUI/*.swift, Tests/ExploreUITests/*, README/a11y-checklist, Package.swift
```

Tidak dijalankan: build/test/snapshot ulang (constraint + DB bersama).

## 2. Exit criteria

### 2.1 DoD card (handoff §9)

| # | Kriteria | Status | Bukti |
|---|---|---|---|
| 1 | App target + shell build/run; golden path import→preview→profile→export | **PARTIAL** | `Package.swift` target `DataPrepApp`+`ExploreUI`; shell terverifikasi visual (03/05). Build/run **tidak** direproduksi reviewer ini (constraint). |
| 2 | State P0/P1 `state-inventory.md` terimplementasi | **PARTIAL** | Lihat §2.3; enam state P0/P1 hanya kode tanpa bukti visual (quarantine, `""`, diagnostics empty, over-budget, reload running, export write failure). |
| 3 | Tanpa DataFrame di view/state; pin/evict/reload benar | **PASS** | `ExploreModelTests.swift:70` (Mirror + handle count); `ExploreModel.swift:347-430, 456-561`. |
| 4 | Null/empty/invalid terbedakan; sampled/exact benar; source protection | **PARTIAL** | NULL+invalid ✓ (03/07, `Components.swift:572-614`); `""` hanya kode/test (`ExploreModelTests:95`); label basis salah di 09 (M-01); source protection diblokir tapi disabled tak terlihat (B-01). |
| 5 | A11y A1–A12; screenshot 1280/1100 light+dark | **FAIL** | A7 & A9 FAIL; A1/A2/A3/A4/A5/A10 PARTIAL (§2.4). 24 PNG ukuran benar, light≠dark. |
| 6 | `verify.sh` hijau; STATE/TASKS/evidence; commit | **PARTIAL** | Klaim 236/236 tidak direproduksi (bukan scope); commit & evidence ada; ledger akurat kecuali klaim yang dicatat di §4. |

### 2.2 FROZEN D1–D12 + copy + caveat

| Item | Status | Bukti |
|---|---|---|
| D1 table-first + profile inspector | PASS | 03/05: grid center 718/538 px, inspector 320. |
| D2 arah A + sinkronisasi kolom→profile | PASS (minor) | `PreviewGridView` header hanya sort; sinkronisasi via fokus sel (`ExploreModel.swift:821-829`); lihat m-01. |
| D3 satu sheet + live preview draft (draft dipin) | PASS | `ImportDraft.swift:230-300`; 18. |
| D4 limit 5.000 + selalu "partial" | **PARTIAL** | 5.000 ✓ (`DesignTokens:193`); label "partial" **selalu** dipasang → salah untuk file ≤5.000 (B-02). |
| D5 draft → handle baru; dibuang setelah full sukses | PASS | `ImportDraft.swift:306-364`, `ExploreRootView.swift:50-61`. |
| D6 "Export anyway" tidak diimplementasi | PASS | `grep` hanya komentar `ExportDraft.swift:7`; wireframe mock. |
| D7 source changed/missing = Re-import saja | PASS | 14/15; `ExploreRootView.swift:573-592`; tanpa "Locate…". |
| D8 tanpa zebra | PASS | 03: semua baris `surface`; pemisah 1px; sampling piksel. |
| D9 destruktif outline error + tint + ikon | PASS | `ExportSheetView.swift:447-460`; 23. |
| D10 `sampled` netral (bukan warning) | PASS | `InspectorView.swift:144-150`; 03/12. |
| D11 path/angka mono 12 | **PARTIAL** | Grid/`KeyValueRow` mono; tapi desimal engine tak dikelompokkan (`1999.85`, `0.1`), path sumber export caption, `2260463 bytes` mentah (m-08). |
| D12 UI Inggris | PASS (minor) | Semua copy Inggris; `＋ Filter` full-width (m-03). |
| Copy deck §4 | **PARTIAL** | Partial banner, malformed fail/skip, null/empty, export warning, overwrite, success ✓; invalid cell menampilkan original mentah vs `⚠ n/a` (m-10); cancel profile menambah klausa palsu (M-01). |
| Caveat D6 | PASS | tidak dirender. |
| Caveat F-21 | **PARTIAL** | ID/label ada. Live VoiceOver (A4/A5) → P4 **dapat diterima**: FROZEN F-21 eksplisit menunda bukti native ke P4, dan a11y-checklist menyatakannya. Yang tidak dapat diterima: focus ring sheet hanya demo (M-03) dan aksi banner tidak difokus (M-02). |
| Caveat R3-01 | PASS | Tanpa `.isCurrent`; sidebar aktif & kolom profile `.isSelected` (`ExploreRootView:442`, `InspectorView:330`). Catatan: `.isSelected` tetap dipakai pada kolom profile (pola multi-select); FROZEN hanya melarang `aria-current` pada kolom, jadi ini tertutup — jika owner memaksudkan "selected" juga dilarang, perlu ratifikasi. |
| A1–A12 | **FAIL** | §2.4. |

### 2.3 State P0/P1

| Prioritas | State | Status | Bukti |
|---|---|---|---|
| P0 | empty workspace | PASS | 01/02; copy S0 ✓. |
| P0 | import fail | PASS | 20 ("Import stopped at line 4,201" / "Expected 12 columns, found 13"). |
| P0 | import skip | PASS | 18 (8 skipped) + 03. |
| P0 | import **quarantine** | **NO EVIDENCE** | hanya radio policy (`ImportSheetView:503-530`) + count; fixture 0 quarantined. |
| P0 | preview bounded | PASS | 12/18. |
| P0 | preview null | PASS | 03/07 ("NULL" + `circle.slash`). |
| P0 | preview **empty string `""`** | **CODE ONLY** | `Components:572-582` + `ExploreModelTests:95`; **tidak ada PNG** (kolom `note` ke-8 di luar viewport 1280). README:34 mengklaim 03 memuatnya → overclaim. |
| P0 | preview invalid | PASS | 03/07: teks error + border dashed; piksel `#C21F14` di sel `items`. |
| P0 | quick sampled label | PASS | 03/05/12 (`~ sampled 2.000 / 7.992`). |
| P0 | export source protection | **PARTIAL** | 22: banner + copy benar, tetapi tombol Export tampak enabled (B-01). |
| P0 | overwrite confirmation | PASS | 23 (Cancel fokus awal, ring demo). |
| P0 | export success | PASS | 24 (rows/cols/bytes/source unchanged). |
| P0 | evicted + reload | PASS | 13 (metadata-only, Reload). |
| P0 | source changed | PASS | 14 (copy + fingerprint size+mtime). |
| P0 | source missing | PASS | 15 (copy + path, tanpa relink). |
| P1 | partial preview + Load full | PASS | 12 (invariant 5.000+0+0+500=5.500). |
| P1 | full profile progress/cancel | PASS (copy bug) | 08 ("4 of 12", 33%); 09 (copy salah, M-01). |
| P1 | no-match | PASS | 11 ("No rows match this view", dataset 7.992). |
| P1 | diagnostics empty | **NO EVIDENCE** | `InspectorView:491-507`; tak ada PNG/test. |
| P1 | over budget | **NO EVIDENCE** | `ExploreRootView:240-266`; tak ada PNG/test. |
| P1 | pinned | PASS | 03/05/12 (`pinned`). |
| P1 | reload running | **NO EVIDENCE** | `ExploreRootView:564-572`; tak ada PNG. |
| P1 | export write failure | **NO EVIDENCE** | `ExportDraft:217-223`; tak ada PNG/test. |
| P2 | cache-hit / columns popover / cell detail / preflight proceed-vs-preview | PARTIAL | 3 pertama ada di kode tanpa PNG; preflight hanya catatan "Preview first is the safe default" (`ImportSheetView.swift:243`) — **tidak ada pilihan** proceed vs preview. |

Catatan: 5 screenshot import (16–20) hanya menampilkan separuh atas form; §4.2 null tokens / empty policy / malformed policy / type override tidak pernah terlihat, padahal README:49-51 mengklaim "type overrides".

### 2.4 A11y A1–A12

| # | Status | Bukti / catatan |
|---|---|---|
| A1 keyboard-only | **PARTIAL** | `⌘O`, Esc, ⌘↩, arrow/Space/Home/End ada; **tidak ada** rekaman/checklist langkah keyboard-only. Focus-restore grid bergantung `.onChange` pada view baru (m-11). |
| A2 focus ring 2px light+dark | **PARTIAL** | Grid sel nyata (`Components:555`); sheet hanya `demoFocusRingEnabled` (`ImportSheet:170`, `Export:438`) yang **tidak pernah true** di app (M-03). Tidak ada PNG dark. |
| A3 urutan fokus + Esc/⌘↩ + error focus | **PARTIAL** | Esc/⌘↩ wired; error hanya di-announce, fokus **tidak** pindah ke ringkasan error (m-09). |
| A4 grid keys + VO row/col/value | **PARTIAL** | Kontrak + label teruji; live VO → P4 (F-21). |
| A5 progress `4 of 12` | **PARTIAL** | `InspectorView:221-224`, test label; live VO → P4. |
| A6 status bukan warna saja | **PASS** | NULL/`""`/invalid/sampled/exact/pinned/evicted/partial + ikon/teks. |
| A7 AA semua pasangan dipakai | **FAIL** | Pasangan token yang diuji lulus (6.35/6.39; 5.44/4.89; 5.59/5.13; 5.11–7.67), **tetapi** `text-tertiary` (2.87:1 light) dipakai untuk teks bermakna & glyph kontrol (M-06). |
| A8 N-15 tidak dipakai | **PASS** | Tidak ada `idle`; chip netral/warning saja. |
| A9 target ≥24×24 | **FAIL** | Hapus filter/sort (ikon 8pt), hapus search (10pt), banner dismiss 20×20, pager 20px, segment 18px, delimiter 22px (M-05). |
| A10 overwrite fokus awal Cancel | **PARTIAL** | `ExportSheetView:436/467-471`; ring hanya demo (M-03). |
| A11 tanpa hint time-limited | **PASS** | Tak ada timer/toast; diagnostics/report persisten. |
| A12 Reduce Motion | **PASS** | `grep` tanpa `withAnimation`/`.animation`/`.transition`. |

## 3. Temuan

### BLOCKING

**B-01 — Tombol disabled identik piksel dengan tombol enabled (P0 source protection, D3 preview-first).**
Bukti: crop tombol "Export CSV" pada 21 (enabled) vs 22 (source-protected → `canExport == false`) **identik byte-per-byte**; crop "Load full file" 16 (disabled, belum preview) vs 18 (enabled) **identik**. `DSButtonStyle` (`Components.swift:97-158`) tidak pernah membaca `isEnabled`/`@Environment(\.isEnabled)`. Klik Export di 22 tidak melakukan apa pun tanpa umpan balik (`ExportDraft.swift:180-183`). Requirement: token-mapping §1 "Disabled = text-tertiary + surface-muted + alasan"; S5 error; README:53 "disabled Export". Dampak: pengguna mengira aksi tersedia; state keamanan P0 tidak terlihat. Fix: baca `isEnabled` dan render style disabled (teks tertiary, surface-muted, border), atau `.opacity(0.45)` + pertahankan alasan; tambah test snapshot 16/18/22.

**B-02 — Import sheet mencetak angka karangan untuk file ≤5.000 baris.**
Bukti: `ImportSheetView.swift:642` hard-code `"5,000 loaded · generation 0"`; `ImportDraft.swift:128-131` selalu memberi prefiks `"partial · "` tanpa melihat `report.isPartial`. Untuk `customers.csv` (180 baris) sheet akan menulis "partial · 180 loaded / 180 read" (padahal `isPartial=false`, `rowsOmitted=0`) dan "5,000 loaded". Requirement: D4, prinsip kejujuran README §2, state-inventory §5.2.4/§5.2.6. Dampak: angka palsu di layar P0; melanggar "tidak ada angka yang tidak berasal dari engine". Fix: turunkan teks dari `previewResult.report` (`isPartial`, `rowsImported`, `rowsRead`, generation/`fromCache`), jangan hard-code.

### MAJOR

**M-01 — Banner "Full profile cancelled" menyatakan quick padahal panel menampilkan exact.**
Bukti: 09 menampilkan basis `✓ exact 7,992 / 7,992` + chip per-kolom `✓ exact`; banner (`InspectorView.swift:238-246`) menulis "you are still seeing the quick profile". Jalur nyata: full profile (07) → Refresh (`runFullProfile` dengan `previous = exact`) → Cancel → `profileNotice = .cancelled`, `profileResult = previous` (exact). Requirement: §4.3 "never label a sample-derived statistic as exact" (dan sebaliknya), copy deck. Dampak: pernyataan basis yang salah di produk yang menjual kejujuran basis. Fix: copy dinamis dari `profileResult?.basis` atau hapus klausa; snapshot ulang 09.

**M-02 — Aksi di banner/no-match digabung menjadi satu elemen statis → tidak terjangkau VoiceOver.**
Bukti: `InlineBanner` memakai `.accessibilityElement(children: .combine)` + `.isStaticText` (`Components.swift:282-283`) padahal `actions` berisi Button; dipakai partial banner ("Load full file", P0), over-budget ("Evict dataset…", P1), status dismiss; `PreviewGridView.swift:429` (no-match, "Clear filters and search"); `ImportSheetView.swift:672` ("Stop waiting"); `ExploreRootView.swift:336` ("Import CSV…"). Requirement: state-inventory §1/§6.2 (aksi banner harus dapat difokus), F-21, A1/A4. Dampak: pengguna VoiceOver kehilangan aksi recovery utama. Fix: `.contain` (atau pisahkan elemen teks statis dari actions), tambahkan label/announce.

**M-03 — Focus ring sheet hanya demo; klaim README salah.**
Bukti: `ImportSheetView.swift:170` dan `ExportSheetView.swift:438` memakai `isActive: demoFocusRingEnabled`; pemanggil produksi (`ExploreRootView.swift:50-61, 63-65`) tidak pernah mengirim `true` — hanya `SnapshotRunner.swift:179/237`. README:67-69: "The app uses it for the real first responder" → **tidak benar**. A2 juga mengklaim light+dark, tetapi tidak ada PNG dark. Requirement: §3.7 focus/selection, A2, A10, F-21. Dampak: bukti fokus tidak merepresentasikan aplikasi; kontrak ring 2px tidak diimplementasi untuk sheet. Fix: `isActive: (focus == .cancel) || demoFocusRingEnabled` (atau `.focused`-driven), tambah snapshot dark.

**M-04 — State P0/P1 kunci tanpa bukti visual; sebagian bukti README tidak benar.**
Bukti: tidak ada PNG untuk quarantine>0, `""`, diagnostics empty, over-budget, reload running, export write failure. README:34 mengklaim 03 memuat `""` — tidak ada `""` di OCR mana pun dan kolom `note` (ke-8) berada di luar viewport 1280 (header hanya 7 kolom: order_id…order_date). README:49-51 mengklaim type overrides — separuh bawah form tidak terlihat di 16–20. Requirement: C6 "screenshot semua layar/state", DoD §2. Dampak: gate visual tidak dapat menilai state yang paling rawan. Fix: 6–8 snapshot tambahan (scroll form, scroll grid ke `note`, over-budget, reload in-flight, export ke path read-only, import bersih).

**M-05 — A9: banyak target interaktif < 24×24.**
Bukti: `PreviewGridView:266-270` (hapus filter, ikon 8pt dalam capsule 18), `:295-299` (hapus sort), `:230-235` (hapus search 10pt), `:622/642` (pager tinggi 20), `ExploreRootView:191-194` (dismiss 20×20), error dismiss 9pt tanpa frame (`ImportSheetView.swift:54-61`, `ExportSheetView:96-103`), segment Quick/Full tinggi 18 (`InspectorView:181-200`), tombol delimiter 22 (`ImportSheetView.swift:361-381`). Requirement: A9 eksplisit, §3.8. Dampak: pointer/target kecil, terutama pager & dismiss. Fix: `.frame(minWidth:24,minHeight:24)`/contentShape 24 untuk kontrol ikon.

**M-06 — `text-tertiary` (2.87:1) dipakai untuk teks bermakna dan glyph kontrol.**
Bukti: `ExploreRootView:375` (hint sidebar), `ImportSheetView:463` ("affects null"), `:504` ("never silent"), `:542` ("appears after preview"), `Components:318` ("required"), checkbox `square`/`circle` (`PreviewGridView:484/547`, `InspectorView:293`) → 2.87:1 < 3:1 non-text. `tokens.md` §1: tertiary hanya placeholder/disabled. Requirement: A7, token-mapping §2/§5. Dampak: teks AA-fail + affordance seleksi samar. Fix: `textSecondary` untuk label bermakna; border ikon kontrol ≥3:1.

### MINOR

- **m-01** Label "Profile first column" tetapi aksi memakai `focusedCell?.column ?? selectedProfileColumnName` (`PreviewGridView:161-165`; 07/11). Ganti label dinamis.
- **m-02** `clearView()` mereset `hiddenColumns = []` (`ExploreModel.swift:689-697`) sehingga "Clear view" juga mengubah 8→12 kolom; di luar makna filter/sort.
- **m-03** `＋ Filter` memakai tanda plus full-width U+FF0B (`PreviewGridView:283`) di UI Inggris; `icon: "~"` bukan SF Symbol valid (`:151`) → ikon kosong (aturan A1).
- **m-04** Strip preview-only terpotong di 1100: "… • so…" (`PreviewGridView:350-353`; 05) → "source unchanged" hilang pada window minimum; desain mewajibkan penyebutan source.
- **m-05** Empty workspace (01) tetap menampilkan inspector "Profile unavailable / The dataset is not in memory…" dan tombol Export; S0 menulis "tidak ada tombol Export" dan satu aksi utama.
- **m-06** Sample table import memakai `.string` untuk semua kolom (`ImportSheetView:793`) → angka tidak mono/rata kanan di sample.
- **m-07** Import error (20) mempertahankan sample sukses lama tanpa penanda stale/previous (`ImportDraft:230-272`), hanya banner error.
- **m-08** Format angka/byte: "2260463 bytes" mentah (18/19), "0.016 KB" (23), "Zero KB of Zero KB" (01); path sumber export caption bukan mono (`ExportSheetView:138-141`) → D11.
- **m-09** A3: error hanya di-announce; fokus tidak pindah ke ringkasan error (`ImportDraft.present(:366-383)`).
- **m-10** Sel invalid menampilkan original mentah, bukan copy `⚠ n/a` + detail (`Components:598-613`; copy deck §4).
- **m-11** Focus restore ke grid setelah import bergantung pada `.onChange(of: model.gridFocusRequest)` di `PreviewGridView` yang baru muncul; belum ada bukti end-to-end (A1).

## 4. Overclaim audit (README / a11y-checklist)

| Klaim | Lokasi | Status |
|---|---|---|
| "The app uses it for the real first responder" | README:68 | **FALSE** — tak ada pemanggil produksi `demoFocusRingEnabled: true`. |
| A2 PASS (light+dark) | a11y:14 | PARTIAL — sheet demo-only; tidak ada dark. |
| 03 membuktikan NULL / `""` / ⚠ | README:34 | **FALSE** untuk `""`; tidak dirender (kolom di luar viewport). |
| 18 membuktikan "type overrides" | README:49 | Tidak terlihat (di bawah fold). |
| A9 PASS | a11y:21 | **FALSE** — beberapa target <24×24. |
| A7 PASS "pairs actually used" | a11y:19 | **FALSE** — tertiary 2.87:1 dipakai untuk teks bermakna. |
| 08 "quick stays available" | README:39 | Menyesatkan — 08 menampilkan basis exact. |
| 09 "cancelled" | README:40 | Notice di-set via API snapshot, bukan cancel nyata; copy-nya salah (M-01). |
| "disabled Export" | README:53 | Hanya fungsional; visual identik enabled (B-01). |
| 16 "S1 no file previewed" | README:47 | File `orders.csv` sudah dipilih. |
| A3 "error focus" | a11y:15 | Hanya announcement; fokus tidak dipindah. |
| 24 PNG, ukuran 1280×820/1100×700/920×668/720×660, light≠dark | README:5-14 | **TRUE** — diverifikasi PIL + OCR; 24/24 ada, tidak blank, light≠dark. |
| D6 "Export anyway" absen | README:70 | **TRUE** (hanya komentar + mock desain). |
| R3-01 ditutup | STATE:112 | **TRUE** (tanpa `.isCurrent`). |

## 5. Verdict & rekomendasi gate

**FAIL untuk round 1.** Tidak ada masalah arsitektur atau kebocoran data: pin/evict/reload konsisten, `PreviewCell` tidak di-collapse, source tidak pernah ditimpa, geometri 4-region (52/240/718/320 dan 52/240/538/320) persis FROZEN, kolom 7/8 @718 dan 5/8 @538 persis desain, tanpa zebra, D6 absen, R3-01 tertutup.

Namun gate **belum boleh lulus** karena: B-01 membuat state P0 source-protection tidak terlihat aman; B-02 mencetak angka palsu di layar P0; M-01 memuat pernyataan basis yang salah di screenshot resmi; M-02 memutus aksi recovery dari VoiceOver; M-03 membuat bukti fokus tidak sah; M-04/M-05/M-06 menunjukkan A9/A7 FAIL dan state P1 tanpa bukti. Semua temuan bersifat lokal (copy, style disabled, accessibility container, snapshot) — estimasi 1 sesi perbaikan + 1 round verifikasi.

**Rekomendasi:** perbaiki B-01/B-02 + M-01..M-04 (M-05/M-06 boleh digabung), regenerate snapshot (termasuk dark focus dan state P1), lalu buka **round 2**. P3 **belum** dimulai. Bila owner memilih menerima risiko, minimal B-01/B-02/M-01/M-02 harus ditutup dan sisanya diratifikasi sebagai caveat tertulis — tetapi reviewer tidak merekomendasikan itu.

## 6. Residual / manual checks (pemilik)

1. `swift build`/`swift test`/`./scripts/verify.sh` 236/236 — reviewer lain (tidak dijalankan di sini).
2. Live VoiceOver 3 sel (null/empty/invalid), progress "4 of 12", dan aksi banner — F-21 → P4; setelah M-02 diperbaiki.
3. Focus ring pada key window nyata (bukan offscreen) light+dark; Reduce Motion runtime.
4. Over-budget nyata (dataset > budget 256 MB), reload in-flight, export write failure (read-only destination), quarantine>0, import cancel/discard.
5. Walkthrough keyboard-only end-to-end + focus restore setelah import (m-11).
6. Desimal grid dari engine (`1999.85`, `0.1`) — keputusan kontrak/P4 yang sudah tercatat di STATE backlog; jangan hard-code di view.
