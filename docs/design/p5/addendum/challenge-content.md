# P5 addendum — Challenge content & validator contract

> **Card:** `TASK-P5-DESIGN-2` (addendum untuk `TASK-P5-006`) · **Status: DRAFT — BUKAN FROZEN.**
> Tiga challenge kurasi sesuai Spek §7.3. Validator menilai **hasil output**, bukan urutan klik.
> Semua copy UI English; narasi dokumen ini Indonesian.
> Angka C1/C2 dihitung dari fixture Phase 0; C3 adalah **design data** (lihat Q-C1 di README).

---

## 1. Kontrak validator (berlaku untuk ketiga challenge)

### 1.1 Yang dinilai

Validator menerima:

1. **Captured result**: `ExecutionTable` + `[ColumnSpec]` (nama, tipe, nullable) dari satu node
   yang sudah selesai (`succeeded` atau `succeededWithWarnings`), beserta **result generation
   token** saat check dimulai.
2. **Challenge definition**: daftar check deklaratif (lihat §1.3), bukan graph/operation history.

Validator **tidak** menerima/membaca:

- urutan node, nama node, jenis operation yang dipakai, atau event klik;
- apakah pengguna membuka concept card/hint;
- config form yang belum di-Apply.

### 1.2 Memilih result yang dinilai

| Kondisi | Perilaku |
|---|---|
| Ada node non-input terpilih dengan hasil selesai | Nilai node itu; tampilkan `Checking: <node title> · <rows> × <columns>` |
| Tidak ada seleksi, tepat satu terminal node punya hasil selesai | Nilai terminal itu |
| Tidak ada seleksi, >1 terminal punya hasil | `Check result` disabled + helper `Select the step whose output you want to check.` |
| Node terpilih adalah input | `Check result` disabled + helper `Select a step after the input. Inputs are not checked.` |
| Node terpilih belum punya hasil / stale / failed / disabled | Disabled + alasan spesifik (`Run this step first.` / `This result is stale. Run to update it.` / `This step failed.`) |

### 1.3 Tipe check (deklaratif)

| Kind | Yang dibandingkan | Catatan |
|---|---|---|
| `rowCount` | jumlah baris aktual vs expected | exact |
| `columnCount` | jumlah kolom aktual vs expected | exact |
| `columnNames` | himpunan/urutan nama kolom aktual vs expected | exact; urutan hanya bila challenge menyebutnya |
| `columnType` | tipe kolom aktual vs expected (`integer`, `decimal`, `date`, `string`, `boolean`) | exact; `date` boleh `date`/`datetime` hanya bila challenge menyebut |
| `unique` | jumlah nilai distinct vs jumlah baris | exact |
| `nullCount` | jumlah NULL per kolom vs expected | exact; `""` bukan NULL |
| `sum` | jumlah nilai non-NULL (decimal) vs expected | exact 2 dp; format kanonik |
| `valueSet` | nilai yang boleh muncul + count per nilai | exact; case-sensitive setelah normalisasi yang diminta |
| `keySet` | himpunan key di output vs himpunan key yang diharapkan (dari fixture) | exact; tidak ada baris hilang/ekstra |
| `aggregateEquals` | nilai per grup (mis. sum per bulan) vs expected | exact; urutan grup sesuai engine (first appearance) |

Check harus menghasilkan `{ expected, actual, passed, detail? }`. Ringkasan = `n of m checks
passed`. Tidak ada skor persentase dan tidak ada “almost passed”.

### 1.4 Snapshot epoch & hasil yang berubah

- Check dimulai pada captured result + generation token.
- Bila result node berubah (config di-Apply, run ulang, upstream berubah) **selama** check:
  saat check selesai, jangan tampilkan pass/fail. Tampilkan state **`Result changed — check
  again`** dan hasil check dibuang.
