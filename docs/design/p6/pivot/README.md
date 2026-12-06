# P6 Design Spike — Pivot UI (addendum P5 Workspace)

> **Card:** `TASK-P6-009` · **Mode:** desain (bukan coding) · **Status: FROZEN 2026-12-06** (owner visual sign-off + DEC-BRIEF-29; entri `docs/design/FROZEN.md` §P6).
> **Review independen: r1 FAIL (7 blocking / 10 major / 8 minor)** —
> `docs/design/p6/pivot-review-round1.md`; remediasi (lihat §2a) → **r2 PASS-WITH-CAVEATS**
> (`pivot-review-round2-delta.md`, 2 major sisa) → diperbaiki → **r3 PASS**
> (`pivot-review-round3-final.md`). **Keputusan Q-P1…Q-P5 DIRATIFIKASI owner 2026-12-06**
> (DEC-BRIEF-29) dan **visual sign-off diberikan 2026-12-06**; FROZEN tercatat di
> `docs/design/FROZEN.md` §P6; `TASK-P6-010` dibuka secara desain.
> Addendum ini belum punya review independen §7 dan belum punya owner visual sign-off.
> Jangan buka card `[UI]` `TASK-P6-010` sebelum reviewer menulis laporan dan owner mencatat
> entri FROZEN di `docs/design/FROZEN.md`.
>
> **Baseline kontrak:** Pivot **engine** `TASK-P6-002` DONE 2026-12-05
> (`docs/phase-6/p6-002-pivot.md`, DEC-BRIEF-28; schema **v7**). Expression language
> `TASK-P6-011` DONE 2026-12-06 membawa project ke **schema v8**; Pivot UI tidak bergantung
> pada expression language, tetapi `save/open` P6-010 memakai schema v8.
> **Tidak diubah:** `Sources/`, `Tests/`, `Package.swift`, `scripts/`,
> `docs/design/tokens.md`, `docs/design/FROZEN.md`, artefak FROZEN
> `docs/design/workspace/`, `docs/design/p5/` (termasuk addendum JSON), `docs/implementation/`,
> `docs/phase-6/` (kecuali dokumen ini dan review terpisah).
>
> **Semua angka di artefak = data fixture desain** (C4), bukan klaim hasil engine. Bukti
> native/AX/snapshot tetap kewajiban card `[UI]` P6-010.

---

## 1. Mengapa addendum ini ada

Pivot adalah operasi **reshape pertama yang skema outputnya bergantung data**: kolom turunan
baru diketahui setelah nilai unik kolom pivot dipindai. Engine sudah selesai (DEC-BRIEF-28),
tetapi Workspace FROZEN tidak memiliki:

- entry point Add Step untuk `NodeKind.pivot` (saat ini sengaja tidak ditawarkan);
- inspector Pivot (Rows / Columns from / Values / Output columns);
- cara menampilkan kolom turunan yang **belum diketahui** sampai data dipindai;
- surface untuk guardrail data-dependent: warning > 50 kolom / > 10 juta cell dan error
  > 1.000 kolom / > 100 juta cell;
- keputusan apakah UI memerlukan engine API baru (scan nilai unik) atau memakai alur
  preview yang sudah ada.

Spike ini menjawab kelima hal itu tanpa mendesain ulang Workspace FROZEN.

## 2. Ringkasan keputusan (detail di `review-checklist.md`)

