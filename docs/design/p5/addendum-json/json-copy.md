# P5 addendum JSON — Flow, lifecycle & copy deck

> **Card:** `TASK-P5-008-UI-DESIGN` · **Status: DRAFT — BUKAN FROZEN.**
> Copy deck final untuk chrome JSON di import sheet dan export sheet Explore.
> English, sentence case, istilah engine dipertahankan (FROZEN D17). Semua string di sini
> adalah yang dirender; parafrase di `[UI]` tidak diperbolehkan tanpa review.
> Setiap string menyebut sumber perilakunya di engine (`docs/phase-5/p5-008-json.md`).

---

## 1. Lifecycle — Import sheet dengan JSON

```text
Import sheet dibuka (CSV/TSV default FROZEN)
  │  Choose file… → pilih file .json
  ▼
Import JSON — form varian JSON (JI-01)
  │  Preview first 5,000 rows
  ▼
Sample parsed (JI-02) — report + Column types + note peringatan JSON
  │                                    │
  │ dokumen tidak valid / bukan array  │ array item bukan object + policy fail
  ▼                                    ▼
Banner error (JI-09, copy ada)      Banner error malformed (JI-08)
  │  Load full file
  ▼
Dataset masuk project (identik FROZEN W2; report final, types override tetap berlaku)
```

**Aturan lifecycle**

- Memilih `.json` **hanya mengubah isi form**, bukan ukuran sheet, dua kolom, footer,
  preview limit, atau perilaku staged preview (FROZEN W1/W2).
- Ganti file `.json` → `.csv` (atau sebaliknya) mengembalikan form ke varian format baru;
  draft preview lama dibuang lewat jalur discard yang sudah ada (FROZEN; tidak ada jalur
  baru).
- Tidak ada auto-preview saat memilih file; preview tetap aksi eksplisit (FROZEN W2).
- Error banner memakai pola FROZEN (`InlineBanner` + fokus ke error); tidak ada dialog baru.

## 2. Copy deck — Import sheet, varian JSON

### 2.0 Grup field varian JSON

| Lokasi | String | Catatan |
|---|---|---|
| Group title | `Decoding` + chip `shared` | **Baru untuk varian JSON**: membungkus Encoding + Date format + Locale (field FROZEN yang tetap berlaku, R1-06). Varian CSV/TSV tidak mengenal group ini — ia memakai group FROZEN persis (Encoding di dalam `Parsing`; Date format/Locale di dalam `Numbers & dates`), tanpa duplikasi field. |

### 2.1 Judul & chip

| Lokasi | String | Catatan |
|---|---|---|
| Title | `Import JSON` | Mengikuti pola `Import CSV` / `Import TSV` (ekstensi file) |
| File group chip | `JSON` | Menggantikan chip `CSV` |
| Sub-title | `Choose a JSON file, confirm how it is decoded, then preview before loading the full dataset.` | Paralel sub CSV |

### 2.2 Structure group (baru; menggantikan Parsing untuk JSON)

| Lokasi | String | Sumber perilaku |
|---|---|---|
| Group title | `Structure` + chip `fixed by format` | — |
| Baris 1 | `Top level: array of objects` | `jsonTopLevelNotArray` menolak selain itu |
| Baris 1 hint | `A top-level object and JSON Lines are not supported.` | Copy `Formatting.swift` yang sudah ada |
| Baris 2 | `Nested objects and arrays are kept as compact JSON text in a string column.` | `NestedValuePolicy.compactJSONString` (DEC-BRIEF-22) |
| Baris 2 hint | `Each column that contains nested values is counted once in the report.` | `json.nestedValue` sekali per kolom |
| Info banner | `Key order follows the file. Duplicate keys keep the last value.` | `JSONKeyOrder` + JSONSerialization last-wins |

### 2.3 Encoding (tetap; opsi diperjelas)

| Lokasi | String | Catatan |
|---|---|---|
| Group | `Decoding` + chip `shared` | Lihat §2.0 — grup baru varian JSON; CSV/TSV tetap FROZEN |
| Label | `Encoding` | Field FROZEN, tetap tampil |
| Opsi | `UTF-8` (default) · `UTF-16` · `UTF-32` | Engine honour `config.encoding`; RFC 8259 |
| Hint | `JSON files are commonly UTF-8. The recorded encoding is replayed on reload.` | — |