- Bila check dibatalkan: state `Cancelled`; hasil check sebelumnya (bila ada) tetap terlihat
  dengan label `Previous result`, bukan dihapus diam-diam.
- Bila node hilang/terhapus saat check: state `Result changed — check again` (bukan crash).

### 1.5 Batas keras

1. Validator **read-only**: tidak pernah Apply, Run, mengubah graph, atau mengubah config.
2. Tidak ada network; data challenge berasal dari fixture lokal/session.
3. Validator tidak boleh “membetulkan” nilai (tidak ada trim/cast implisit). Jika output belum
   bersih, check gagal dan user melihat actual.
4. Error validator (tidak bisa membaca result) = banner `Could not check this result.` + kode
   internal; **bukan** `Not yet` dan bukan pass.
5. Semua angka adalah **exact result** setelah run; tidak ada label `sampled`/`heuristic` untuk
   check. Jika engine memberi basis lain, check harus menyebut `Basis: exact result` secara
   eksplisit (lihat a11y).
6. Check boleh memuat data fixture untuk membandingkan `keySet`; tidak boleh menganggap urutan
   baris output harus sama dengan fixture kecuali challenge menyebutnya.

### 1.6 Bahasa hasil

| Keadaan | Status chip | Ringkasan body |
|---|---|---|
| Belum check | `Not checked` (secondary) | `Check result when your flow is ready.` |
| Running | `Checking` (accent + spinner) | `Checking 19.024 rows…` |
| Passed | `Passed` (success + checkmark) | `All 6 checks passed.` |
| Not yet | `Not yet` (warning + `!`) | `2 of 6 checks not met. Your flow is unchanged.` |
| Cancelled | `Cancelled` (secondary + stop) | `Check cancelled. Your flow was unchanged.` |
| Result changed | `Check again` (warning) | `Result changed during the check. Check again.` |
| Load error | `Could not load` (error) | `Couldn't load the starting dataset. <reason>` |

`Not yet` sengaja memakai warning, bukan error: check yang belum terpenuhi bukan error aplikasi
dan tidak memblokir edit/run.

---

## 2. Challenge 1 — Clean the retail orders

| Field | Nilai |
|---|---|
| ID | `retail-clean` |
| Nomor | 1 of 3 |
| Judul | `Clean the retail orders` |
| Dataset awal | `dirty.csv` — Phase 0, **20.000 baris × 5 kolom** (`id`, `num`, `date`, `category`, `text`) |
| Starting graph | satu node input `dirty.csv`; tidak ada step yang sudah dipasang |
| Objective | `Turn the messy retail export into a clean table: trim and normalise category, remove duplicate ids, convert num and date, and keep missing values as NULL.` |
| Expected outcome (UI) | `19,024 rows × 5 columns · only apple and banana · 6,394 NULL dates · 1,938 NULL amounts` |
| Hints | 3 (lihat §2.3) |
| Reset | restore input `dirty.csv`; hapus semua step, hint, dan hasil check; satu langkah undo |

### 2.1 Mengapa challenge ini sah

`dirty.csv` benar-benar berisi tiga masalah yang diminta Spek §7.3 (trim, dedupe, type
conversion, null handling):

- `category` muncul sebagai `APPLE`, `Apple`, dan `  apple  ` (spasi di depan/belakang);
- 976 `id` muncul lebih dari sekali (20.000 baris → 19.024 unik);
- `date` punya beberapa format (`25/04/2024`, `3/07/2024`, kosong) dan 6.394 kosong;
- `num` memuat token `N/A` (1.938 baris) di samping angka 0–100;
- `text` memuat nilai panjang dan pendek, tetapi tidak wajib diubah.

### 2.2 Expected result (setelah keep-first dedupe)

