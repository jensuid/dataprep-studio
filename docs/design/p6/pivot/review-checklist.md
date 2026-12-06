# P6 Pivot UI — Review checklist, decisions & owner sign-off

> **Card:** `TASK-P6-009` · **Status: DRAFT — BUKAN FROZEN.**
> Reviewer independen (§7, sesi/agent berbeda) memakai dokumen ini sebagai rubrik. Tulis
> temuan di `docs/design/p6/pivot-review-round1.md` (file terpisah), **jangan edit artefak**.
> Owner visual sign-off → entri FROZEN addendum di `docs/design/FROZEN.md` (dibuat S2/owner);
> addendum ini tidak mengklaim FROZEN. Setelah FROZEN, card `[UI]` `TASK-P6-010` dibuka.

---

## 1. Keputusan yang diminta direview

### 1.1 Pivot UI (PV1–PV10, PV14–PV15)

| # | Keputusan | Alasan | Alternatif yang ditolak |
|---|---|---|---|
| PV1 | Add Step Reshape `Aggregate · Unpivot · Pivot`; label `Pivot`, ikon `square.grid.3x3` | Satu keluarga reshape; entry point FROZEN | Menu/floating action baru (jalur kedua) |
| PV2 | Inspector urutan Rows → Columns from → Values → Output → NULL → validasi → footer | Mengikuti Aggregate/Unpivot; konfigurasi dulu, konsekuensi data kemudian | Output columns sebelum Values (kolom bergantung measure) |
| PV3 | Output columns memakai **Preview changes** yang ada; tidak ada engine API baru | `previewChanges()` sudah mengeksekusi operasi + result schema; nol kontrak baru | Engine API scan nilai unik (scope engine baru; belum perlu) |
| PV4 | Preview eksplisit; tidak ada auto-preview per keystroke | FROZEN W2/P5-D5; pivot 1M bisa mahal | Auto-preview debounce (melanggar staged config) |
| PV5 | Apply diizinkan setelah validasi struktural walau belum preview; hint "Preview to reveal" | Konsisten dengan step lain; Apply hanya menandai stale | Blokir Apply sampai preview (gerbang baru, beda dari operasi lain) |
| PV6 | Kolom turunan mengikuti urutan engine (sorted by value); tanpa kontrol sort v1 | DEC-BRIEF-28 D2 | Sort picker (kontrak engine baru) |
| PV7 | Tepat satu measure; `count(*)` = `All rows` | D6 | Multi-measure (nama kolom kompleks) |
| PV8 | Warning >50 kolom/10 jt cell = banner kuning + Apply enabled; error >1.000 kolom/100 jt cell = banner merah + Apply disabled | D8/D9 | Semua error (terlalu keras untuk 51 kolom); warning saja (output raksasa lolos) |
| PV9 | NULL: key NULL baris sendiri, pivot NULL dibuang, cell kosong NULL; disclosure + Diagnostics | D3/D4/D5; pola FROZEN | Banner per baris (berisik); NULL sebagai 0/`""` (menyesatkan) |
| PV10 | Nama bentrok → suffix `_2` + marker + warning, bukan error | D7 (nama dihitung engine, bukan diketik) | Error (memblokir pivot yang sah) |
| PV14 | Output columns = daftar nama/tipe, bukan matriks data | Matriks milik Preview; Config tidak menduplikasi grid | Matrix mini di Config (lebar 320 px) |
| PV15 | 1100×700: inspector 280/sidebar 200, tabel scroll, footer tetap | FROZEN P1/P3 | Panel/tab baru |
| PV-P5 | Apply tanpa preview (Q-P5) diizinkan dengan hint | Konsistensi staged pattern | Blokir (lihat PV5) |
| PV16 | Preview basi setelah edit: outcome dibuang/ditandai; tabel lama tidak tampil | B6; `updateDraft` belum menginvalidasi `previewOutcome` |
| PV17 | Run gagal punya state (node `failed`, Diagnostics `operation.invalidConfiguration`) | Q-P5 memungkinkan limit baru muncul saat Run |
| PV18 | Error engine melewati presentation adapter (prefix/angka/label) dengan test strings | Copy verbatim tidak mungkin tanpa itu |
| PV19 | Reorder Rows = Move up/down + `⌘↑`/`⌘↓`, target ≥24×24 | Tidak ada drag-only a11y path |