### 2.4 Dates (tetap; hint diperjelas untuk JSON)

| Lokasi | String | Catatan |
|---|---|---|
| Group | `Decoding` (sama dengan §2.3) | — |
| Label | `Date format` / `Locale` | Field FROZEN, tetap tampil |
| Hint | `Dates are inferred only when every value in a column parses — ISO-8601, or a declared format. Numeric-looking strings such as 00123 stay text.` | Inferensi all-values-parse (`p5-008-json.md` §2) |

### 2.5 Missing values → banner info tetap (JI3)

| Lokasi | String | Sumber perilaku |
|---|---|---|
| Banner (info) | `Null tokens and the empty-string policy do not apply to JSON. Only JSON null — or a missing key — is null; "" stays an empty string, and the text NA stays NA.` | `p5-008-json.md` §2 |
| Posisi | Di tempat group Missing values; group tidak dirender | JI2 |

### 2.6 Malformed rows (tetap + hint JSON)

| Lokasi | String | Catatan |
|---|---|---|
| Tiga radio | `Fail` / `Skip` / `Quarantine` — copy persis FROZEN W1 | Tidak berubah |
| Hint tambahan (JSON) | `Applies to array items that are not objects.` | `jsonRowNotObject` / `json.malformedRow` |

### 2.7 Report & Column types (note peringatan JSON)

Tabel Column types memakai grid FROZEN (kolom glyph ketiga 16 px tetap); note peringatan
dirender sebagai **baris kedua di sel nama kolom** — bukan di kolom 16 px, yang hanya muat
glyph (R1-03, terukur). String note:

| Kondisi kolom | Note di baris kolom | Warning engine |
|---|---|---|
| Semua nilai object/array | `nested → JSON text` | `json.nestedValue` |
| Ada integer di luar Int64 | `4 beyond 64-bit → text` (angka = count nyata) | `json.numberOutOfRange` |
| Kind campur (tak disimpulkan) | `mixed kinds → text` | `json.mixedTypes` |
| ISO date/datetime tersimpulkan | `ISO-8601` (tanpa warning) | — |
| Bersih | `—` (tanda kosong, bukan teks "ok") | — |

Chip report (counted, area report yang sudah ada):

| Kondisi | Chip | Catatan |
|---|---|---|
| ≥1 kolom nested | `2 columns with nested values` | Q-J2 → DEC-BRIEF-24 (chip + note keduanya); angka = count nyata |
| Ada out-of-range | `4 values beyond 64-bit kept as text` | — |
| Ada mixed | `1 column with mixed value kinds` | — |
| Preview limit | `1,240 rows not loaded (preview limit)` | Copy FROZEN W2, tidak berubah |
| Skipped/quarantined | copy FROZEN W2 (`rows skipped · quarantined`) | Tidak berubah |

**Aturan copy warning:** note per-kolom menyebut **apa yang terjadi pada nilai**
(`→ text`), bukan kode diagnostik mentah; kode tetap terlihat di Diagnostics/Dataset
inspector seperti biasa (FROZEN). Chip report memakai angka dari `ImportReport`, bukan
angka karangan (pelajaran B-02 gate P2).

### 2.8 Banner error (copy engine persis — `Formatting.swift`)

Ketiga banner memakai title + detail persis `Sources/ExploreUI/Formatting.swift` (JI9);
addendum hanya menempatkannya (R1-05):

| Kondisi | Title | Detail |
|---|---|---|
| Dokumen tidak valid (`invalidJSON`) | `This file isn’t valid JSON` | `reason` dari JSONSerialization (`localizedDescription`) — contoh: `The data couldn’t be read because it is in the wrong format.` |
| Top-level bukan array (`jsonTopLevelNotArray`) | `JSON must be an array of objects` | `A top-level object and JSON Lines are not supported.` |
| Array item bukan object + fail (`jsonRowNotObject`) | `Unexpected value at array item N` | `Every array item must be a JSON object.` |

## 3. Lifecycle — Export sheet dengan JSON