| Properti | Expected |
|---|---|
| Baris | **19.024** |
| Kolom | **5** |
| `id` | integer, unik, 19.024 nilai |
| `num` | decimal; **1.938 NULL**; 17.086 non-NULL; sum **849.040,38** |
| `date` | date; **6.394 NULL**; 12.630 non-NULL, semua valid |
| `category` | string; hanya `apple` (14.336) dan `banana` (4.688); tanpa spasi/uppercase |
| `text` | string; tidak diubah (boleh dipertahankan apa adanya) |

### 2.3 Validator checks (6)

| # | Kind | Check (UI copy) | Expected | Actual on pass |
|---|---|---|---|---|
| 1 | `rowCount` | `Row count` | `19,024` | `19,024` |
| 2 | `unique` | `Unique ids` | `19,024 distinct` | `19,024 distinct` |
| 3 | `valueSet` | `Category values` | `apple 14,336 · banana 4,688` | sama |
| 4 | `columnType` + `nullCount` + `sum` | `Amounts` | `decimal · 1,938 NULL · sum 849,040.38` | sama |
| 5 | `columnType` + `nullCount` | `Dates` | `date · 6,394 NULL`; non-NULL valid | sama |
| 6 | `keySet` | `Rows kept` | `all 19,024 first-occurrence ids` | sama |

Check 6 membandingkan himpunan `id` output dengan himpunan first-occurrence dari fixture. Ini
mencegah “pass” dengan membuang baris yang tidak disukai atau menambah baris sintetis.

### 2.4 Hints (progressive, 3)

1. `The same fruit is written three ways: APPLE, Apple, and "  apple  ". Trim the spaces, then lowercase.`
2. `976 ids appear more than once. Deduplicate on id and keep the first occurrence.`
3. `Leave the 6,394 empty dates and 1,938 "N/A" amounts as NULL. Do not fill them with today or 0.`

Hint 3 sengaja menggabungkan dua keputusan NULL karena keduanya adalah jebakan yang sama
(“mengisi nilai yang hilang”). Tidak ada hint yang menyebut urutan node atau nama operation.

### 2.5 Reset

`Reset challenge` → konfirmasi → flow kembali ke satu input `dirty.csv`, step dihapus, hint
0/3, status `Not checked`, hasil check hilang. Aksi ini satu langkah undo; `⌘Z` memulihkan flow
sebelum reset (termasuk step yang dibuat user).

---

## 3. Challenge 2 — Match orders to customers

| Field | Nilai |
|---|---|
| ID | `orders-customers` |
| Nomor | 2 of 3 |
| Judul | `Match orders to customers` |
| Dataset awal | `orders_400.csv` **400 × 12** + `customers.csv` **180 × 8** — keduanya dari generator fixture Phase 0 (`SnapshotFixture`, `orderRows: 400`) |
| Starting graph | dua node input (`orders_400.csv`, `customers.csv`), belum terhubung |
| Objective | `Left-join every order to its customer. Keep all 400 orders, leave customer columns NULL when no customer matches, and keep customers with no orders out of the result.` |
| Expected outcome (UI) | `400 rows × 19 columns · 153 matched orders · 247 orders with NULL customer fields · 27 customers with no orders excluded` |
| Hints | 3 (lihat §3.3) |
| Reset | restore dua input; hapus join/step lain, hint, dan hasil check; satu langkah undo |
| Catatan navigasi | `Next challenge` disabled selama C3 dataset pending (Q-C1); tooltip menyebut fixture 12×14 |

### 3.1 Fixture & angka

`SnapshotFixture` menghasilkan `customer_id = 5000 + (i × 13) mod 480` untuk `i = 1…400`.
`customers.csv` berisi `customer_id = 5001…5180` (180 pelanggan). Akibatnya:

- 153 baris order punya `customer_id` yang ada di customers;
- 247 baris order punya `customer_id` yang tidak ada di customers (left-only, right fields NULL);
- 27 pelanggan tidak punya order (right-only, tidak boleh masuk left join);
- semua 400 `order_id` unik; 0 duplicate key group di kedua sisi;
- output left join = **400 baris** (bukan 153, bukan 427);
- output columns = 12 kiri + 8 kanan − 1 `customer_id` yang bertabrakan = **19**.