### 1.2 Q1 — warna/ikon node

| # | Keputusan | Alasan |
|---|---|---|
| PV11 | Aggregate slate, Unpivot plum, Pivot sage; calculated field netral | Tiga hue reshape ≥3:1 non-teks, saling berbeda; calc bukan reshape (detail `token-recommendations.md`) |

### 1.3 N-15 — chip idle di baris terpilih

| # | Keputusan | Alasan |
|---|---|---|
| PV12 | Chip status opaque `surface-elevated` + border | Menghapus komposisi ganda: idle 3,86 → 5,90 dark; 4,52 → 6,35 light; tanpa ubah nilai token |

### 1.4 P6-005 — copy `distinct` sampled

| # | Keputusan | Alasan |
|---|---|---|
| PV13 | `distinct ≥N · sampled` + tooltip lower bound; full tidak berubah | DEC-BRIEF-27 R3; copy-only |

---

## 2. Blocking — reviewer harus FAIL bila salah satu

| ID | Cek | Cara membuktikan |
|---|---|---|
| B1 | **Tidak ada token/warna/ukuran baru di frame** selain proposal Q1 yang ditandai PENDING; frame memakai CSS FROZEN (11/12/13/16; 18/20 hanya judul dokumen) | Diff `<style>` vs `docs/design/p5/wireframes.html`; cari hex/rgba/font-size di luar FROZEN + block proposal |
| B2 | **FROZEN Workspace tidak didesain ulang**: shell, canvas, inspector tabs, footer, preview grid, Add Data/Export tidak berubah; Pivot hanya menambah node+inspector | Diff markup vs `docs/design/workspace/wireframes.html`; state FROZEN dirujuk, bukan digambar ulang |
| B3 | Setiap state di `state-inventory.md` punya **trigger nyata + bukti** (frame/crop/prototype/reference FROZEN); ID di frame = ID inventory | Cocokkan `PV-01…PV-05`, `PV-R/C/V/O/P/D/L`, `PV-X1…X4` dengan lampiran; state tag frame (WF-06→PV-O5, WF-07→PV-L10, WF-08→PV-L9) harus ada barisnya |
| B4 | **Copy sesuai engine nyata** — `pivot.*`, limit 50/10 jt/1.000/100 jt, `(empty)`, suffix `_2`, sorted-by-value, NULL rules | Bandingkan `pivot-copy.md` §4–§7 dengan `PivotPlan.swift`/`PivotExecutor.swift`/`p6-002-pivot.md` §2 |
| B5 | **Tidak ada kontrol palsu**: tidak ada multi-measure, sort picker, top-N, engine API scan; value column hilang saat `count(*)`; tidak ada entry point Pivot selain Add Step | Inspeksi wireframes/prototype |
| B6 | **Output columns jujur**: "Not previewed" sebelum scan; setelah preview menampilkan tabel final; error/wide sesuai D8; tidak ada angka karangan | Prototype: pilih `order_id` (error) dan `coupon_code` (wide); bandingkan copy |
| B7 | **Apply disabled saat error struktural/limit keras; enabled saat warning** — tidak ada tombol yang berpura-pura | WF-06 + CROP-PV1 (D wide vs E error vs F cell limit) |
| B8 | **NULL/tipe/nama tidak disalahartikan**: cell kosong NULL (bukan 0/`""`); key NULL baris sendiri; pivot NULL dibuang; rename bukan error | CROP-PV1/2 + copy disclosure |
| B9 | **Tidak ada klaim bukti native / hasil engine nyata**: frame angka = fixture desain; AX/snapshot = kewajiban P6-010 | Cari "PASS/bukti native"; meta README |
| B10 | **Q1/N-15/P6-005 dipisahkan sebagai proposal**: `tokens.md`/`FROZEN.md` tidak disentuh; keputusan owner eksplisit; kontras terukur; klaim FROZEN 4,93 vs 3,86 direkonsiliasi | Grep artefak; cek `token-recommendations.md` §1.1/§2.1/§2.2 dan `explore-distinct-addendum.md` §2 |

