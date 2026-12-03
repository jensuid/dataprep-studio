# P5 addendum — Right/Full join selector, copy & diagnostics

> **Card:** `TASK-P5-DESIGN-2` (addendum untuk `TASK-P5-007`) · **Status: DRAFT — BUKAN FROZEN.**
> Dasar: FROZEN Workspace WF-04 (`docs/design/workspace/wireframes.html`), Spek §4.5,
> `JoinKind`/`JoinDiagnostics` (`Sources/Domain/Models.swift`,
> `Sources/Execution/ExecutionModels.swift`), kontrak join P3.
> **Aturan utama: `Inner` dan `Left` tidak berubah** — label, urutan, copy, statistik, footer,
> dan warning many-to-many tetap persis FROZEN. Addendum hanya menambah dua opsi dan blok
> copy/diagnostics khusus `Right`/`Full`.

---

## 1. Selector

### 1.1 Bentuk

Segmented control 4 opsi, tinggi 24 px, lebar penuh inspector:

```text
Join type
[ Inner ] [ Left ] [ Right ] [ Full ]
```

| Aspek | Nilai |
|---|---|
| Label visual | `Inner`, `Left`, `Right`, `Full` (sentence case, bukan ALL CAPS) |
| Accessible name | `Join type` |
| Accessible value | `Inner join`, `Left join`, `Right join`, `Full outer join` |
| Helper di bawah (hanya right/full) | lihat §2.2 |
| Target | 4 × ≥24×24; satu baris; tidak wrap di 280 px |
| Fokus | roving/segmented native; fokus tetap di opsi setelah perubahan; focus ring 2 px `accent` offset 1 |
| Perubahan | **draft staged**: mengubah kind tidak commit/run; banner `Unapplied changes`; `Preview changes` lalu `Apply`; node + downstream `stale` setelah Apply |

`Full` adalah label pendek; nama lengkap `Full outer` dipakai di kind line, helper, dan AX value.
`Right` adalah `Right outer` secara semantik; UI tetap memakai `Right` seperti spesifikasi §4.5
menyebut “right”.

### 1.2 Kind line & node subtitle

| Kind | Inspector kind line | Node subtitle (168 px) |
|---|---|---|
| `inner` | `Join · inner · 2 inputs` (tidak berubah) | `inner · customer_id = customer_id` (tidak berubah) |
| `left` | `Join · left · 2 inputs` (tidak berubah) | `left · customer_id = customer_id` (tidak berubah) |
| `right` | `Join · right · 2 inputs` | `right · customer_id` |
| `full` | `Join · full outer · 2 inputs` | `full · customer_id` |

Subtitle right/full dipendekkan agar tidak menabrak badge 168 px; key pair lengkap tetap di
inspector. Tidak ada perubahan pada subtitle inner/left.

### 1.3 Kapan selector tampil

- Selalu tampil di Config join, termasuk saat salah satu input belum terhubung (form tetap bisa
  diisi; `Apply` disabled seperti FROZEN).
- Saat node disabled (bypass): inspector read-only, selector disabled (FROZEN).
- Saat running: draft tetap editable (P5-D5), tetapi `Preview`/`Apply` disabled sampai run
  selesai/cancel; selector mengikuti aturan yang sama.
- Saat project dibuka dari schema v4: hanya `Inner`/`Left` yang ada di data lama; `Right`/`Full`
  tetap ditampilkan sebagai opsi (pilihan belum tersimpan), memilihnya membuat project dirty.
  Saving memakai schema v5 (P5-007), bukan urusan selector.

---

## 2. Semantik & copy

### 2.1 Semantik ringkas

| Kind | Baris yang dipertahankan | Kolom yang menjadi NULL | Output |
|---|---|---|---|
| `Inner` | hanya baris dengan key match | — | 153 baris (fixture C2) |
| `Left` | semua baris kiri + match | kolom kanan untuk baris kiri tanpa match | 400 baris |
| `Right` | semua baris kanan + match | kolom kiri untuk baris kanan tanpa match | 180 baris |
| `Full` | semua baris kiri + semua baris kanan | kolom kanan untuk left-only; kolom kiri untuk right-only | 427 baris |

Aturan yang **tidak berubah** untuk semua kind:

- `NULL` key tidak pernah match; baris dengan key NULL dianggap unmatched di sisinya.
- Duplicate key membentuk **groups** per sisi; many-to-many warning hanya bila group >1 di kedua
  sisi (FROZEN W6).
- Collision naming: key kanan yang namanya sama dengan kolom kiri **dibuang**; kolom kanan lain
  yang bertabrakan mendapat suffix `_right`; key pair mengikuti urutan yang dipilih. Contoh
  visual `_right` tidak ada di fixture C2 (hanya collision key yang dibuang); bukti visual
  collision non-key wajib di P5-007/engine tests, bukan diklaim oleh addendum (R1-08).
- Tipe key harus kompatibel; mismatch = error validasi, bukan cast diam-diam.
- Output order deterministik: matched pairs mengikuti urutan baris kiri; baris right-only
  ditambahkan setelahnya mengikuti urutan baris kanan (proposal P5-007 — lihat Q-C5).
