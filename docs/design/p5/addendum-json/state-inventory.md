# P5 addendum JSON — State inventory

> **Card:** `TASK-P5-008-UI-DESIGN` · **Status: DRAFT — BUKAN FROZEN.**
> Matriks state untuk chrome JSON di import sheet (`JI-*`) dan export sheet (`JE-*`) Explore.
> Setiap state yang diklaim punya bukti: frame/crop di `wireframes.html`, layar di
> `prototype.html`, atau **referensi eksplisit ke state FROZEN yang tidak berubah**.
> Kolom **Source** = kontrak/model yang membuat state itu nyata, bukan state dekoratif.
> Prinsip yang sama dengan addendum P5-DESIGN-2: state FROZEN yang tidak berubah **tidak
> digambar ulang** — reviewer membandingkan diff, bukan mengandalkan gambar baru.

---

## 1. Region & komponen baru

| Kode | Region | Komponen | Catatan |
|---|---|---|---|
| JI | Import sheet, varian JSON | judul/chip + Structure group + banner info missing + note peringatan di Column types/report | Sheet 920×668 FROZEN; dua kolom & footer tidak berubah |
| JI-ST | Structure group | 2 baris copy + info banner key order | Menggantikan group Parsing saat `.json` |
| JI-W | Warning surface | note per-kolom di bawah nama kolom + glyph ⚠ (Column types) + chip counted (report) | Tanpa kind banner baru; kolom glyph grid FROZEN tidak diubah (R1-03) |
| JE | Export sheet, varian JSON | segmented Format + blok JSON values + destination ekstensi | Sheet 720×660 FROZEN |
| JE-F | Format selector | segmented `CSV · JSON` | Menggantikan chip statis `CSV` |

```text
Import sheet (FROZEN Explore W1/W2)
├─ sheet-head (title/chip berganti per format)
├─ sheet-body
│  ├─ kolom form (420 px, FROZEN)
│  │  ├─ File                 (tetap)
│  │  ├─ Structure            (BARU, JSON saja)
│  │  ├─ Parsing              (CSV/TSV saja — FROZEN; termasuk Encoding)
│  │  ├─ Decoding             (JSON saja: Encoding + Date format + Locale, chip `shared`)
│  │  ├─ Numbers & dates      (CSV/TSV saja — FROZEN; CSV/TSV tidak mengenal Decoding)
│  │  ├─ Missing values       (CSV/TSV FROZEN) → banner info (JSON)
│  │  └─ Malformed rows       (tetap + hint JSON)
│  └─ kolom sample (FROZEN) + report/Column types (+ note JSON)
└─ sheet-foot (FROZEN; tombol primary label tetap "Load full file")

Export sheet (FROZEN Explore W7)
├─ Destination              (tetap; ekstensi default ikut format)
├─ Format                   chip statis → segmented CSV|JSON
├─ Format fields CSV        (delimiter/encoding/quote/header — CSV saja)
├─ JSON values              (BARU, JSON saja; semantik tetap)
├─ Values (null/date/dec)   (CSV saja — FROZEN)
└─ Estimate & warnings      (tetap)
```

---

## 2. Import sheet — state JSON

