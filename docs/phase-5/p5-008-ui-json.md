# TASK-P5-008-UI — [UI] JSON import/export chrome — bukti implementasi

> **Tanggal:** 2026-12-05 · **Baseline:** P5-008 engine (schema v6, verify 517/517) +
> addendum FROZEN `docs/design/p5/addendum-json/` (P5-J1…P5-J9, DEC-BRIEF-24).
> **Verifikasi:** `scripts/verify.sh` **534/534** (517 baseline + 14 test chrome + 3 test
> DEC-BRIEF-25) — pasca-ratifikasi DEC-BRIEF-25 (2026-12-05).

## 1. Cakupan yang diimplementasikan

**Import sheet — varian JSON (JI1–JI9):**
- Deteksi format via ekstensi (`ImportDraft.applyFormatDetection`): `.json` → judul
  `Import JSON` + chip `JSON`; tanpa dropdown format manual (JI1). File picker menerima
  `.json` (`UTType.json`).
- Section CSV-only **tidak dirender** untuk JSON (bukan disabled): Parsing, Numbers & dates,
  Missing values hilang dari DOM → tidak bisa menerima fokus (JI2). Pemetaan resmi:
  `ImportSheetSection.visible(for:)` (internal, diuji).
- **Structure group** copy statis (JI3/JI6): `Top level: array of objects` + hint
  `A top-level object and JSON Lines are not supported.` + nested copy + banner info
  key order — tanpa picker/radio.
- **Decoding group** (JI4/JI5, JSON saja): Encoding picker 3 opsi (UTF-8 default · UTF-16 ·
  UTF-32, DEC-BRIEF-24) + Date format + Locale + hint all-values-parse. CSV/TSV memakai
  group FROZEN persis (Encoding di Parsing, dates di Numbers & dates) — tidak ada duplikasi.
- **Missing values → banner info tetap** (JI2) dengan copy `json-copy.md` §2.5 verbatim.
- Malformed rows radio FROZEN + hint `Applies to array items that are not objects.` (JI8);
  error dokumen memakai copy `Formatting.swift` persis (JI9 — `invalidJSON`,
  `jsonTopLevelNotArray`, `jsonRowNotObject`).
- Warning JSON (JI7, DEC-BRIEF-24/25): **note per-kolom** baris kedua di sel nama kolom
  (`nested → JSON text`, `N beyond 64-bit → text`, `mixed kinds → text`, `ISO-8601`, `—`)
  + glyph ⚠ + **chip counted di report** dari `ImportReport.issues` nyata. Angka
  out-of-range = `ImportIssue.affectedValues` (DEC-BRIEF-25, diratifikasi owner:
  engine menghitung nilai `.largeInteger` per kolom, **atas baris loaded**; fallback
  copy tanpa angka bila count `nil`).
- Dispatch preview/load/reload via `engine.importSource` (format `.json` tidak pernah lewat
  tokenizer CSV); `ExploreModel.importFull` + `loadFullFileForActivePartial` ikut dispatch.

**Export sheet — segmented CSV·JSON (JE1–JE5):**
- Segmented `CSV · JSON` menggantikan chip statis di section Format; CSV default (JE1).
- JSON tanpa opsi: section CSV-only (delimiter/encoding/quote/header + Values null/date/
  decimal) tidak dirender; blok **JSON values** copy statis `fixed semantics` (JE2).
- Destination default ikut ekstensi (`<base>_clean.json`) **hanya selama destination masih
  default**; path yang diketik pengguna tidak pernah ditimpa diam-diam (JE3).
- Dispatch `engine.exportJSON` dengan `JSONExportSettings(overwritePolicy:)` shared;
  overwrite 2-step / source protection / artifact panel FROZEN tidak berubah (JE4/JE8/JE9).
- Non-finite (`nan`/`inf`) → banner error copy FROZEN JE-08
  (`This dataset cannot be written as JSON`); tidak ada file ditulis.
- Tidak ada entry point JSON lain (JE5).

**Announcement (json-copy §5 verbatim):** pilih `.json` → `JSON file selected. …`;
format export → JSON/CSV → `JSON format selected. …` / `CSV format selected.` —
di-post via `AccessibilityAnnouncer` (NSAccessibility `.announcementRequested`).

## 2. Bukti rubrik §4 (wajib card `[UI]`)

### 2.1 AX tree native kedua sheet varian JSON — **PASS**

`swift run DataPrepApp --json-a11y-audit` → `docs/phase-5/ui-evidence/json/`
(`ax-tree.json` + `a11y-native-report.md`):

- **396 AX nodes / 105 identified** across 6 pass, semua membaca
  `AXUIElementCreateApplication(getpid())` (data VoiceOver nyata).
- Pass: Import JSON empty (62), Import JSON sample+warnings (152), Import JSON invalid
  document (66), Export JSON (42), Export JSON overwrite `.json` (26), Export JSON
  non-finite error (46).
- Semua kontrol §4 a11y teridentifikasi dengan spoken name; **kontrol CSV-only
  di-assert ABSEN** dari tree varian JSON (8 id import + 7 id export) — section
  visibility per format terbukti di DOM nyata, bukan disabled.
- Tidak ada interactive element dengan identifier tanpa nama (tanpa stop kosong).
- Focus notes terukur: import empty → `EX-IMP-CHOOSE`; import error → fokus pindah ke
  error banner (A3); export → `EX-EXP-DEST`; overwrite → Cancel dulu (A10).
- Announcement §5 terverifikasi: 7 announcement tercatat saat app berjalan dengan key
  window (posting NSAccessibility nyata), string verbatim §5.