### 3.2 Validator checks (6)

| # | Kind | Check (UI copy) | Expected |
|---|---|---|---|
| 1 | `rowCount` | `Row count` | `400` |
| 2 | `columnCount` + `columnNames` | `Output columns` | `19 · customer_id appears once` |
| 3 | non-null count | `Matched orders` | `153 rows with customer name` |
| 4 | nullCount per right column | `Unmatched orders` | `247 rows · name, email, region, signup_date, tier, active, lifetime_value are NULL` |
| 5 | `keySet` | `Orders kept` | `all 400 order_id values, no duplicates` |
| 6 | distinct + row guard | `Right-only customers` | `400 distinct customer_id; no 27 right-only rows` |

Check 4 memeriksa **tujuh** kolom kanan yang dipertahankan; `customer_id` kanan dibuang karena
collision, jadi tidak ikut. Nilai harus `NULL`, bukan `""`.

### 3.3 Hints (3)

1. `A left join keeps every row from the left input, even when no customer matches.`
2. `customer_id exists on both sides; the right copy is dropped on collision. Other name collisions would get _right.`
3. `247 orders have no customer. Those seven customer columns must be NULL, not empty strings. The 27 customers with no orders stay out.`

### 3.4 Mengapa ini bukan “klik sequence”

Check 1–6 bisa lulus dengan join left, atau dengan cara lain yang menghasilkan tabel yang benar
(mis. hasil union/join manual yang setara). Yang dinilai adalah **tabel** (row/column/key/null),
bukan apakah user memilih menu Join. Check 6 memastikan full join tidak dipakai (427 baris akan
gagal row count) dan right-only tidak bocor.

### 3.5 Reset

Sama seperti C1, tetapi mengembalikan dua input node dan menghapus join/step lain. Konfirmasi
tetap muncul bila flow berisi konten.

---

## 4. Challenge 3 — Turn monthly expenses into a tidy table

> **Status dataset: PENDING.** `monthly_expenses.csv` **tidak ada di Phase 0.** Ini design data
> 12×14 untuk membuktikan layout/validator; P5-006 harus menambah fixture data-only atau
> re-scope (Q-C1). Jangan mengklaim “Phase 0 fixture” untuk challenge ini.

| Field | Nilai |
|---|---|
| ID | `monthly-expenses` |
| Nomor | 3 of 3 |
| Judul | `Turn monthly expenses into a tidy table` |
| Dataset awal | `monthly_expenses.csv` — **design-only 12 × 14**: `expense_id, team, region, jan_2025 … dec_2025` (12 bulan) |
| Starting graph | satu node input `monthly_expenses.csv` |
| Objective | `Unpivot the twelve month columns into month and amount, then aggregate the long table to one row per month with the total and the number of expenses.` |
| Expected outcome (UI) | `144 long rows → 12 rows × 3 columns · jan_2025…dec_2025 · 12 expenses per month · sum_amount matches the fixture` |
| Hints | 3 (lihat §4.3) |
| Reset | restore input; hapus unpivot/aggregate/step lain, hint, dan hasil check; satu langkah undo |

### 4.1 Intermediate & final shape

```text
input:    12 rows × 14 columns (expense_id, team, region, 12 months)
unpivot: 144 rows ×  5 columns (expense_id, team, region, month, amount)
aggregate by month: 12 rows × 3 columns (month, sum_amount, count_amount)
```

Nama output mengikuti kontrak P5-001/P5-002: `sum(amount)` → `sum_amount`,
`count(amount)` → `count_amount`; tidak ada tabrakan nama di fixture ini.

### 4.2 Validator checks (6)

