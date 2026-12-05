# DEC-BRIEF-28 — Semantik Pivot (prasyarat `TASK-P6-002`), DRAFT MENUNGGU OWNER

> **Status: DRAFT — belum diratifikasi.** Card `TASK-P6-002` (Pivot engine + schema
> v7) **tidak boleh BUILD** sebelum pemilik memilih opsi di bawah
> (EXECUTION_PROTOCOL §8, TASKS.md §P6). Dokumen ini hanya usulan kontrak; tidak
> ada kode yang diubah.
>
> **Acuan:** Spec §4.7 (Pivot/Unpivot: key + pivot + value + aggregation; warning
> high-cardinality & wide output; validasi duplicate combination), §4.4
> (determinisme), §6.4 (tipe/NULL), dan kontrak `AggregatePlan`/`UnpivotPlan`
> yang sudah FROZEN di P5.

---

## 0. Ringkasan keputusan

| # | Pertanyaan | Rekomendasi | Dampak bila dipilih |
|---|---|---|---|
| D1 | Jumlah kolom key | **1..n** (multi-key), urutan dipertahankan | konsisten dengan Group By aggregate |
| D2 | Urutan kolom turunan | **ascending by value (typed)**, bukan first-appearance | matriks stabil & mudah dibaca; butuh komparator |
| D3 | Nilai pivot NULL | **dibuang** + warning ber-count | tidak ada kolom "null"; data hilang terhitung |
| D4 | Key NULL | **tetap jadi baris** + warning ber-count | sama dengan `aggregate.nullGroupKeys` |
| D5 | Cell kosong | **NULL** (bukan 0/`""`) | tipe nullable; ekspor CSV = kosong |
| D6 | Measure | **tepat satu**; `count(*)` tanpa value column | selalu terdefinisi untuk duplikat |
| D7 | Nama kolom hasil | **teks nilai** (+ `(empty)` untuk `""`) + suffix `_2` | header bersih; tabrakan ditangani |
| D8 | Guardrail | warning > 50 kolom / > 10 jt cell; **error** > 1.000 kolom / > 100 jt cell | mencegah output raksasa |
| D9 | Input kosong / semua pivot NULL | kosong → hasil key-only + info; semua NULL → **error** | tidak silent-drop |
| D10 | Persistensi | **schema v7** + migrasi v6→v7 + backup | sama pola v5/v6 |

---

## D1 — Bentuk operasi & jumlah kolom key

**Usulan model:**

```swift
case pivot(
    keyColumns: [String],
    pivotColumn: String,
    valueColumn: String?,           // nil hanya untuk count(*)
    measure: AggregateMeasure
)
```

**Opsi**
- **A. 1..n key columns (rekomendasi).** Spec §4.7 menyebut "selected key" tunggal,
  tetapi Group By aggregate sudah mendukung 1..n dan semantik pivot = "aggregate
  lalu reshape"; membatasi ke 1 kolom hanya memindahkan batas ke pengguna dan
  memaksa dua model data. Validasi: tidak kosong, tidak duplikat, nama tidak kosong.
- **B. Tepat 1 key column.** Lebih sederhana & paling dekat bunyi spec, tapi
  pivot "sales per region **per year**" jadi mustahil tanpa concat manual.
- **C. 0 key column (matriks total).** Menghasilkan tepat 1 baris; berguna sesekali,
  tetapi menambah kasus khusus (baris tunggal tanpa key) dan tidak diminta spec.

**Rekomendasi A.** Output: key columns dulu (urutan konfigurasi, nama & tipe asli),
lalu kolom turunan. Reasoning: konsisten dengan kontrak aggregate yang sudah
diratifikasi, nol kasus khusus tambahan, dan UI nanti bisa saja menawarkan
"single key" sebagai penyederhanaan tanpa mengubah engine.

## D2 — Urutan kolom turunan (nilai unik kolom pivot)

**Opsi**
- **A. First appearance (urutan baris input).** Paling konsisten dengan aturan
  engine saat ini ("OUTPUT ORDER … Nothing is alphabetized", group rows =
  first-appearance). Tanpa komparator tipe. **Kelemahan:** urutan kolom berubah
  bila upstream diurutkan/difilter ulang; matriks terbaca acak (`region_3,
  region_1, …`), dan untuk kolom tanggal hasilnya tidak kronologis.