### 2.2 Snapshot PNG light/dark — 10 PNG `docs/phase-5/ui-evidence/json/`

`swift run DataPrepApp --json-snapshots` (920×668 / 720×660 FROZEN, render offscreen
native): `ji02-import-json-empty-{light,dark}`, `ji04-import-json-sample-{light,dark}`
(sample parsed + note peringatan + chip counted dari data nyata),
`ji09-import-json-invalid-light`, `je03-export-json-{light,dark}`,
`je06-export-json-overwrite-{light,dark}` (destination `.json`), 
`je08-export-json-nonfinite-{light,dark}`.

### 2.3 Regression varian CSV — diff piksel nol di semua permukaan yang tak diubah FROZEN

Metode (PNG mengandung teks jam `modified today HH:mm`, jadi perbandingan antar-run
selalu berisik): build **HEAD dirender ulang dari git worktree** dan build baru dijalankan
**bersamaan** (`--snapshots`, fixture & snapshot dalam bucket menit yang sama), lalu
diff piksel per file:

- **30 dari 33 PNG `docs/phase-2/ui-evidence/` piksel-identik (diff nol)** — termasuk
  seluruh varian CSV/TSV import sheet (16–20, 25, 31–33) dan workspace.
- 3 PNG export sheet berubah (`21`, `22`, `30`) — persis delta yang dimandatkan FROZEN
  JE-01/JE-02: segmented `CSV·JSON` menggantikan chip statis (satu kontrol, bukan elemen
  tambahan); field CSV di bawahnya diperiksa visual tetap sama (Delimiter/Encoding/Quote/
  Header + caption). File 21 terverifikasi visual: segmented aktif di CSV, field CSV utuh.
- Varian CSV/TSV import sheet: **tidak satu piksel pun berubah** (JI-01/P5-J9 terpenuhi).

### 2.4 Test chrome — 14 test baru (`Tests/ExploreUITests/JSONChromeTests.swift`)

| Kelompok rubrik §4 | Test |
|---|---|
| Format detection ekstensi | `testJSONFileIsDetectedByExtensionAndTitleFollows`, `testTSVAndCSVDetectionUnchanged`, `testSwitchingToJSONResetsCSVOnlyFieldsToEngineDefaults`, `testPrefilledJSONURLKeepsRecordedSharedSettings` |
| Section visibility per format | `testJSONVariantHidesCSVOnlySectionsFromDOM`, `testCSVVariantKeepsFROZENSectionsExactly` |
| Destination ekstensi | `testDestinationDefaultExtensionFollowsFormatOnlyWhileUntouched`, `testJSONExportSkipsCSVCollisionValidationAndWritesJSON`, `testCSVExportValidationUnchanged` |
| Announcement (verbatim §5) | `testChoosingJSONFileAnnouncesVerbatimCopy`, `testChoosingCSVFileKeepsFROZENAnnouncement`, `testFormatSwitchAnnouncesVerbatimCopy` |
| Focus order tanpa stop kosong | `testJSONFocusOrderMatchesA11yPlanAndHasNoCSVStops` (+ bukti native: audit meng-assert kontrol CSV absen & tanpa elemen interaktif tanpa nama) |
| Dispatch engine + warning report | `testJSONPreviewDispatchesToJSONImportAndDerivesWarnings` |

Total verify: **534/534** (baseline 517 + 14 chrome + 3 DEC-BRIEF-25: count out-of-range
atas baris loaded, preview-limit count, additive/CSV-nil decode).

## 3. Deviasi tercatat (C2 — bukan improvisasi senyap)

1. **DEC-BRIEF-25 — DIRATIFIKASI OWNER 2026-12-05 (Opsi A; count atas baris loaded):**
   interim tanpa angka digantikan oleh `ImportIssue.affectedValues: Int?` (additive,
   `decodeIfPresent`; `ImportReport` tidak dipersist → tanpa schema bump) + counter
   `.largeInteger` per kolom di `JSONImport`; chip/note memakai angka bila count
   tersedia, fallback copy tanpa angka bila `nil` (never 0). Opsi C (hitung dari
   dataset) ditolak — digit-string tak bisa dibedakan dari string asli. Mock:
   `artifacts/design/dec-brief-25-angka-warning-out-of-range-json.html`; catatan:
   `docs/plan/decision-log.md`. Bukti: 3 test engine + test chrome fallback + AX audit
   re-run PASS (note `N beyond 64-bit → text` dan chip `N values beyond 64-bit kept as
   text` terbaca di tree; fixture bukti = 240 nilai nyata).
2. **Estimate (preflight) tetap tampil di varian JSON** — surface engine nyata
   (`preflightImport` berlaku untuk JSON); state-inventory tidak mencantumnya sebagai
   CSV-only, jadi disembunyikan justru tidak jujur.
3. **Glyph ✓ desain (kolom ketiga) tidak dirender untuk kolom bersih** — konsisten dengan
   implementasi FROZEN yang hanya menampilkan ⚠; note `—` tetap menandai kolom bersih.
4. **Singular chip copy** (`1 column with nested values`) ditambahkan untuk grammar;
   plural verbatim copy deck.
5. `NSOpenPanel.message` diperbarui menjadi "Choose a CSV, TSV, or JSON file." — diperlukan
   karena picker kini menerima `.json`.

## 4. Non-goals dijaga

JSON Lines/streaming; nested relational; schema v7; perubahan `Operation`/engine; entry
point I/O baru; token/warna/ukuran baru (`tokens.md` tidak disentuh); varian CSV/TSV
digambar ulang. Sheet tetap 920×668 / 720×660.