| # | Kind | Check (UI copy) | Expected |
|---|---|---|---|
| 1 | `rowCount` | `Month rows` | `12` |
| 2 | `columnNames` + `columnType` | `Output columns` | `month (string) · sum_amount (decimal) · count_amount (integer)` |
| 3 | `valueSet` + order | `Months` | `jan_2025 … dec_2025`, first-appearance order |
| 4 | `aggregateEquals` | `Expense count` | `12` every month |
| 5 | `aggregateEquals` | `Monthly totals` | `7,197.87 · 6,336.80 · 5,855.60 · 6,612.44 · 5,173.99 · 6,527.40 · 6,791.99 · 6,777.22 · 4,848.54 · 5,389.59 · 7,194.70 · 7,752.08` |
| 6 | `sum` | `Grand total` | `76,458.22` (tidak ada nilai hilang) |

Semua nilai desimal exact 2 dp; tidak ada tolerance yang mengaburkan kehilangan 0,01.

### 4.3 Hints (3)

1. `Unpivot only the twelve month columns. Keep expense_id, team, and region as identifiers.`
2. `Name the new columns month and amount. All twelve columns are decimal, so the value column stays decimal — no type warning.`
3. `Aggregate the long table by month with sum(amount) and count(amount). Months keep first-appearance order, jan_2025 → dec_2025.`

### 4.4 Copy card (kalau concept card tetap tampil)

Challenge 3 memakai concept card Unpivot/Aggregate yang sudah ada di P5-003; tidak ada card
khusus challenge. Learner Mode tetap independen: challenge bisa dimainkan dengan Learner Mode
OFF; concept card hanya membantu, bukan syarat.

### 4.5 Reset

Restore input `monthly_expenses.csv`; hapus Unpivot/Aggregate; hint 0/3; status `Not checked`.
Satu langkah undo.

---

## 5. Challenge picker (empty state)

Tiga baris ringkas (bukan kartu besar) agar 1280 dan 1100 tetap muat:

| # | Judul | Dataset (mono) | Satu baris objective | Aksi |
|---|---|---|---|---|
| 1 | Clean the retail orders | `dirty.csv · 20,000 × 5` | Trim, dedupe, convert, keep NULLs | `Start` |
| 2 | Match orders to customers | `orders_400 + customers · 400 × 12 · 180 × 8` | Left join, keep unmatched orders | `Start` |
| 3 | Turn monthly expenses into a tidy table | `monthly_expenses.csv · 12 × 14` *(pending)* | Unpivot months, aggregate totals | `Start` |

Helper empty state:
`Challenges are optional. Starting one replaces the current flow after confirmation; the previous flow stays in undo history.`

`Start`/`Next challenge` membuka dialog `Replace the current flow?` (Cancel default) bila flow berisi konten; lihat `flow-copy.md` §3.7. Tanpa dialog, copy dan perilaku tidak boleh berbeda.

Baris 3 menampilkan chip kecil `Dataset pending` (warning-text, bukan error) + tooltip
`Needs a 12×14 fixture; see Q-C1`. Jika owner memilih re-scope, baris ini diganti.

---

## 6. Hubungan ke card `[UI]` P5-006

Tes/evidence yang wajib dihasilkan nanti (bukan di addendum):

1. `validator` pass untuk fixture benar; fail untuk satu nilai/tipe/row yang diubah; reset
   mengembalikan state dan hint.
2. Setiap check terbukti **tidak** membaca graph/klik: ubah urutan pembuatan step yang setara →
   tetap pass.
3. C1/C2 angka cocok dengan fixture; C3 hanya setelah fixture diputuskan.
4. Panel: empty/loading/ready/running/pass/fail/cancelled; collapse/close; tidak memblokir
   config/run; keyboard-only.
5. AX audit: label status/check/hint; announcement sekali; tidak ada focus trap; target 24×24.
6. Tidak ada auto-apply/auto-run; `Check result` disabled saat tidak ada result.
7. `verify.sh` hijau; tidak ada perubahan schema untuk P5-006.
