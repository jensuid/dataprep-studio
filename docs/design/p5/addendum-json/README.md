# P5 Addendum JSON — Import/export chrome untuk JSON (Explore)

> **Card:** `TASK-P5-008-UI-DESIGN` · **Mode:** desain (bukan coding) · **Baseline:** P5-008
> engine DONE 2026-12-04 (`docs/phase-5/p5-008-json.md`; schema **v6**; `verify.sh` **517/517**;
> tag `p5-gate` tetap).
> **Status: DRAFT — BUKAN FROZEN.** Addendum ini belum punya review independen §7 dan belum
> punya owner visual sign-off. Jangan buka card `[UI]` JSON sebelum reviewer menulis laporan
> dan owner mencatat entri FROZEN addendum di `docs/design/FROZEN.md`.
> **Tidak diubah:** `Sources/`, `Tests/`, `Package.swift`, `scripts/`, `docs/design/tokens.md`,
> `docs/design/FROZEN.md`, artefak FROZEN `docs/design/explore/` (import/export sheet CSV),
> `docs/design/p5/` (15 frame + 18 crop + prototype), `docs/design/p5/addendum/`
> (P5-DESIGN-2), `docs/implementation/`, `docs/phase-5/`.
> **Q1 tetap netral:** addendum ini tidak menyentuh warna/ikon node (tidak ada node baru —
> JSON adalah format source/export, bukan `NodeKind`).

---

## 1. Mengapa addendum ini ada

TASK-P5-008 (engine JSON) landed **tanpa UI chrome** secara sengaja: FROZEN P5 dan FROZEN
Explore tidak mengenal format JSON di import sheet maupun export sheet, dan C1/C2 melarang
mengimprovisasi UI tanpa kontrak desain. Residual di STATE.md mencatat persis ini:

> *"Explore import sheet masih CSV/TSV; `exportJSON` belum punya entry point UI. Card `[UI]`
> butuh addendum desain (format selector, nested-policy copy, export format) + snapshot/AX
> evidence sebelum coding (C1/C2)."*

Addendum ini kecil dan **tidak mendesain ulang** sheet Explore:

- **Import sheet** (FROZEN Explore W1/W2, 920×668): hanya **varian isi** ketika file yang
  dipilih berekstensi `.json`. Ukuran sheet, dua kolom (form 420 px + sample), footer,
  preview limit 5.000, dan seluruh perilaku staged preview **tidak berubah**. Section CSV-only
  disembunyikan (bukan digambar ulang); section yang tetap berlaku dipertahankan persis
  FROZEN (Encoding, Dates, Malformed rows, Column types, report).
- **Export sheet** (FROZEN Explore W7/W7a/W7b/W7c, 720×660): satu **format selector**
  `CSV | JSON` di section Format yang sudah ada. JSON memakai **semantik tetap** dari
  DEC-BRIEF-22 (tanpa opsi baru); destination guard, overwrite 2-step, source protection,
  artifact panel — semuanya persis FROZEN.
- **Tidak ada token baru.** Semua warna/tipe/spasi dari `docs/design/tokens.md`; sheet
  memakai CSS identik dengan `docs/design/explore/wireframes.html` (diff harus menunjukkan
  hanya konten baru, bukan style baru).
- **Tidak ada perubahan engine.** Semua perilaku yang diklaim addendum ini sudah ada di
  `Sources/DataEngine/JSONImport.swift` / `JSONExport.swift` / `DataEngine.swift` (schema v6).
  Addendum mendeskripsikan chrome di atasnya, bukan kontrak baru.

## 2. Artefak & cara review

| File | Isi | Status |
|---|---|---|
| `README.md` | Scope, keputusan, ringkasan, open questions, yang tidak diklaim | Review |
| `json-copy.md` | Copy deck English: import JSON (title, structure, warnings, errors) + export JSON (format selector, value semantics, footer) + lifecycle/announcement | Review |
| `state-inventory.md` | Matriks state `JI-01…JI-12` (import) + `JE-01…JE-09` (export), trigger, aksi, source kontrak, traceability ke bukti | Review |
| `wireframes.html` | Frame sheet terukur: JI-01…JI-05, JE-01…JE-03; light/dark; crop warning | Review |
| `prototype.html` | Prototype interaktif: pilih file `.csv/.tsv/.json` → section menyesuaikan; export CSV↔JSON; theme toggle | Review |
| `a11y-keyboard.md` | Focus order, key map, label/value, announcement, target, kontras | Review |
| `review-checklist.md` | Keputusan JI/JE, rubrik reviewer independen §7, bukti yang wajib saat `[UI]` | Review |