| ID | Region | State | Trigger nyata | Yang tampil | Aksi | Source | Bukti |
|---|---|---|---|---|---|---|---|
| JI-01 | JI | CSV/TSV baseline (unchanged) | file `.csv`/`.tsv` dipilih | sheet FROZEN W1/W2 persis | preview/load | FROZEN Explore | **reference FROZEN** |
| JI-02 | JI | File `.json` dipilih, belum preview | `Choose file…` → `.json` | title `Import JSON`; chip `JSON`; Parsing/Numbers/Missing **tidak dirender**; Structure + Decoding (Encoding + Dates) + Malformed tampil; sample empty state FROZEN | preview/load/cancel | `ImportFileFormat.json`; deteksi ekstensi | **JI-01 frame** |
| JI-03 | JI-ST | Structure copy | bagian dari JI-02 | `Top level: array of objects` + nested copy + info banner key order | baca saja (tanpa kontrol) | DEC-BRIEF-22; `JSONKeyOrder` | **JI-01 frame** |
| JI-04 | JI | Sample parsed, kolom bersih | `Preview first 5,000 rows` sukses | sample grid FROZEN; report counts FROZEN; Column types tanpa note JSON | load/override | `JSONImport` | **JI-02 frame** |
| JI-05 | JI-W | Nested warning | kolom berisi object/array | note `nested → JSON text` di baris kolom; chip `2 columns with nested values` | review/override | `json.nestedValue` sekali per kolom | **JI-02 frame + CROP-JI1** |
| JI-06 | JI-W | Number out of range | integer > Int64 di kolom | note `4 beyond 64-bit → text`; chip counted | review/override | `json.numberOutOfRange` | **CROP-JI1** |
| JI-07 | JI-W | Mixed kinds | kolom campur kind | note `mixed kinds → text`; chip counted | review/override | `json.mixedTypes` | **CROP-JI1** |
| JI-08 | JI | Malformed policy JSON | radio fail/skip/quarantine | radio FROZEN + hint `Applies to array items that are not objects.`; fail → banner error `jsonRowNotObject` | pilih policy/preview | `MalformedRowPolicy` (shared) | **CROP-JI2** |
| JI-09 | JI | Dokumen tidak valid / bukan array | file rusak / top-level object | banner error copy `Formatting.swift` yang sudah ada (`This file isn't valid JSON` / `JSON must be an array of objects`); fokus ke error | dismiss/choose | `invalidJSON` / `jsonTopLevelNotArray` | **CROP-JI2** |
| JI-10 | JI | Type override pada JSON | ubah tipe kolom di tabel | perilaku FROZEN W2 (override + invalid-value policy + conversion report); nilai source tetap | override/apply | `columnTypeOverrides` shared | **reference FROZEN** |
| JI-11 | JI | Preview limit / partial | dataset > 5.000 | copy FROZEN W2 (`rows not loaded (preview limit)`); `isPartial` dari report | load full | `previewRowLimit` shared | **reference FROZEN** |
| JI-12 | Layout | Dark | appearance | token dark FROZEN; note warning `warning-text`; tidak ada hard-code | toggle | FROZEN #4 | **JI-03 frame** |
| JI-13 | A11y | Keyboard/AX | Tab/Enter | focus order FROZEN sheet; field yang disembunyikan tidak menerima fokus; label Structure statis; announcement pilih `.json` | semua aksi | `a11y-keyboard.md` | **prototype** |

**Catatan JI-02:** menyembunyikan section berarti **tidak ada di DOM** (bukan disabled atau
collapsed) — sama dengan disiplin kolom hidden di grid FROZEN. Field yang disembunyikan
tidak boleh menerima fokus keyboard dan tidak boleh dikirim dalam config yang terekam
(nilainya tetap default engine dan tidak bermakna untuk JSON).

---

## 3. Export sheet — state JSON

| ID | Region | State | Trigger nyata | Yang tampil | Aksi | Source | Bukti |
|---|---|---|---|---|---|---|---|
| JE-01 | JE | CSV baseline (unchanged) | default / pilih CSV | sheet FROZEN W7 persis; selector menampilkan `CSV` aktif | export | FROZEN Explore | **reference FROZEN** |
| JE-02 | JE-F | Format selector | sheet dibuka | segmented `CSV · JSON`; `CSV` aktif default; menggantikan chip statis | pilih format | `ExportDraft` (chrome) | **JE-01 frame (crop)** |
| JE-03 | JE | JSON terpilih | pilih `JSON` | delimiter/encoding/quote/header **tidak dirender**; Values (null/date/decimal) tidak dirender; blok `JSON values` tampil; hint Format JSON | export/cancel | DEC-BRIEF-22 semantik tetap | **JE-01 frame** |
| JE-04 | JE | JSON values copy | bagian dari JE-03 | judul `JSON values` + chip `fixed semantics`; baris semantik + hint non-finite + hint sub-detik | baca saja | `JSONExport` | **JE-01 frame** |
| JE-05 | JE | Destination ekstensi ikut format | pilih JSON saat destination masih default | default `<base>_clean.json`; destination yang sudah diketik pengguna tidak ditimpa diam-diam | edit/choose | JE3 | **JE-01 frame** |
| JE-06 | JE | Overwrite / replace (unchanged) | destination existing | FROZEN W7a/W7b persis (2-step, fokus Cancel, `Replace file`) | replace/choose another | destination guard shared (`exportJSON` reuse) | **reference FROZEN** |
| JE-07 | JE | Source protection (unchanged) | destination = source | FROZEN W7c persis; direktori ditolak | choose another | `SourcePathSafety` shared | **reference FROZEN** |
| JE-08 | JE | Non-finite error | kolom decimal berisi nan/inf | banner error `This dataset cannot be written as JSON` + detail; tidak ada file ditulis | dismiss/choose another | `invalidOperation` non-finite | **CROP-JE1** |
| JE-09 | JE | Artifact sukses (unchanged) | export selesai | FROZEN artifact panel; nama file `.json`; bytes nyata | show finder/done | `ExportArtifact` | **reference FROZEN** |
| JE-10 | Layout | Dark | appearance | token dark FROZEN; segmented/kv terbaca | toggle | FROZEN #4 | **JE-02 frame** |
| JE-11 | A11y | Keyboard/AX selector | Tab/arrow/Enter | segmented native; label `Export format`, value `JSON`/`CSV`; announcement saat berganti; fokus tetap; target 24 | semua aksi | `a11y-keyboard.md` | **prototype** |
| JE-12 | JE | Partial dataset chip (unchanged) | dataset parsial | chip `partial dataset` FROZEN + warning export partial | export/cancel | FROZEN W7 | **reference FROZEN** |