- Source safety/export tidak berubah; join tidak menulis source.

### 2.2 Copy — satu baris semantik + nullability

Inner dan Left **tidak** mendapat baris baru. Right/Full mendapat dua baris:

| Kind | Copy (di bawah selector, `type/caption` 11 `text-secondary`) |
|---|---|
| `Right` | `Right join keeps every row from the right input. 27 right-only rows get NULL left columns.` · `Left columns become nullable.` |
| `Full` | `Full outer join keeps every row from both inputs. 153 matched + 247 left-only + 27 right-only = 427 rows.` · `Every output column becomes nullable.` |

Angka 27/247/153/427 adalah contoh dari fixture challenge C2 (`orders_400` 400×12 +
`customers.csv` 180×8). Di runtime, angka mengikuti hasil exact; **jangan hard-code** angka ini
di view. Bila input kosong/salah, copy memakai kalimat generik tanpa angka (lihat §2.4).

### 2.3 Copy yang berubah vs tidak berubah

| Elemen | Inner/Left | Right/Full |
|---|---|---|
| Selector | opsi baru ditambahkan; posisi `Inner`/`Left` tetap kiri | opsi `Right`/`Full` di kanan |
| Kind line | tidak berubah | `Join · right/full outer · 2 inputs` |
| Copy `NULL keys never match…` | **tidak berubah** (versi “both sides”) | diganti versi sisi: `NULL keys never match. A NULL key row is kept as unmatched on its side.` |
| Warning many-to-many | **tidak berubah** | mekanisme sama; tambah catatan `Applies to right and full joins too.` **hanya** di banner right/full |
| Stats | **tidak berubah** (7 baris) | 8 baris: `Matched left` + `Matched right`; label output berubah |
| Footer | **tidak berubah** (`Preview join` / `Apply` / `Run`) | sama |
| Missing input / disabled / stale / running / failed | **tidak berubah** | sama |
| Collision copy `_right` | tidak berubah | tidak berubah (dipakai juga untuk full) |

### 2.4 Copy untuk edge case

| Kondisi | Copy |
|---|---|
| Right join, left input 0 baris | `The left input has 0 rows. Every right row is kept with NULL left columns.` |
| Full join, satu sisi 0 baris | `One input has 0 rows. Every row from the other side is kept; missing columns are NULL.` |
| Full join, kedua sisi 0 baris | `Both inputs have 0 rows. The output has 0 rows.` |
| Right/full, semua key NULL | `All keys are NULL. NULL keys never match, so every row is unmatched on its side.` |
| Right/full, duplicate group >1 di kedua sisi | Banner existing: `At least one key matches multiple rows on both sides; join output can expand beyond both inputs.` + `Applies to right and full joins too.` |
| Right/full, tipe key mismatch | Error existing: `Cannot join: key types differ (integer vs string).` (copy P3) |
| Named output collision | Info existing: `Output name "name" is taken; saved as "name_right".` (copy P3) |

Tidak ada copy baru untuk inner/left.

---

## 3. Diagnostics

### 3.1 Grid statistik

| Baris | Inner | Left | Right | Full |
|---|---|---|---|---|
| `Left rows` | 400 | 400 | 400 | 400 |
| `Right rows` | 180 | 180 | 180 | 180 |
| `Matched rows` | 153 | 153 | — | — |
| `Matched left` | — | — | 153 | 153 |
| `Matched right` | — | — | 153 | 153 |
| `Unmatched left` | 247 | 247 | 247 | 247 |
| `Unmatched right` | 27 | 27 | 27 | 27 |
| `Duplicate key groups L / R` | 0 / 0 | 0 / 0 | 0 / 0 | 0 / 0 |
| `Output rows` | `153` (actual) | `400` (actual) | `180 (all right)` | `427 (both sides)` |

Angka di atas adalah contoh fixture C2; runtime selalu exact. `Matched left` = `leftRows −
unmatchedLeftRows`; `Matched right` = `rightRows − unmatchedRightRows`. Keduanya **turunan**
dari counter engine yang ada, bukan field baru; jangan menambah `JoinDiagnostics` hanya untuk
menampilkan angka ini (Q-C12).

Inner/Left tetap memakai satu baris `Matched rows` dan label `Output rows (actual)` persis
FROZEN WF-04. Right/Full memakai dua baris `Matched` dan label output yang menyebut sisi.

### 3.2 Output row formula (copy, bukan aritmetika liar)

| Kind | Baris bantuan |
|---|---|
| `Right` | `Output = matched pairs + unmatched right. Duplicate keys can make matched pairs exceed matched right rows.` |
| `Full` | `Output = matched pairs + unmatched left + unmatched right. Duplicate keys can make matched pairs exceed matched left or right rows.` |

`matched pairs` tidak diekspos sebagai field; bantuan ini menjelaskan mengapa output bisa lebih
besar dari jumlah matched left/right. Angka output actual selalu ditampilkan. Jangan menampilkan
formula sebagai persamaan angka jika `matched pairs` tidak tersedia.