**Cara review yang disarankan**

1. Buka `wireframes.html`; cocokkan setiap frame JI/JE terhadap `state-inventory.md` (state
   yang diklaim harus punya frame/crop atau **referensi FROZEN eksplisit** — state yang tidak
   berubah sengaja tidak digambar ulang agar diff terlihat).
2. Buka `prototype.html`; klik file `orders.json` di import sheet dan amati section Parsing/
   Numbers/Missing hilang, Structure + Decoding (Encoding + Dates) + Malformed tersisa; lalu tab Export
   dan ganti CSV → JSON sambil memeriksa copy value semantics. Toggle tema.
3. Baca `json-copy.md`; cocokkan setiap string dengan perilaku engine nyata
   (`docs/phase-5/p5-008-json.md` §1–§2, `Sources/DataEngine/JSONImport.swift`,
   `Sources/ExploreUI/Formatting.swift` untuk error copy yang sudah ada).
4. Baca `a11y-keyboard.md`; tab melalui kedua sheet tanpa mouse; cek tidak ada focus trap.
5. Tulis temuan di file review terpisah pada sesi berikutnya (S2/S6), **jangan edit artefak
   ini**. Owner visual sign-off → entri FROZEN addendum (dibuat S2/owner) → card `[UI]` JSON
   dibuka.

## 3. Keputusan addendum (ringkas)

| # | Keputusan | Alasan / acuan |
|---|---|---|
| JI1 | Format import **mengikuti ekstensi file** (`.json` → judul `Import JSON`, chip `JSON`); **tanpa dropdown format manual** | Konsisten dengan deteksi TSV hari ini (`ImportSheetView.title`); format adalah properti file, bukan pilihan yang bisa lepas dari file nyata. Kegagalan format-salah tetap tertangani engine (`importCSV` menolak `.json`, sebaliknya) |
| JI2 | Section CSV-only **disembunyikan** untuk JSON: Parsing (delimiter/header/quote/escape), Numbers (decimal/thousands), Missing values (null tokens/empty-string policy) | Engine mendokumentasikan field-field ini diabaikan untuk JSON (`CSVImportConfig` doc; `p5-008-json.md` §2: `"NA"` tetap string `NA`, `""` tetap empty). Menampilkannya = menawarkan kontrol yang tidak melakukan apa pun |
| JI3 | **Missing values diganti banner info tetap**: hanya JSON `null`/key absen = null; `""` tetap empty string | DEC-BRIEF-22; mencegah salah paham "null tokens hilang" sebagai bug |
| JI4 | **Encoding tetap picker** (UTF-8 default; UTF-16/UTF-32 tersedia) | Engine honour `config.encoding` untuk JSON (RFC 8259 memperbolehkan UTF-8/16/32); field bersama yang berlaku, bukan CSV-only |
| JI5 | **Dates tetap**: Date format + Locale; copy diperjelas "hanya inferred bila **semua** nilai kolom parse (ISO-8601 atau format terdeklarasi)" | `dateFormats` tetap otoritatif untuk JSON (caveat P5-008); locale dipakai date parsing |
| JI6 | **Nested policy = copy statis, tanpa kontrol**: `NestedValuePolicy` punya **satu case** (`compactJSONString`, DEC-BRIEF-22) | Picker dengan satu opsi adalah kontrol palsu; copy menjelaskan akibat, warning `json.nestedValue` muncul di report |
| JI7 | Warning `json.nestedValue` / `json.numberOutOfRange` / `json.mixedTypes` muncul sebagai **note per-kolom di tabel Column types + chip counted di report** — tanpa kind banner baru | Report/issues sudah bounded dan counted (FROZEN W2); konsisten dengan quarantine/skip count yang ada |
| JI8 | Malformed rows (fail/skip/quarantine) **tidak berubah**; hint JSON: "Applies to array items that are not objects." | Kontrak `jsonRowNotObject`/`json.malformedRow` engine; polisi sama, objek berbeda |
| JI9 | Error dokumen (`invalidJSON`, `jsonTopLevelNotArray`) memakai **copy yang sudah ada** di `Formatting.swift` — addendum tidak menambah state error baru | Sudah terlandi; card `[UI]` hanya perlu memastikan file picker menerima `.json` |
| JE1 | Export format = **segmented `CSV | JSON`** di section Format yang sudah ada; CSV tetap default | Section Format sudah ada (chip "CSV" statis saat ini); selector menggantikan chip statis; CSV default menjaga FROZEN |
| JE2 | JSON export **tanpa opsi**: Encoding UTF-8 tetap, tanggal ISO-8601, `null`→JSON null, `""` tetap `""`, boolean/angka native; delimiter/quote/header/null-repr disembunyikan | DEC-BRIEF-22 menetapkan semantik tetap; non-finite (`nan`/`inf`) menolak export dengan error (`invalidOperation`) — copy jujur, bukan opsi |
| JE3 | **Nama file default ikut format**: `orders_clean.json` saat JSON dipilih | Mencegah file `.csv` berisi JSON; konsisten dengan ekstensi yang divalidasi engine |
| JE4 | Overwrite 2-step, source protection, artifact panel **tidak berubah** — referensi FROZEN W7a/W7b/W7c | Destination guard engine dipakai bersama (`exportJSON` reuse guard); tidak ada polisi baru |
| JE5 | Tidak ada entry point JSON baru di tempat lain (menu, drag-drop, toolbar) | Import/export sheet adalah satu-satunya jalur I/O di Explore (FROZEN); menambah jalur lain = scope baru |