**Catatan JE-02:** selector menggantikan chip statis `CSV` — bukan elemen tambahan. Diff
markup vs `docs/design/explore/wireframes.html` W7 harus menunjukkan: satu segmented baru,
section CSV-only dibungkus kondisi format, blok JSON values baru. Tidak ada perubahan lain.

---

## 4. Transisi penting

```text
Import
  csv/tsv (FROZEN) ──pilih .json──► Import JSON (JI-02) ──preview──► sample parsed
       ▲                                │                              │
       │                                ├─ dokumen invalid ──► banner error (JI-09)
       │                                ├─ item bukan object + fail ──► banner (JI-08)
       │                                └─ ganti file non-JSON ──► kembali FROZEN
       └──────────────────────────────────────────────────────────────┘

Export
  CSV (FROZEN default) ──pilih JSON──► JSON values (JE-03) ──Export JSON──►
       ▲                                  │                                guard/overwrite/artifact
       │                                  └─ non-finite ──► error banner (JE-08)
       └──────── pilih CSV ──────────────┘
```

---

## 5. State yang **tidak** diklaim

- JSON Lines / streaming / array raksasa (ditolak DEC-BRIEF-22); progress import JSON
  berbeda dari CSV.
- Nested relational, flattening, policy nested kedua, atau picker nested-policy.
- Schema v7; perubahan `Operation`; diagnostics engine baru di luar kode P5-008 yang sudah
  ada (`json.nestedValue`, `json.numberOutOfRange`, `json.mixedTypes`, `json.malformedRow`,
  `jsonRowNotObject`, `invalidJSON`, `jsonTopLevelNotArray`).
- Entry point JSON di luar dua sheet (menu, drag-drop, toolbar, CLI).
- Duplicate-key handling sebagai fitur (last value wins — info banner saja).
- Benchmark large-file; preflight JSON tetap heuristik engine.
- Bukti AX/VoiceOver/keyboard native — rencana di `a11y-keyboard.md`; bukti wajib saat `[UI]`.

---

## 6. Traceability state → bukti

| State | Bukti | State | Bukti |
|---|---|---|---|
| JI-01 CSV baseline | **FROZEN reference** | JE-01 CSV baseline | **FROZEN reference** |
| JI-02 file .json | JI-01 frame | JE-02 format selector | JE-01 frame (crop) |
| JI-03 structure copy | JI-01 frame | JE-03 JSON terpilih | JE-01 frame |
| JI-04 sample parsed | JI-02 frame | JE-04 JSON values copy | JE-01 frame |
| JI-05 nested warning | JI-02 + CROP-JI1 | JE-05 destination .json | JE-01 frame |
| JI-06 out of range | CROP-JI1 | JE-06 overwrite | **FROZEN reference** |
| JI-07 mixed kinds | CROP-JI1 | JE-07 source protection | **FROZEN reference** |
| JI-08 malformed JSON | CROP-JI2 | JE-08 non-finite error | CROP-JE1 (prototype, banner demo `p-exp-nonfinite`) |
| JI-09 invalid document | CROP-JI2 | JE-09 artifact | **FROZEN reference** |
| JI-10 type override | **FROZEN reference** | JE-10 dark | JE-02 frame |
| JI-11 preview limit | **FROZEN reference** | JE-11 keyboard/AX | prototype |
| JI-12 dark | JI-03 frame | JE-12 partial chip | **FROZEN reference** |
| JI-13 keyboard/AX | prototype | — | — |

**Tidak ada state tanpa bukti.** State FROZEN yang tidak berubah dirujuk eksplisit; hanya
enam frame + tiga crop yang digambar baru, karena itu saja yang berubah.

**Catatan penamaan (R1-09):** nomor pada section `wireframes.html` (JI-01/JI-02/JI-03,
JE-01/JE-02) adalah **ordinal frame**, bukan ID state — state JI-01 (CSV baseline) misalnya
adalah reference FROZEN, sedangkan frame "JI-01" menggambarkan state JI-02. Pemetaan resmi
adalah tabel traceability di atas; label ganda ini dipertahankan agar diff terhadap FROZEN
mudah dibaca, jangan dibaca sebagai ID state.