---

## 3. Major — reviewer menilai bobot

| ID | Cek |
|---|---|
| M1 | Alur golden path dapat diselesaikan tanpa menebak: Add Step → Rows → Columns from → Values → Preview → Apply → Run |
| M2 | Output columns "not previewed" cukup jelas sehingga pengguna tidak mengira pivot gagal |
| M3 | Guardrail 50/1.000 kolom dapat dipahami sebelum Apply (bukan hanya saat Run) |
| M4 | Matriks Preview terbaca pada 320/280 px (header + key + NULL) tanpa scroll horizontal yang menyembunyikan identitas baris |
| M5 | Warning/rename/NULL ditemukan di Diagnostics tanpa mengubah badge/status FROZEN |
| M6 | Add Step grouping dan label konsisten dengan P5 (Reshape), tidak menggeser grup lain |
| M7 | Q1/N-15 tidak mengubah makna warna sebagai satu-satunya penanda; ikon+label tetap ada |
| M8 | P6-005 copy tidak mengubah layout Explore; `≥` hanya sampled |
| M9 | Prototype jujur: interaksi yang belum ada di kode diberi label "design simulation", bukan hasil engine |
| M10 | Bukti yang diminta P6-010 cukup spesifik (AX/snapshot/keyboard/verify) |

---

## 4. Owner questions (dibundel)

| # | Pertanyaan | Rekomendasi | Bila ditolak |
|---|---|---|---|
| Q-P1 | Output columns via Preview changes (tanpa API baru) | **Ya** | Tambah card engine API + revisi PV3 |
| Q-P2 | Q1: slate/plum/sage + calc netral | **Ya** | Semua netral; Q1 tetap backlog |
| Q-P3 | N-15: chip status opaque | **Ya** | Chip lama; N-15 tetap backlog, jangan klaim AA |
| Q-P4 | P6-005 `≥N · sampled` | **Ya** | Copy lama; lower bound tidak diklaim |
| Q-P5 | Apply tanpa preview | **Ya** | Blokir Apply sampai preview (revisi PV5 + copy) |

---

## 5. Bukti yang wajib saat `[UI]` P6-010

1. `verify.sh` hijau (baseline ≥ **654/654**; schema v8).
2. AX tree native: Pivot di Add Step, seluruh kontrol inspector, output table/matrix,
   `NULL`/`""`, tanpa stop kosong (detail `a11y-keyboard.md` §7).
3. Snapshot PNG light+dark 1280×820 + 1100×700: empty, configured, previewed, result,
   error, wide; node Pivot; chip N-15 (bila disetujui).
4. Keyboard walkthrough terdokumentasi (tanpa mouse, fokus kembali).
5. Test model/UI: Add Step menawarkan Pivot; draft validasi; output schema dari preview;
   error limit memetakan copy; **preview basi setelah edit**; **run gagal**; `All rows`
   statis; multi-key 12×5; apply/revert/run; save/open **v8**.
6. Regresi FROZEN: step lain, canvas, Explore tidak berubah; snapshot pembanding.
7. Bila Q1 disetujui: `tokens.md` + `FROZEN.md` diperbarui **sebelum** implementasi warna;
   bila N-15 disetujui: aturan chip di `shell.html`/FROZEN diperbarui dengan pengukuran.

---

## 6. Bukti desain yang sudah ada (untuk reviewer)

| Artefak | Isi |
|---|---|
| `wireframes.html` | WF-01…WF-08 + CROP-PV1 (7 state) + CROP-PV2 (6 state) + CROP-PV3/PV4 (light/dark, 1280/1100) |
| `prototype.html` | Interaktif: Add Step, empty→configured→preview→result, 3 pivot kolom, tab, theme |
| `state-inventory.md` | PV-01…PV-L12 + PV-X1…X4 |
| `pivot-copy.md` | Copy verbatim + engine mapping |
| `a11y-keyboard.md` | Focus order, key map, AX, announcement, bukti |
| `token-recommendations.md` | Q1 + N-15 + pengukuran |
| `explore-distinct-addendum.md` | P6-005 copy-only |