| # | Keputusan | Alasan |
|---|---|---|
| PV1 | Add Step grup **Reshape** menjadi `Aggregate · Unpivot · Pivot`; label `Pivot`, ikon proposal `square.grid.3x3` | Pivot satu keluarga dengan reshape; entry point = menu FROZEN, bukan jalur baru |
| PV2 | Inspector urutan **Rows (1..n)** → **Columns from** → **Values** → **Output columns** → null disclosure → validasi → footer | Mengikuti Aggregate/Unpivot: konfigurasi dulu, konsekuensi data setelahnya |
| PV3 | **Kolom turunan memakai Preview changes yang sudah ada** — bukan engine API baru | `previewChanges()` sudah mengeksekusi operasi pada input dan mengembalikan result schema; nol kontrak engine baru. Output columns berstatus "not previewed" sampai preview sukses |
| PV4 | **Tidak ada auto-preview per keystroke**: Preview changes eksplisit (FROZEN W2/P5-D5) | Pivot 1M baris bisa mahal; auto-preview akan melanggar staged-config |
| PV5 | **Apply tetap diizinkan setelah validasi struktural**, walau kolom turunan belum dipindai; UI memberi hint "Preview to reveal columns" + risiko guardrail | Konsisten dengan Apply step lain; memaksa preview akan menambah gerbang yang tidak ada di operasi lain. Apply hanya menandai stale — bukan menjalankan |
| PV6 | Kolom turunan **terurut berdasarkan nilai** (per tipe kolom) ditampilkan sebagai urutan final; UI tidak menawarkan sort manual di v1 | Kontrak engine DEC-BRIEF-28 D2; kontrol sort = kontrak baru |
| PV7 | Tepat **satu measure**; `count(*)` menyembunyikan/menonaktifkan value column | Kontrak D6; picker kedua = kontrol palsu |
| PV8 | Guardrail **warning** (>50 kolom/>10 jt cell) = banner kuning, Apply enabled; **error** (>1.000 kolom/>100 jt cell, semua pivot NULL) = banner merah + Apply disabled | D8/D9; kesalahan keras sebelum Run, warning tetap bisa dilanjutkan |
| PV9 | NULL: key NULL baris sendiri, pivot NULL dibuang, cell kosong NULL; ditampilkan di Diagnostics + disclosure, bukan banner baru per baris | D3/D4/D5; pola diagnostics FROZEN |
| PV10 | Nama tabrakan → suffix `_2` + marker di tabel + warning `pivot.renamedColumns`; bukan error | D7; nama dihitung engine, pengguna tidak mengetiknya (beda dengan calculated field D8) |
| PV11 | **Q1 diusulkan:** Aggregate slate `#4F6D8C`/`#8FB0CC`, Unpivot plum `#9A4D8F`/`#C98BBF`, Pivot sage `#5C7C6B`/`#93BFA7`; Calculated field tetap **netral** | Tiga hue reshape terukur ≥3:1 non-teks dan saling berbeda; calc field bukan reshape dan belum punya UI |
| PV12 | **N-15 diusulkan:** chip status memakai latar **opaque `surface-elevated` + border**, bukan tint translusen | Menghapus komposisi ganda di atas baris terpilih: idle chip 3,86 → **5,90** (dark) / 4,52 → **6,35** (light); tanpa mengubah nilai token |
| PV13 | **P6-005 copy:** `distinct ≥N · sampled` + tooltip `Sample N of M rows; lower bound`; full profile tetap `distinct N` | DEC-BRIEF-27 R3; copy-only, tanpa layout baru |
| PV14 | Output columns table = daftar final (key + derived) dengan tipe; bukan matriks data di Config | Matriks milik tab Preview; Config tidak menduplikasi grid |
| PV15 | 1100×700: inspector 280 px, sidebar 200 px; Output columns scroll internal; footer tetap | FROZEN P1/P3 layout; tidak ada panel baru |
| PV16 | Preview basi setelah edit: outcome dibuang/ditandai; banner "Preview out of date", tabel lama tidak tampil | B6; `updateDraft` saat ini tidak menginvalidasi `previewOutcome` |
| PV17 | Run gagal (limit ditemukan saat Run) = node `failed`, banner + Diagnostics `operation.invalidConfiguration` | Q-P5 mengizinkan Apply sebelum preview; kegagalan harus punya state |
| PV18 | Pesan error engine melewati **presentation adapter** (strip prefix, group angka, map label fungsi) dengan test string persis | B4; copy verbatim tidak mungkin tanpa adapter |
| PV19 | Reorder Rows = tombol Move up/down + `⌘↑`/`⌘↓` (pola P5), target ≥24×24 | A11y; Step actions menu tidak punya reorder kolom |

## 2a. Remediasi review r1 (2026-12-06)

