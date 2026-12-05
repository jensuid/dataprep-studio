# DEC-BRIEF-27 — Paket jawaban & rekomendasi (**DIRATIFIKASI OWNER 2026-12-05**)

> **Status: DIRATIFIKASI — owner menyetujui seluruh rekomendasi (2026-12-05).**
> Keputusan tercatat di `docs/plan/decision-log.md`; R1 dan guard interim R4
> diimplementasikan di `TASK-P6-003` (verify 537/537); sisanya menjadi card
> `P6-004`…`P6-007` (`docs/implementation/TASKS.md` §P6) — lihat §8.
> **Bukti:** `docs/phase-6/data-engine-benchmarks.md` (host 2012 Intel i5-3210M,
> release, `p6-bench-v2`) + raw run di `spikes/benchmarks/`.

---

## 0. Ringkasan satu halaman

| # | Pertanyaan | Rekomendasi (DISETUJUI) | Ubah kode? | Bergantung hardware? |
|---|---|---|---|---|
| R1 | Default memory budget 256 MB | **1.024 MB fixed** (Opsi A) | ya, 1 baris + 1 test | tidak (memory) |
| R2 | Profiling 100k / 10k | **pertahankan** (Opsi A) | tidak | tidak |
| R3 | `distinct` dari sample | **tandai lower bound `≥`** (Opsi B) | ya, copy ExploreUI (review C5) | tidak |
| R4 | Preflight JSON | **interim: jangan `proceed`**; card: parse record + floor 8× (Opsi C lalu A+B) | ya, card terpisah | tidak (memory) |
| R5 | Target Spek §9.2 (preview <1 s) | **revisi target + pisahkan paging vs full scan** (Opsi B) | dokumen Spek | **ya (waktu)** |
| R6 | "Budget = kebutuhan RAM" | **jangan**; tambah estimasi **peak** di preflight (Opsi B) | ya, card R4 | tidak |
| R7 | Angka absolut & envelope 1M | ratifikasi rasio sekarang; **arm64 di-skip** (§9.3 "where available") → **gate `TASK-P6-008`** | tidak | **ya (waktu)** |

**Prinsip pemisahan yang saya pakai:** *memory facts* (footprint, eviction) tidak
bergantung hardware — angka byte sama di mesin mana pun untuk data yang sama.
*Time facts* bergantung hardware. Jadi **R1/R2/R3/R4/R6 aman diratifikasi
sekarang**. **R5/R7** menunggu angka arm64 — tetapi **arm64 di-skip 2026-12-05**
(hardware tidak tersedia; Spec §9.3 hanya meminta "where available"), sehingga
validasi arm64 menjadi **release gate `TASK-P6-008`**, bukan langkah sekarang.

---

## R1 — Default memory budget: 256 MB → ?

### Konteks (terukur)

| Dataset | Estimate engine | Resident nyata | Peak import |
|---|---:|---:|---:|
| 1M × 12 CSV | 457,6 MiB | **850,3 MiB** (1,86×) | 2.680 MiB (3,15× resident) |
| 1M × 12 JSON | 440,1 MiB | **1.806 MiB** (4,10×) | 2.255 MiB |
| 100k × 12 CSV | 45,3 MiB | 98,9 MiB (2,18×) | 273 MiB |

Eviction dihitung dari **estimate**, bukan RSS. Konsekuensinya penting: budget
1 GiB berarti proses boleh memakai **≈1,9 GiB resident** untuk dataset 1M CSV —
bukan 1 GiB.

**Muatan yang realistis diukur dalam satuan estimate** (1M CSV = 458):

| Budget | 1M source | + hasil unpivot (estimate >128 MiB; real +264) | + hasil join (real +42) + 100k (45) | Setara resident nyata |
|---|---:|---|---|---:|
| **256 MB (kini)** | ya | **tidak** (langsung evict; ini yang membuat v1 `datasetEvicted`) | tidak | ~475 MiB |
| 512 MB | ya | **tidak** (458+>128 > 512) | tidak | ~950 MiB |
| **1.024 MB** | ya | **ya** | **ya** (633 < 1024) | **~1,9 GiB** |
| 2.048 MB | ya | ya | ya | ~3,8 GiB |

### Opsi

**A. Fixed 1.024 MB** (rekomendasi).
- Efek: satu project 1M CSV dapat memegang source + dua hasil turunan tanpa
  eviction; 100k project sama sekali tidak terpengaruh (est 45).