### 3.3 Kode diagnostic

Tidak ada kode baru. Yang dipakai:

| Kode | Kapan | Perubahan addendum |
|---|---|---|
| `join.manyToMany` | duplicate group >1 di kedua sisi | tidak berubah; banner right/full menambah catatan “applies to right/full too” |
| `operation.columnNotFound` | key column hilang | tidak berubah |
| `operation.invalidConfiguration` | key pair kosong/duplikat/tipe tidak kompatibel | tidak berubah |
| `join.*` future | tidak dikarang | — |

Missing input memakai badge/status FROZEN (`Needs 2 inputs`), bukan diagnostic baru.

### 3.4 Nullability

- `Right`: semua kolom dari input kiri menjadi nullable (baris right-only tidak punya nilai
  kiri); kolom kanan mengikuti nullability sumber.
- `Full`: semua kolom output menjadi nullable (left-only tidak punya nilai kanan; right-only
  tidak punya nilai kiri).
- `Inner`/`Left`: perilaku nullability **tidak berubah** (FROZEN); jangan menambahkan klaim baru.
- Preview menampilkan `NULL` (mono secondary + ikon minus) untuk sel yang tidak punya pasangan;
  `""` tetap string kosong. Jangan menampilkan `NULL` sebagai 0 atau string kosong.

### 3.5 Warning many-to-many

Mekanisme FROZEN dipertahankan: warning hanya muncul bila satu key group >1 di **kedua** sisi;
bukan hanya karena ada duplicate di satu sisi. Untuk right/full, warning yang sama tetap valid
karena output dapat melebihi kedua input. Copy banner existing:

`At least one key matches multiple rows on both sides; join output can expand beyond both inputs.`

Tambahan hanya baris kecil di bawah banner (right/full): `Applies to right and full joins too.`
Jangan mengganti teks engine; jangan menambah warning baru untuk unmatched rows (itu informasi,
bukan warning).

---

## 4. Preview / Apply / Run (staged)

| Aksi | Perilaku |
|---|---|
| Ubah join kind | draft dirty; banner `Unapplied changes`; node belum berubah; `Preview join` enabled; `Apply` enabled (bila valid) |
| `Preview join` | eksekusi pada kedua input handle; tidak commit; summary + sample; label `Preview only · nothing has run.`; kind di preview adalah draft |
| `Apply` | simpan `JoinKind` ke operation (schema v5 saat save); node + downstream `stale`; hasil lama dipertahankan dengan label stale; tidak auto-run |
| `Run` | setelah Apply (atau dirty upstream); running → succeeded/warnings/failed/cancelled; hasil exact; diagnostics update |
| Ganti kind saat running | draft boleh berubah (P5-D5), tetapi Preview/Apply disabled sampai run selesai/cancel; check ini tidak auto-run |
| Ganti kind setelah sukses | node `stale`; preview lama + label `Stale — showing the last completed result.`; hint stale (bukan quality hint) |

Tidak ada auto-preview/auto-run saat memilih `Right`/`Full`. Ini menjaga biaya join dan
konsistensi dengan `Inner`/`Left`.

---

## 5. Schema v5 & persistence (batas addendum)

- `JoinKind` persisted bertambah `right` dan `full` → **schema v5** (P5-007, sesi coding baru).
- Migrasi v4→v5 harus aditif: project v4 dengan `inner`/`left` terbuka tanpa perubahan visual;
  backup sibling wajib (kontrak P4/P5).
- Addendum **tidak** mendefinisikan mekanisme migrasi, encoding, atau backup; itu card P5-007.
- Tidak ada banner migrasi di UI. Jika owner ingin notice (Q-C10), tambahkan di card P5-007,
  bukan di addendum ini.
- Export/source safety tidak berubah: join tidak menulis source; output join diekspor sebagai
  file baru.

---

## 6. State yang wajib ada (ringkas; detail di `state-inventory.md`)

| State | Bukti |
|---|---|
| Inner (baseline) | `J-01` |
| Left (baseline) | `J-02` |
| Right selected | `J-03` |
| Full selected | `J-04` |
| Full/right many-to-many warning | `J-05` |
| Right join empty left input | `J-06` |
| 1100×700 | `J-07` |
| Dark theme | `J-08` |
| Missing input / disabled / running / failed / cancelled | **tidak berubah** — referensi FROZEN WF-04/WF-06/WF-07/WF-08 + state inventory Workspace; tidak ada frame baru |
| Draft dirty / stale after kind change | `J-09` crop |
| NULL keys unmatched | `J-10` crop |

---

## 7. Yang tidak diklaim

- Semantik engine final right/full (termasuk ordering) — P5-007; addendum hanya kontrak UI/copy.
- Schema v5, migrasi, backup, tes parity — card P5-007.
- Cross join, semi/anti join, fuzzy join, compare mode — non-goal.
- Perubahan pada inner/left, `tokens.md`, `FROZEN.md`, atau `NodeStyle` FROZEN.