| Temuan | Remediasi |
|---|---|
| R1-B1 Revert disabled saat dirty | Semua frame draft-kotor memakai `Revert` enabled; prototipe punya handler revert (draft → saved). |
| R1-B2 status `draft`/`preview`/`error` | Diganti vocabulary FROZEN `idle`/`stale`/`ok`/`failed`; info preview ada di banner/summary, bukan badge. |
| R1-B3 ID state tidak konsisten | Skema kanonik `PV-01…PV-05`, `PV-R/C/V/O/P/D/L/X`; frame tag WF-06→PV-O5, WF-07→PV-L10, WF-08→PV-L9; state baru PV-O10/PV-P7; CROP-PV1 7 state; CROP-PV4 = Q-P2/Q-P3. |
| R1-B4 copy vs engine | Tambah §7.4 presentation contract (prefix/angka/label) + test strings; Diagnostics memetakan `operation.invalidConfiguration`. |
| R1-B5 `(empty)` hilang | Copy §4.5 + CROP-PV1 (G) header `(empty)`/`(empty)_2`; inventory diperbaiki. |
| R1-B6 count(*) / multi-key | Prototipe: `All rows` teks statis; preview multi-key = 12×5, matriks ringkas; tidak ada kontrol mati. |
| R1-B7 preview basi / angka wide | State PV-O10 + banner; CROP-PV1 angka `53 more` konsisten; node summary WF-06 diperbaiki. |
| R1-M1 reorder a11y | Tombol move per chip + `⌘↑`/`⌘↓`, target 24; Step actions menu tidak diklaim. |
| R1-M2 Run gagal | State PV-P7 + CROP-PV2 + prototype `runError`. |
| R1-M3 N-15 vs FROZEN 4,93 | `token-recommendations.md` §2.1 merekonsiliasi 4,93 (surface) vs 3,86 (selected); Q-P3 mengoreksi prosa, bukan nilai token. |
| R1-M4 P6-005 layout | Hint jadi tooltip-only; meta `distinct ≥ 3,412` tanpa `· sampled`; klaim "no layout" diperbaiki. |
| R1-M5 dua banner | WF-03 hanya "Unapplied changes"; "Ready" hanya saat draft bersih. |
| R1-M6 state machine prototipe | `savedConfig` + dirty + Revert; preview tidak membatalkan applied; Run butuh applied/clean. |
| R1-M7 caption crop | C=renamed, D=wide, E=error, F=cell limit, G=`(empty)`; hitungan hidden 53. |
| R1-M8 fixture tidak mungkin | CROP-PV2 dipisah per run (warning set, empty input, all-NULL, applied, run failed, stale); node WF-06 `order_id`. |
| R1-M9 ikon fallback | `tablecells` dihapus sebagai fallback; alternatif diajukan ke owner. |
| R1-M10 biaya preview | Q-P1 menambah rencana ukur 1M + fallback scan API; bukan "nol biaya". |
| Minor | 10 px→11 px, alias `--node-pivot` dihapus, urutan measure FROZEN, info dipisah, AX cell limit, index 7 state, chip error di CROP-PV4, "per tipe"→"nilai". |

### Status review

| Ronde | Hasil | Laporan |
|---|---|---|
| r1 | **FAIL** — 7 blocking / 10 major / 8 minor | `docs/design/p6/pivot-review-round1.md` |
| r2 (delta) | **PASS-WITH-CAVEATS** — 2 major sisa | `docs/design/p6/pivot-review-round2-delta.md` |
| r3 (final) | **PASS** — 0 terbuka | `docs/design/p6/pivot-review-round3-final.md` |

Reviewer = agent terpisah/read-only (`p6-pivot-reviewer`); tidak mengubah artefak.

## 3. Artefak & cara review

| File | Isi | Status |
|---|---|---|
| `README.md` | Scope, keputusan, open questions, non-goals | FROZEN |
| `pivot-copy.md` | Copy deck English: Add Step, inspector, state, guardrail, error, Diagnostics, distinct P6-005 | FROZEN |
| `state-inventory.md` | Matriks state `PV-01…PV-05`, `PV-R/C/V/O/P/D/L` + `PV-X1…X4`; trigger + aksi + source kontrak + bukti | FROZEN |
| `wireframes.html` | 8 frame + 4 crop: Add Step, empty, configured, previewed, result, limits error, 1100×700, dark; CROP-PV1 7 state, CROP-PV2 6 state, CROP-PV3 distinct, CROP-PV4 Q1/N-15 | FROZEN |
| `prototype.html` | Prototype interaktif: Add Step → Pivot; pilih pivot column (status/coupon_code/order_id); Preview → output columns/error; tab Preview; theme | FROZEN |
| `a11y-keyboard.md` | Focus order, key map, label/value, announcement, target, kontras | FROZEN |
| `token-recommendations.md` | Q1 palette + N-15 opaque chips + pengukuran kontras; keputusan owner | FROZEN |
| `explore-distinct-addendum.md` | Addendum copy-only P6-005 di Explore FROZEN | FROZEN |
| `review-checklist.md` | Keputusan PV, rubrik reviewer §7, pertanyaan owner, bukti `[UI]` wajib | FROZEN |