- Biaya: 1 baris di `DataEngine.init` + 1 test default + catatan di Spek/UX.
  Test yang ada sudah memakai budget eksplisit (32/64 MiB), jadi blast radius
  kecil.
- Risiko: di Mac 8 GB, 1 GiB budget ≈ 1,9 GiB resident untuk project 1M, dan
  import 1M tetap butuh peak ~2,7 GiB (peak **tidak** dikendalikan budget).

**B. Adaptive `clamp(physicalMemory/16, 256 MB, 2 GB)`.**
- Efek: 8 GB → 512 MB, 16 GB → 1 GiB, 32 GB → 2 GiB.
- Plus: mesin kecil tidak dipaksa memegang 1 GiB.
- Minus: perilaku bergantung hardware → QA/benchmark harus matrix 8/16/32 GB;
  dan karena estimate meleset 1,86–4,10×, "adaptif" berarti menggandakan
  ketidakpastian (salah estimate × RAM berbeda). Tidak bisa divalidasi di sesi
  ini (satu mesin).

**C. 512 MB (kompromi).**
- Plus: hampir cukup untuk 1M CSV saja.
- Minus: **meng-evict source saat preview unpivot** (458 + >128 > 512) — persis
  workflow yang baru dikirim di P5. Tidak menyelesaikan masalah.

**D. Tetap 256 MB + larang full-load dataset > 256 MB estimate.**
- Plus: paling hemat RAM.
- Minus: membatalkan janji "in-memory 1M" (P2/DPS-DEC-12: in-memory dulu,
  benchmark sebelum klaim kapasitas); setiap 1M langsung jatuh ke
  preview/reload (reload 100k = 14,5 s; 1M = 219 s) → tidak bisa dipakai.

### Rekomendasi: **A (1.024 MB)**, dengan setting pengguna sebagai card terpisah

**Reasoning:**
1. Default harus memuat **dataset headline produk** (1M) plus minimal satu hasil
   turunan; 512 MB gagal pada kasus unpivot yang sudah ada.
2. Budget dihitung dari estimate, jadi angka yang benar untuk default adalah
   angka estimate (633 MB kebutuhan tipikal) + headroom → 1 GiB. Menyetel
   berdasarkan RSS terukur (850) akan over-provision 1,9× dalam satuan estimate.
3. Adaptive (B) terdengar pintar tetapi **tidak dapat dibuktikan** sekarang dan
   mencampur dua sumber ketidakpastian (estimate error + RAM hardware). Ia jadi
   masuk akal **setelah** estimator dikalibrasi (R4/R6) dan ada matrix hardware.
4. Setting pengguna (512 MB/1 GiB/2 GiB/4 GiB) adalah UI/design slice; jangan
   campur dengan perubahan default. Untuk 1M JSON, dokumentasikan preset 2 GiB
   (estimate 440 menyembunyikan footprint 1,8 GiB — lihat R6).
5. `DataEngine` dibuat di dua tempat (`WorkspaceModel`, `ExploreModel`) dengan
   `DataEngine()` default → satu perubahan meng-cover aplikasi; snapshot/test
   runner memakai budget eksplisit dan tidak terpengaruh.

**Validasi yang harus menyertai implementasi:** test `DataEngine().memoryStatus()
.budgetBytes == 1 GiB`; test bahwa 1M CSV + satu hasil turunan **tidak** evict
pada budget baru; test bahwa forced 96 MB tetap evict (regresi
`evict-reload`).

---

## R2 — Profiling `quickRowThreshold = 100.000`, `quickSampleSize = 10.000`

### Konteks (terukur)
- 1M: quick (sample 9.999) **0,090 s** vs full **16,27 s** → **~180×**.
- 100k: quick = **exact scan** (0,684 s) = full (0,680 s), karena `rows >
  threshold` bernilai false tepat di 100k.
- Akurasi sample 10k di 1M: min/max dalam **0,02 % span**; `missing%` tidak
  teruji (fixture tanpa NULL); `distinct` deficit **99 %** di kolom unik (R3).