- **B. Ascending by value, typed (rekomendasi).** Kolom diurutkan menurut tipe
  kolom pivot: integer/decimal numerik, date/datetime kronologis, boolean
  `false < true`, string leksikografis (case-sensitive, seperti sort preview).
  Nilai unik ⇒ tidak ada tie-break. Biaya: komparator per tipe untuk ≤ 1.000
  nilai — dapat diabaikan. Keuntungan: matriks stabil dan terbaca; output tidak
  berubah hanya karena upstream diurutkan ulang; cache/UX lebih tenang.
- **C. Urut berdasarkan frekuensi (top-N dulu).** "Paling penting di kiri" menarik
  untuk eksplorasi, tetapi tidak deterministik terhadap isi data, sulit dijelaskan,
  dan mengubah urutan saat data berubah.

**Rekomendasi B.** Reasoning: untuk kolom *terkonfigurasi*, urutan = konfigurasi
(tidak ada yang di-alphabetize); untuk kolom *turunan data*, tidak ada urutan
konfigurasi, jadi harus didefinisikan — dan definisi yang paling berguna adalah
terurut, bukan "tergantung urutan baris". Baris tetap first-appearance (D-atas,
sama dengan aggregate). Catatan: bila pemilik memilih A, UI dapat menambah kontrol
"sort columns" nanti tanpa perubahan kontrak engine (cukup flag di operasi).

## D3 — Nilai pivot NULL

**Opsi**
- **A. Dibuang + warning `pivot.nullPivotValues` (count) (rekomendasi).** NULL
  adalah ketiadaan nilai, bukan nilai; memberinya kolom berarti mengarang nama.
  Warning memastikan pengguna tahu berapa baris yang tidak masuk matriks.
- **B. Kolom bernama `null` (atau `(null)`) + suffix bila bentrok.** Tidak ada
  data hilang, tetapi header `null` mudah disalahartikan sebagai teks; dan bila
  ada nilai string `"null"` kolomnya jadi `null_2` — membingungkan.
- **C. Error.** Terlalu keras: satu baris NULL menggagalkan seluruh pivot.

**Rekomendasi A.** Bila **semua** nilai pivot NULL → bukan warning, tetapi error
`pivot.noPivotValues` (D9), karena output hanya berisi key tanpa data.

## D4 — Nilai key NULL

**Opsi**
- **A. Tetap jadi baris sendiri + warning `pivot.nullKeys` (count) (rekomendasi).**
  Persis kontrak `aggregate.nullGroupKeys` (NULL membentuk grup sendiri; `""` nilai
  biasa). Konsisten, tanpa kehilangan baris.
- **B. Buang barisnya + warning.** Konsisten dengan beberapa tools SQL `GROUP BY`,
  tetapi menghilangkan data yang mungkin penting.
- **C. Error.** Tidak proporsional.

**Rekomendasi A.**

## D5 — Cell yang tidak punya baris input

**Opsi**
- **A. NULL (rekomendasi).** Tipe kolom turunan `nullable: true`; ekspor CSV
  menulis kosong; UI menampilkan NULL. Tidak mengarang 0 atau `""`.
- **B. 0 untuk measure numerik, `""` untuk string.** Menyembunyikan "tidak ada
  observasi" dan berbeda dari kontrak aggregate (NULL ≠ 0).
- **C. Error.** Tidak masuk akal untuk matriks renggang.

**Rekomendasi A.**

## D6 — Measure dan duplikat (key, pivot)

**Opsi**
- **A. Tepat satu measure, wajib (rekomendasi).** Duplikat (key, nilai pivot)
  selalu mungkin; satu measure membuat setiap cell terdefinisi dan memakai ulang
  semantik `AggregateMeasure`/`AggregateFunction` (count, count distinct, sum,
  average, min, max, count(*)) termasuk aturan NULL & tipe. `count(*)` tidak butuh
  value column; fungsi lain wajib punya.
- **B. Nol measure = identity, error bila ada duplikat.** Memberi pivot "nilai apa
  adanya" untuk data unik, tetapi menambah dua mode kontrak dan validasi runtime
  yang bergantung data (bukan schema) — lebih sulit diuji & di-cache.
- **C. Banyak measure (satu set kolom per measure).** Menghasilkan nama
  `sum_f1_region_0` dan jumlah kolom × measures; tidak diminta spec dan melipat
  dua sumbu. Tolak untuk Release 1.x.

**Rekomendasi A.** Default UI nanti: `sum` bila value column numerik, `count(*)`
bila teks/kosong (keputusan UI, bukan engine).

## D7 — Penamaan & tipe kolom turunan