```text
Export sheet dibuka (default CSV, FROZEN W7)
  │  pilih JSON di segmented Format
  ▼
Format JSON — section CSV-only disembunyikan; blok "JSON values" tampil (JE-01)
  │  destination default berganti ekstensi .json (JE-03)
  │  Export JSON
  ▼
Destination guard + overwrite 2-step + artifact (FROZEN W7a/W7b/W7c — tidak berubah)
```

**Aturan lifecycle**

- CSV tetap default dan varian CSV **persis FROZEN W7**; selector hanya menambah satu opsi.
- Ganti format **tidak** mengubah destination yang sudah diketik pengguna kecuali ekstensi
  default saat pertama kali dibuka; memvalidasi ulang tetap lewat `validate()` yang ada.
- Overwrite, source protection, direktori ditolak, partial-dataset chip — semuanya FROZEN;
  JSON tidak menambah polisi.

## 4. Copy deck — Export sheet, JSON

### 4.1 Format section

| Lokasi | String | Catatan |
|---|---|---|
| Group title | `Format` (tetap) | — |
| Selector | segmented `CSV` · `JSON` | Menggantikan chip statis `CSV` |
| Hint (CSV terpilih) | copy FROZEN W7 (inherit delimiter/encoding/quote) | Tidak berubah |
| Hint (JSON terpilih) | `JSON has no delimiter, quote, or header options. The file is written as UTF-8.` | JE2 |

### 4.2 Blok "JSON values" (menggantikan section Values untuk JSON)

| Baris | String | Sumber perilaku |
|---|---|---|
| Judul group | `JSON values` + chip `fixed semantics` | — |
| Baris 1 | `The file is a top-level array of objects, in dataset column order.` | `JSONExport` |
| Baris 2 (kv) | `Null → JSON null · "" → "" (quoted) · true/false → native · numbers → native · dates → ISO-8601` | DEC-BRIEF-22 |
| Hint | `Cells that are null are written as JSON null. An empty string stays "". Values that cannot be JSON numbers — not-a-number, infinity — stop the export with an error instead of writing invalid JSON.` | `invalidOperation` non-finite; **setiap sel null** → JSON null (bukan hanya sel dari null token — R1-04) |
| Hint 2 | `Sub-second precision is not written: dates use ISO-8601, the same as the CSV ISO export.` | Caveat P5-008 |

### 4.3 Destination & footer

| Lokasi | String | Catatan |
|---|---|---|
| Destination default | `<base>_clean.json` saat JSON terpilih | JE3 |
| Footer note | `New file by default · overwrite asks first · source protected` (tetap) | FROZEN |
| Primary button | `Export JSON` (saat JSON) / `Export CSV` (saat CSV) | Paralel FROZEN |

### 4.4 Error JSON export (copy untuk `[UI]`; state = FROZEN error banner)

| Kondisi | Title | Detail |
|---|---|---|
| Destination = source file / direktori / existing tanpa overwrite | copy FROZEN W7a/W7b/W7c | Tidak berubah |
| Non-finite decimal | `This dataset cannot be written as JSON` | `A decimal column contains not-a-number or infinity. JSON has no representation for these values.` |

## 5. Announcement (VoiceOver / `UIAccessibility`)

| Peristiwa | Announcement |
|---|---|
| File `.json` dipilih di import sheet | `JSON file selected. Delimiter, quote, header, and null token options are not used for JSON.` |
| Format export berganti ke JSON | `JSON format selected. Delimiter, encoding, quote, header, and null options are not used; the file is written as UTF-8.` |
| Format export berganti ke CSV | `CSV format selected.` |
| Chip warning report muncul | Tidak ada announcement khusus — chip sudah dalam AX tree report (pola FROZEN W2) |

## 6. Copy yang **tidak** diubah addendum ini

- Semua copy FROZEN W1/W2 untuk CSV/TSV (delimiter, header, quote, escape, decimal,
  thousands, null tokens, empty-string policy, malformed radios, preview banner, report).
- Semua copy FROZEN W7 untuk export CSV (inherit hint, null representation, date format,
  decimal/thousands, estimate, overwrite, source protection, artifact panel).
- Error copy `invalidJSON` / `jsonTopLevelNotArray` / `jsonRowNotObject` yang sudah ada di
  `Sources/ExploreUI/Formatting.swift` (dirujuk, bukan ditulis ulang).