### Opsi
**A. Pertahankan 100k/10k** (rekomendasi). Biaya satu-satunya: 0,68 s exact scan
saat import 100k (≈5 % dari import 14,2 s), dan label "quick" di 100k berarti
exact.
**B. Boundary inklusif (`>=`)**: 100k jadi sampled (~0,05 s). Membeli 0,6 s
dengan kehilangan profil exact pada dataset medium yang paling umum; sekaligus
memperluas paparan isu `distinct` (R3) ke 100k, yang sekarang masih exact.
**C. Naikkan sample ke 20k**: distinct tetap deficit ~98 % di 1M (tidak
menyelesaikan R3), biaya quick naik 2× (masih kecil). Tidak ada manfaat
keputusan.
**D. Turunkan threshold ke 50k**: varian B dengan dampak lebih luas; tanpa bukti.

### Rekomendasi: **A — jangan ubah**

**Reasoning:** perubahan ini hanya membeli ~0,6 s satu kali per import, sementara
harganya adalah kehilangan profil **exact** tepat pada ukuran data di mana
exact masih murah — dan itu justru kualitas yang dijaga gate B-02 (sampled
tidak boleh menyamar exact). Isu yang benar-benar penting dari profiling adalah
**semantik `distinct`** (R3), bukan threshold. Kalau nanti import 100k terasa
lambat, ukur dulu kontribusi profiling-nya (saat ini 0,68 dari 14,2 s = 4,8 %);
optimasi import adalah card lain.

---

## R3 — `distinct` dari sample: angka 10.000 untuk populasi 1.000.000

### Konteks
- 1M, sample 10.000: `distinct_deficit` **0,9900** untuk `id`, `name`, `text`,
  `f1`, `f2`; 0,3672 untuk `score` (100 nilai unik); **0** untuk kolom
  low-cardinality (`v1`, `v2`, `region`, `status`, `flag`).
- Artinya: satu dari 10 nilai unik masih terlihat semua, tetapi kolom unik
  dilaporkan 10.000 padahal 1.000.000 — error 99 %, bukan "sample noise".
- **Kondisi UI sekarang** (`Sources/ExploreUI/Formatting.swift:583`):
  `distinctText` sudah menampilkan `"10.000 · sample"`, dan header inspector
  menampilkan `(sample)` pada segmen tipe. Jadi basis sudah diungkapkan, tetapi
  angkanya tetap terbaca sebagai **jumlah**, bukan **batas bawah**.