**Nama**
- **A. Teks nilai pivot (rekomendasi):** `region_0`, `2024-01`, `true`, `(empty)`
  untuk string kosong. Bila bentrok dengan kolom key atau kolom turunan
  sebelumnya → `_2`, `_3`, … (aturan yang sama dengan aggregate/unpivot). Panjang
  nama tidak dipotong (nilai kategorikal wajar); nilai yang sangat panjang
  didokumentasikan sebagai keterbatasan, bukan dipotong diam-diam.
- **B. Prefiks measure:** `sum_f1_region_0`. Jelas untuk banyak measure, tetapi
  berisik untuk kasus satu measure dan membuat header panjang.
- **C. Hash/ID:** `col_1`, `col_2`. Tidak dapat dibaca; menolak informasi nilai.

**Tipe**
- Semua kolom turunan memakai **tipe keluaran measure** (kontrak aggregate):
  count/count distinct → integer; sum(integer) → integer; sum(decimal) → decimal;
  average → decimal; min/max → tipe value column. `nullable = true` (D5).
- Kolom key mempertahankan tipe & nullability aslinya.

**Diagnostik:** bila ada nama yang perlu suffix, satu warning
`pivot.renamedColumns` (count) — agar pengguna tahu header tidak persis sama
dengan nilai.

## D8 — Guardrail output lebar

Spec §4.7: *"Warn about high-cardinality pivot columns and potential wide
output."* Angka berikut adalah **konstanta kebijakan baru** (A5) dan perlu
diratifikasi bersama brief ini.

**Opsi**
- **A. Hanya warning (tanpa batas keras).** Pivot pada kolom ID unik (mis. 100.000
  nilai) akan mencoba membuat 100.000 kolom → OOM/hang. Tidak aman.
- **B. Warning + batas keras (rekomendasi):**
  - warning `pivot.wideOutput` bila **> 50 kolom** atau **> 10.000.000 cell**
    (10 jt cell ≈ 160 MB pada estimate 16 B/cell — sudah "lebar" untuk UI);
  - error `pivot.tooManyColumns` bila **> 1.000 kolom** (batas sanity UI/CSV);
  - error `pivot.tooManyCells` bila **> 100.000.000 cell** (≈ 1,6 GB pada 16 B/cell,
    > budget 1 GiB dan berisiko OOM sebelum eviction sempat bekerja).
  - Pesan error menyebut angka nyata + saran (filter/sortir kolom pivot, atau
    unpivot/aggregate sebagai gantinya).
- **C. Top-N otomatis (mis. 50 nilai terbanyak, sisanya `Other`).** Ramah untuk
  dashboard, tetapi menggabungkan nilai secara diam-diam — harus jadi fitur UI
  eksplisit, bukan default engine.

**Rekomendasi B.** Reasoning: batas kolom saja tidak cukup (1M baris × 500 kolom ≈
4 GB); batas **cell** menangkap bahaya memori secara langsung. 50/10 jt sebagai
warning dan 1.000/100 jt sebagai error adalah angka kebijakan yang bisa
dipertajam nanti dengan benchmark khusus (bukan klaim hardware).

## D9 — Input kosong vs semua nilai pivot NULL

- **0 baris input** → output 0 baris dengan schema key-only + info
  `pivot.emptyInput` (mengikuti `aggregate.emptyInput`/`unpivot.emptyInput`).
- **Ada baris, tetapi tidak ada satu pun nilai pivot non-NULL** → **error**
  `pivot.noPivotValues` dengan count baris; output key-only tanpa data akan
  menyesatkan.
- Selain itu, hasil selalu: jumlah baris = jumlah kombinasi key unik.

**Opsi alternatif:** semua-NULL → output key-only + warning. **Tolak**: matrix
berisi 0 kolom data mudah disalahartikan sebagai "tidak ada data" padahal ada
baris yang dibuang.

## D10 — Persistensi, schema v7, determinisme & cache

- `Operation.pivot` dan `NodeKind.pivot` adalah kosakata **persisted** → **schema
  v7**: migrasi v6→v7 menulis ulang manifest dan menyimpan backup sibling
  `pre-migration-v6-*` (spec §8.1). Build lama **menolak** paket v7 secara bersih
  lewat gerbang versi (`unsupportedSchemaVersion(found:)`), bukan crash; paket v7
  yang tidak memuat pivot tetap terbuka normal di build baru. Test: round-trip v7
  dengan pivot, v6→v7 backup byte-identik, v6 tanpa pivot terbuka apa adanya,
  v7 tanpa pivot terbaca, dan v7 dibuka build lama → error bersih.
- **Determinisme:** kolom terurut (D2), baris first-appearance, agregasi mengikuti
  urutan input (sama seperti aggregate — penjumlahan Double bergantung urutan,
  sudah didokumentasikan di `AggregatePlan`).