## 4. Open questions untuk owner — **DIPUTUSKAN DEC-BRIEF-24 (2026-12-05)**

| # | Pertanyaan | Keputusan owner |
|---|---|---|
| Q-J1 | Encoding picker JSON: tiga opsi (UTF-8/16/32, engine-support) atau UTF-8 saja? | **Tiga opsi (Opsi A)** — engine sudah honour encoding; menyembunyikan UTF-16/32 berarti membatasi engine tanpa alasan UI. Salah pilih gagal clean via `unsupportedEncoding` (never silent). |
| Q-J2 | Chip report nested: teks `2 columns with nested values` vs daftar nama kolom di note per-kolom saja? | **Keduanya (Opsi A)** — chip counted di report + note per-kolom; murah dan konsisten dengan pola report FROZEN. |

Kedua keputusan = **nol perubahan artefak** (addendum sudah ditulis untuk Opsi A).
Riwayat: `docs/plan/decision-log.md` DEC-BRIEF-24.

## 5. Yang **tidak** diklaim addendum ini

- JSON Lines, streaming, array raksasa — **ditolak DEC-BRIEF-22**; import membaca seluruh
  dokumen; preflight >1 MB tetap heuristik (rows ≈ bytes/128, columns unknown).
- Nested relational modeling, flattening, atau policy nested kedua.
- Schema v7 atau perubahan `Operation`/engine apa pun.
- Pivot, expression language, unified shell Explore↔Prepare.
- Token/warna/ukuran baru; perubahan `tokens.md`; keputusan Q1.
- Bukti AX/VoiceOver/keyboard native — **rencana** di `a11y-keyboard.md`; bukti wajib
  dihasilkan saat card `[UI]` (pola yang sama dengan P5-004/005/006).
- Perilaku engine baru (semua yang diklaim sudah teruji 517/517 di P5-008).

## 6. Ringkasan dampak layout (untuk reviewer cepat)

```text
Import sheet (920×668, FROZEN Explore W1/W2)
  file .csv/.tsv → sheet FROZEN persis (tidak digambar ulang)
  file .json     → title/chip JSON
                 ├─ File            (tetap)
                 ├─ Structure       (BARU: top-level fixed + nested copy)  ← menggantikan Parsing
                 ├─ Decoding        (BARU grupnya, JSON saja: Encoding + Date format + Locale;
                 │                   CSV/TSV memakai group FROZEN — Encoding di Parsing,
                 │                   dates di Numbers & dates)
                 ├─ Missing values  → banner info tetap (JI3)
                 ├─ Malformed rows  (tetap + hint JSON)
                 └─ Sample/report/Column types (tetap + note peringatan JSON)

Export sheet (720×660, FROZEN Explore W7)
  Format: chip statis "CSV" → segmented [CSV|JSON]
  JSON terpilih → Delimiter/Encoding/Quote/Header/Values(null,date,decimal) disembunyikan
               → blok "JSON values" semantik tetap (JE2)
  Destination/overwrite/source protection/artifact → FROZEN, tidak berubah
```