### Opsi
**A. Biarkan copy sekarang** ("· sample"). Jujur soal basis, tetapi tetap
menyesatkan soal besaran; pengguna bisa mengira 10k adalah jumlah sebenarnya.
**B. Tandai lower bound** (rekomendasi): `≥10.000 · sampled`, tooltip
`sample 10.000 of 1.000.000 rows`; untuk kolom yang sample-nya memuat semua nilai
(`distinct < sampleRows`), tetap boleh tampil tanpa `≥` bila engine bisa
memastikan — minimal secara copy: `10.000+ · sampled`.
**C. Sembunyikan `distinct` saat sampled** (`—` + "not available in sampled
profile"). Paling aman, tetapi menghilangkan informasi yang berguna untuk kolom
low-cardinality (yang justru akurat).
**D. Hitung distinct exact di quick mode.** Ditolak: satu set 1M nilai per kolom
≈ biaya full scan (16 s), membatalkan alasan quick ada.
**E. Estimator statistik (HLL).** Algoritma baru, butuh akurasi/ukuran/uji
sendiri; di luar cakupan P6 dan tanpa bukti.

### Rekomendasi: **B — `≥` + tooltip, copy-only**

**Reasoning:** `≥10.000` adalah pernyataan yang **selalu benar** (sample tidak
mungkin melihat lebih banyak nilai daripada populasi), nol perubahan engine, dan
mempertahankan informasi untuk kolom low-cardinality yang akurat. Opsi C lebih
aman tetapi membuang sinyal; D/E terlalu mahal untuk manfaatnya. Karena ini
copy/layout di layar Explore yang sudah FROZEN (C5), perubahan tetap butuh
review desain kecil (addendum copy), bukan implementasi bebas.

---

## R4 — Preflight JSON: kenapa `proceed` salah, dan apa yang harus diperbaiki

### Akar masalah (dibaca dari kode, bukan dugaan)
`JSONImport.sniff` untuk file **> 1 MiB** mengembalikan **konstanta**:

```swift
columnCount: 1,
sampleRecordCount: max(1, min(fileSize, 128*1024) / 128)   // = 1.024 selalu
```

- `avgRowBytes = sampleBytes / sampleRecordCount = 128 B` **selalu**, padahal
  fixture nyata ~203 B/baris → `rows = fileSize/128` → **+58,6 %**.
- `columnCount = 1` padahal 12 → estimate resident dikali 1/12.
- Hasil: `estimatedResident = 1,59 jt × 1 × 16 + 194 MB = 218 MB` untuk dataset
  yang nyata **1.806 MB**; `fits_budget(256MB)` → **true** → **`proceed`**.

Catatan samping (backlog, bukan R4): file JSON ≤ 1 MiB **di-parse penuh** oleh
sniff lalu di-parse lagi saat import — preflight kecil = kerja ganda.

### Opsi
**A. Parse objek lengkap pertama dari prefix ~1 MiB** (bukan 128 KiB tetap):
dapat `columnCount` dan `avgRowBytes` sebenarnya → rows akurat ±beberapa %.
**B. Floor berbasis ukuran file:** `estimate = max(rows×cols×16 + fileSize,
8 × fileSize)`. Validasi tiga titik: CSV 1M **8,0×**, JSON 1M **9,3×**, CSV
100k **9,6×** — floor 8× membuat estimasi *under* paling banyak ~15 % (aman
sebagai advisory), dan langsung memperbaiki kelas error 8,3×.
**C. Interim: JSON > 1 MiB tidak boleh `proceed`** sampai A/B mendarat
(wajib `previewFirst`).
**D. Selalu `previewFirst` untuk JSON.** Blunt: JSON 5 MB yang aman tetap
dihukum.

### Rekomendasi: **C sekarang (interim, 1 baris), lalu A+B dalam satu card**

**Reasoning:** error-nya bukan noise 10–20 % yang bisa ditoleransi, tetapi
**8,3×** pada keputusan yang mengizinkan load penuh — jadi interim C murah dan
wajib. Perbaikan sebenarnya butuh dua hal yang berbeda: **kolom** (A; juga
dipakai copy UI "12 columns") dan **faktor resident** (B; kolom di CSV sudah
benar tetapi estimasinya tetap 2,8× under). Floor 8× dipilih (bukan 9,3× rata-rata)
supaya tetap under-estimate → tidak menakut-nakuti; dengan A, sisa error turun ke
~10–15 %. Karena ini mengubah perilaku, ia **card terpisah** dan harus diuji
dengan fixture 1M JSON + satu fixture kecil (jalur ≤1 MiB).

---

## R5 — Target Spec §9.2 "simple operation preview < 1 s pada 100k × 20"

### Konteks (terukur, 100k × 12 — bukan 20 kolom)
- Paging: **11–25 ms** (target tercapai).
- Filter+sort full scan: **1,28 s** (target 1 s — **gagal ~28 %**; pada 20 kolom
  ekstrapolasi ~1,7 s).
- Aggregate: **0,72 s** (tercapai).
- 1M: filter+sort **22,5 s**, paging 17–21 ms.
- Spec sendiri: *"Targets MUST be refined after a benchmark baseline is
  established."*

### Opsi
**A. Pertahankan 1 s + card optimasi.** Jujur secara aspirasi, tetapi
menghasilkan status "target tidak tercapai" permanen sampai optimasi mendarat;
optimasi preview (predicate/sort pushdown, hindari konversi String per baris)
adalah slice tersendiri dengan risiko regresi.
**B. Revisi target sekarang** (rekomendasi): pisahkan **interactive** (paging,
cached, <200 ms) dari **bounded full scan** (filter/sort/aggregate: <2 s pada
100k × 20, dengan progress + cancel), dan pertahankan 1 s sebagai **stretch**.
**C. Diamkan.** Target tetap tertulis tetapi tidak terpenuhi → sinyal palsu di
gate berikutnya.

### Rekomendasi: **B**, plus card optimasi (stretch 1 s) di backlog

**Reasoning:** target 1 s ditulis **sebelum** ada baseline, dan Spec sendiri
memerintahkan refinement setelah baseline. Yang penting bagi pengguna bukan
angka 1 s, melainkan **apa yang terjadi saat menunggu**: paging instan, operasi
full-scan butuh progress + cancel (sudah ada). Menulis target yang tidak bisa
dicapai hardware referensi membuat gate berikutnya memerah tanpa manfaat.
Optimasi tetap layak dikerjakan (ia memperbaiki pengalaman nyata), tetapi
sebagai card dengan DoD sendiri, bukan sebagai syarat ratifikasi default.

---

## R6 — Budget ≠ "kebutuhan RAM file"

### Konteks
- Peak / resident: CSV 1M **3,15×** (2.680 vs 850), JSON 1M **1,25×**, 100k
  **2,76×**.
- Budget hanya mengatur **eviction** (estimate), bukan admission/peak. Import
  tidak streaming: teks + records + source frame + typed frame hidup bersamaan.

### Opsi
**A. Budget tetap policy-only + peringatan copy** bahwa "budget bukan RAM".
**B. Tambah estimasi `peak` di preflight** (rekomendasi): `resident` + `peak ≈
3× resident (CSV) / 1,3× (JSON)`, dibandingkan dengan **free RAM** (bukan
budget), plus rekomendasi `previewFirst` bila peak > free RAM.
**C. Tidak melakukan apa-apa.** Risiko: UI/dukungan menjanjikan "file muat"
berdasarkan budget.

### Rekomendasi: **B**, digabung ke card preflight (R4)

**Reasoning:** satu card, satu pass, satu set test. Pengguna bertanya "apakah
file ini muat?" — jawabannya peak, bukan angka eviction. Menggabungkan juga
mencegah dua perubahan preflight yang saling bertabrakan.

---

## R7 — Hardware, angka absolut, dan envelope 1M

### Konteks
- Host: MacBook Pro 2012, i5-3210M (2 core/4 thread), 16 GB → angka waktu **lower
  bound**; memory **tidak** bergantung host.
- Spec §9.3: Intel dan Apple Silicon **"where available"**; hanya Intel lama tersedia → arm64 di-skip 2026-12-05 (gate `TASK-P6-008`).
- Envelope 1M: import terbaik 219 s (CSV) / 966 s (JSON); 1M filter+sort 22,5 s;
  unpivot 43 s. Bahkan dengan asumsi Apple Silicon 10× lebih cepat: import ±22 s,
  filter+sort ±2 s — **tetap bukan interaktif**.

### Opsi
**A. Re-run di Apple Silicon sebelum meratifikasi target waktu** (rekomendasi — **ditolak karena hardware tidak tersedia**; Spec §9.3 hanya mewajibkan "where available").
**B. Ratifikasi rasio/perilaku sekarang, tahan angka absolut** (rekomendasi,
dijalankan bersamaan dengan A).
**C. Ekstrapolasi "Apple Silicon kira-kira 10×"** — ditolak: tidak ada bukti,
dan justru melanggar aturan coding agent #11 ("Do not claim a performance
target is met without benchmark output").

### Rekomendasi: **B sekarang + A sebagai langkah berikutnya**

**Reasoning:** keputusan yang lahir dari **memori** (R1/R3/R4/R6) tidak berubah
di mesin lain — aman diratifikasi hari ini. Keputusan yang lahir dari **waktu**
(R5, envelope) menunggu baseline arm64 yang di-defer ke gate `TASK-P6-008`. Envelope 1M sebaiknya
diputuskan sebagai **aksi batch** (previewFirst default, full load = konfirmasi +
progress + cancel), bukan sebagai janji interaktif — dan itu keputusan produk,
bukan hasil benchmark.

---

## 8. Jika semua rekomendasi diterima — dampak & urutan kerja

| Langkah | Isi | Ketergantungan |
|---|---|---|
| **Ratifikasi** | R1, R2, R3, R4 (interim), R6 | tidak ada |
| **Card A — Preflight estimator** | JSON: parse objek lengkap (A) + floor 8× file size (B) + estimasi peak vs free RAM (R6); test 1M JSON + file kecil; interim C dihapus setelah lulus | tidak bergantung Pivot |
| **Card B — Explore copy** | `≥` + tooltip untuk `distinct` sampled; addendum copy/design review (C5); test copy | butuh review desain |
| **Card C — Optimasi preview** | pushdown filter/sort, hindari materialisasi String per baris; DoD: 100k×20 filter+sort < 1 s (stretch) | setelah Pivot (P6-002) |
| **Izin ubah default** | `DataEngine` default 1 GiB + test + catatan Spek §5.6 | ratifikasi R1 |
| **Tunda** | R5 angka target & envelope: finalkan setelah gate arm64 (`TASK-P6-008`) | hardware |

**Tidak diblokir:** `TASK-P6-002` (Pivot) tetap bisa berjalan paralel dengan
Card A/B karena tidak menyentuh engine import/preflight maupun copy Explore
Pivot belum ada.

---

## 9. Yang TIDAK direkomendasikan (dan alasannya)

| Ditolak | Alasan |
|---|---|
| Adaptive budget sekarang (R1-B) | butuh matrix 8/16/32 GB + estimator yang sudah dikalibrasi; mencampur dua ketidakpastian |
| 512 MB sebagai kompromi | meng-evict source saat preview unpivot (458 + >128 estimate) |
| Tetap 256 MB + larang full load | membatalkan janji in-memory 1M; reload 1M = 219 s |
| `distinct` exact di quick mode | set 1M nilai/kolom ≈ biaya full scan |
| Sembunyikan `distinct` sampled | membuang informasi yang akurat untuk kolom low-cardinality |
| `always previewFirst` untuk JSON | menghukum file JSON kecil yang aman |
| Naikkan sample 10k → 20k | distinct tetap ~98 % deficit; tidak menyelesaikan masalah |
| Ekstrapolasi waktu ke Apple Silicon | melanggar aturan #11; tidak ada bukti |

---

## 10. Risiko keputusan & cara memvalidasi

| Keputusan | Risiko | Mitigasi / validasi |
|---|---|---|
| R1 1 GiB | tekanan memori di Mac 8 GB (1,9 GiB resident + peak 2,7 GiB) | uji project 1M di mesin 8 GB sebelum rilis; preflight peak vs free RAM (R6); setting pengguna |
| R2 tetap | import 100k terasa 0,68 s lebih lambat | ukur kontribusi profiling saat import; optimasi card bila perlu |
| R3 `≥` | churn copy/design | copy-only, review C5, test string |
| R4 floor 8× | over-warning pada JSON padat/numerik | advisory saja + validasi 3 fixture + 1 wide; angka bisa dinaikkan setelah data baru |
| R5 revisi target | menurunkan standar | pertahankan 1 s sebagai stretch + card optimasi dengan DoD |
| R7 tunda angka | keputusan setengah jadi | hanya R5/envelope yang ditunda; R1/R3/R4/R6 jalan sekarang |

---

## 11. Draft jawaban DEC-BRIEF (siap ditempel setelah owner memilih)

```
DEC-BRIEF-27: benchmark-derived defaults (budget / profiling / preflight)
  Konteks: TASK-P6-001-BENCH mengukur 1M row di release build
           (host 2012 Intel i5-3210M; memory hardware-independent,
           waktu = lower bound).
  Keputusan owner (2026-12-05, semua disetujui):
                   R1 = A (1.024 MB fixed) ; R2 = A (100k/10k tetap) ;
                   R3 = B (distinct sampled = lower bound) ;
                   R4 = C sekarang (interim no-proceed) + card A+B ;
                   R5 = B (revisi target, 1 s stretch) ;
                   R6 = B (estimasi peak di preflight) ;
                   R7 = B sekarang (arm64 di-skip; gate P6-008).
  Acuan Spek: §5.6 (budget bukan RAM ceiling), §4.2 (preflight),
              §4.3 (profiling), §9.2 (target + "refine after baseline"),
              §9.3 (dataset + hardware), aturan coding agent #11 (no claim tanpa benchmark).
  Status: DIRATIFIKASI OWNER 2026-12-05 → tercatat di docs/plan/decision-log.md.
```

**Tujuh pertanyaan yang perlu dijawab owner** (default = rekomendasi):

1. R1: default budget **1.024 MB**? (A) — atau adaptive (B) / 512 MB (C) / tetap (D).
2. R2: profiling **100k/10k tetap**? (A) — atau boundary `>=` (B) / sample 20k (C).
3. R3: `distinct` sampled ditandai **`≥` + tooltip**? (B) — atau biarkan (A) / sembunyikan (C).
4. R4: **interim no-`proceed` sekarang** + card perbaikan (C→A+B)? — atau tunggu card (A+B saja) / always previewFirst (D).
5. R5: **revisi target** (paging <200 ms; full scan <2 s @100k×20; 1 s stretch)? (B) — atau pertahankan 1 s + optimasi (A).
6. R6: tambah **estimasi peak** di preflight? (B) — atau copy warning saja (A).
7. R7: **ratifikasi memory-derived sekarang**, arm64 di-skip (hardware tidak tersedia) dan validasi arm64 jadi release gate? (B) — atau tunda semua.