- **Cache signature:** hash operasi (keyColumns, pivotColumn, valueColumn, measure);
  perubahan *nilai* tertangkap oleh fingerprint upstream. Tidak perlu menyertakan
  daftar nilai unik.
- **Plan vs data:** berbeda dari aggregate/unpivot, daftar kolom hasil bergantung
  **data** (nilai unik), bukan hanya schema. Karena itu `PivotPlan` hanya memuat
  validasi struktural + aturan penamaan/tipe; resolusi daftar kolom dilakukan
  executor setelah scan. Planner/preview UI nanti harus menerima daftar nilai unik
  dari engine (bukan menghitung sendiri).

## 11. Peta implementasi (setelah ratifikasi)

| File | Perubahan |
|---|---|
| `Sources/Domain/Models.swift` | `Operation.pivot`, `NodeKind.pivot` (+ Codable) |
| `Sources/Domain/PivotPlan.swift` | **baru** — error, validasi struktural/schema, `derivedColumnName(for:)`, `uniquify`, tipe keluaran |
| `Sources/Execution/PivotExecutor.swift` | **baru** — scan nilai unik (terurut), grouping key, agregasi cell, diagnosa, summary |
| `Sources/Execution/OperationExecutor.swift` | dispatch `.pivot` |
| `Sources/Execution/ExecutionEngine.swift` | kind mapping, cache key, summary passthrough |
| `Sources/WorkspaceUI/*`, `Sources/Learning/*` | **compile-surface saja**: switch `NodeKind`/`Operation` harus exhaustive — stub "Pivot belum tersedia" (UI penuh = card desain terpisah) |
| `Tests/DomainTests/PivotPlanTests.swift` | **baru** — validasi, penamaan, tipe, guard |
| `Tests/ExecutionTests/PivotExecutorTests.swift` | **baru** — nilai/urutan/NULL/duplikat/guard/determinisme |
| `Tests/PersistenceTests/SchemaV7Tests.swift` | **baru** — current=7, round-trip, migrasi + backup |
| `Tests/WorkspaceUITests/*` | update assertion "Add Step = semua NodeKind" (A4 note bila perlu) |

**Estimasi:** 1 card (P6-002) + 1 card UI terpisah; ~30–40 test baru.

## 12. Draft jawaban DEC-BRIEF (untuk decision-log)

```
DEC-BRIEF-28: semantik Pivot (TASK-P6-002)
  Konteks: Operation.pivot + schema v7 perlu kontrak sebelum BUILD; spec §4.7
           hanya menetapkan key/pivot/value/aggregation + warning wide output.
  Keputusan owner:
    D1 key columns = 1..n (A) ;
    D2 urutan kolom = sorted typed (B) ;
    D3 pivot NULL = buang + warning (A) ;
    D4 key NULL = baris sendiri + warning (A) ;
    D5 cell kosong = NULL (A) ;
    D6 measure = tepat satu, count(*) tanpa value (A) ;
    D7 nama = teks nilai + (empty) + suffix (A) ;
    D8 guard = warning >50 kol / >10 jt cell, error >1.000 kol / >100 jt cell (B) ;
    D9 input kosong = info, semua NULL = error ;
    D10 schema v7 + backup (A).
  Acuan Spek: §4.7, §4.4 (determinisme), §6.4 (tipe/NULL), §8.1 (backup migrasi).
  Status: MENUNGGU OWNER.
```

## 13. Pertanyaan yang perlu dijawab owner (default = rekomendasi)

1. **D1**: izinkan **lebih dari satu kolom key**? (A) — atau tepat satu (B).
2. **D2**: kolom pivot **diurutkan menaik per tipe**? (B) — atau first-appearance (A) / frekuensi (C).
3. **D3**: nilai pivot **NULL dibuang** + warning ber-count? (A) — atau kolom `null` (B).
4. **D4**: key **NULL jadi baris** + warning? (A) — atau dibuang (B).
5. **D5**: cell kosong = **NULL**? (A).
6. **D6**: **tepat satu measure**, `count(*)` tanpa value column? (A).
7. **D7**: nama kolom = **teks nilai** (+ `(empty)`, suffix `_2`)? (A) — atau prefiks measure (B).
8. **D8**: guard **warning >50 kolom / >10 jt cell; error >1.000 kolom / >100 jt cell**? (B).
9. **D9**: input 0 baris → info; ada baris tapi semua pivot NULL → **error**? (A).
10. **D10**: **schema v7** + migrasi v6→v7 + backup? (A).