**Cara review yang disarankan**

1. Buka `wireframes.html`; cocokkan setiap frame/crop dengan `state-inventory.md`
   (state yang tidak berubah sengaja merujuk FROZEN, tidak digambar ulang; state tag
   frame = ID inventory).
2. Buka `prototype.html`; buka Add Step → Pivot; coba ketiga pivot column
   (`status` → matrix, `coupon_code` → wide warning, `order_id` → error); Preview, Apply, Run,
   tab Diagnostics; toggle tema.
3. Baca `pivot-copy.md`; cocokkan setiap string dengan kontrak engine di
   `Sources/Domain/PivotPlan.swift` dan `docs/phase-6/p6-002-pivot.md` §2 (jangan ada copy
   yang menjanjikan perilaku yang tidak ada).
4. Baca `a11y-keyboard.md`; tab melalui inspector tanpa mouse, pastikan output table
   terbaca dan error mengumumkan.
5. Baca `token-recommendations.md` + `explore-distinct-addendum.md`; ini tiga keputusan owner
   yang dibundel (Q1, N-15, P6-005).
6. Reviewer independen (§7) menulis temuan di `docs/design/p6/pivot-review-round1.md`,
   **tidak mengedit artefak**. Owner visual sign-off **2026-12-06** → entri FROZEN di
   `docs/design/FROZEN.md` §P6.

## 4. Keputusan owner (dibundel di card) — DIRATIFIKASI 2026-12-06

| # | Pertanyaan | Keputusan owner (DEC-BRIEF-29) |
|---|---|---|
| Q-P1 | Strategi kolom turunan: Preview changes yang ada, atau engine API scan nilai unik? | **DIRATIFIKASI** — preview-based (PV3); nol API baru; progress/Cancel, ukur 1M, fallback scan API bila perlu |
| Q-P2 | Q1 warna node: ratifikasi slate/plum/sage + calc netral, atau tetap semua netral? | **DIRATIFIKASI** — 3 hue reshape; calc netral |
| Q-P3 | N-15: chip opaque `surface-elevated` untuk semua status, atau hanya idle? | **DIRATIFIKASI** — semua chip status; nilai token tidak berubah |
| Q-P4 | Copy `distinct` sampled P6-005: `≥N · sampled` + tooltip? | **DIRATIFIKASI** — meta `≥N`, detail `≥N · sampled`, tooltip-only |
| Q-P5 | Apply tanpa preview: diizinkan (dengan hint) atau diblokir sampai preview sukses? | **DIRATIFIKASI** — diizinkan; state Run gagal sudah didefinisikan |

Q-P2/Q-P3 mengubah visual FROZEN (`tokens.md`/chip CSS); **keduanya sudah diratifikasi
2026-12-06** dan `tokens.md`/`shell.html` diperbarui di sesi FROZEN.

## 5. Yang **tidak** diklaim addendum ini

- Implementasi UI, engine API baru, perubahan `Operation`/`PivotPlan`/schema.
- Perubahan `tokens.md`/`FROZEN.md` sebelum owner setuju (proposal ada di
  `token-recommendations.md`; file FROZEN tidak disentuh).
- Multi-measure pivot, top-N "Other", sort manual kolom, cross-tab totals, out-of-core.
- Bukti AX/VoiceOver/snapshot native — **rencana** di `a11y-keyboard.md`; bukti wajib di
  P6-010.
- Angka hasil engine nyata; semua angka frame = fixture desain.

## 6. Ringkasan dampak layout (untuk reviewer cepat)

```text
Toolbar  Add Step (native Menu)
           Clean
           Reshape      ← Aggregate · Unpivot · Pivot (BARU)
           Combine
           Output

Inspector Pivot (FROZEN 320 px / 280 px @1100)
  header  Pivot · Reshape · pivot · selected step
  tabs    Config | Preview | Diagnostics
  Config
    banner (unapplied/applied/stale/error)
    concept card (collapsed, FROZEN P5-004)
    Rows            chips 1..n, reorder, add/remove
    Columns from    single column select + type
    Values          measure select + value column (disabled for count(*))
    Output columns  not previewed → emptybox
                    previewed     → table Name/Type + rows×cols + renamed marker
                    wide/error    → banner + table truncated
    NULL disclosure
    validation banner
  footer  Revert | Preview changes | Apply
  Preview tab   KPI input→output + matrix (NULL cells)
  Diagnostics   pivot.* codes + counts
```
