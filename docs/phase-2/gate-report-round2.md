# Laporan Gate P2 (round 2) — Data Engine & Explore

- **Tanggal:** 2026-12-01 (Asia/Jakarta)
- **Reviewer:** sesi/agent independen `p2-gate-reviewer-r2` — tidak menulis kode yang direview, tanpa konteks percakapan sesi implementasi
- **Commit yang direview:** `ece4f46` (HEAD, `main`); riwayat: `4890a0f` (remediasi) ← `c2accd0` (gate r1 FAIL) ← `1efa326`/`bb32045` (P2-004)
- **Keadaan tree sebelum review:** bersih (`git status --short` kosong); `git log --oneline -6`: `ece4f46`, `4890a0f`, `c2accd0`, `1efa326`, `bb32045`, `5a6cd81`
- **Sifat review:** read-only. Satu-satunya file yang ditulis reviewer adalah laporan ini. Semua probe dijalankan di `/tmp` (package SPM terpisah + path dependency), lalu dihapus.
- **Keputusan akhir:** rekomendasi reviewer di bawah; **PASS/FAIL tetap diratifikasi owner**.

---

## VERDICT: **FAIL**

Tidak ada **blocking baru**, dan B-01..B-04 (blocking r1) **terbukti tertutup** oleh probe independen. Namun verifikasi r1 yang wajib ditutup sebelum gate round 2 tidak semuanya benar-benar tutup:

1. **M-03 hanya PARTIAL.** Round-trip null/empty/literal hanya benar pada konfigurasi default. Dengan `emptyStringPolicy: .emptyString` (konfigurasi publik yang didukung §4.2), null diekspor sebagai field kosong dan **kembali sebagai empty string** — silent semantic change. Dengan `nullRepresentation` kustom yang bukan missing token, null dan nilai literal menjadi byte identik (`MISSING`) sehingga null hilang saat re-import. Tidak ada validasi/warning, padahal r1 meminta “validasi `nullRepresentation` … jika ambigu, tolak/warn”.
2. **M-04 hanya PARTIAL.** Date (`yyyy-MM-dd`) dan decimal `8.0` lulus. Tetapi `decimalSeparator: ","`/`thousandsSeparator` yang terekam tidak dihormati export: nilai `8,5` diekspor `8.5`, re-import dengan settings terekam berubah `.decimal` → `.string`. Export bahkan tidak memiliki opsi decimal/thousands (§4.8).
3. **Major baru:** `schemaOverride` **tetap meng-commit mutasi** (tipe kolom berubah, nilai di-override) sebelum melempar `CancellationError`. Tidak crash lagi, tetapi operasi yang dilaporkan gagal sudah mengubah dataset (§5.4 cancellation/stale-result).
4. **Major baru:** dataset hasil `invalidValuePolicy: .rejectOperation` + override `.keepOriginal` menjadi **tidak bisa di-reload** (`ImportError.conversionRejected`), sehingga handle yang sudah dievict tidak dapat dipulihkan (§5.6).
5. **Kepatuhan ledger:** deferral **M-05 tidak diratifikasi** di `docs/plan/decision-log.md`; DEC-BRIEF-11 hanya menyebut M-06/M-07/M-09/M-10. STATE tetap menyatakan “M-05/M-06/M-07/M-09/M-10 didefer resmi (DEC-BRIEF-11)” dan “Keputusan Tertunda: Tidak ada”. Perubahan semantik import (quoted field = literal) juga tidak pernah masuk DEC-BRIEF (§8/A2), padahal mengubah arti `EmptyStringPolicy` yang terdokumentasi.

Standar verdict yang diberikan menempatkan PASS-WITH-CAVEATS hanya jika major yang terbuka **sudah diratifikasi deferralnya**. Karena M-03/M-04 diklaim “FIXED” (bukan didefer) dan sisa major baru tidak punya ratifikasi, **PASS maupun PASS-WITH-CAVEATS tidak dapat direkomendasikan**. Ini bukan penolakan terhadap remediasi B-01..B-04 yang nyata dan terbukti; ini penolakan terhadap klaim “M-01..M-04 FIXED” dan terhadap gate yang ditutup di atas major yang belum diratifikasi.

---

## 1. Eksekusi verifikasi

### 1.1 `./scripts/verify.sh` (jalur resmi)

```
$ ./scripts/verify.sh
verify: swift build
error: 'swift-data-prep': Invalid manifest (compiled with: [... swiftc ... Package.swift ...])
sandbox-exec: sandbox_apply: Operation not permitted
error: ExitCode(rawValue: 1)
$ echo $?
1
```

Kegagalan terjadi **saat kompilasi manifest SwiftPM**, sebelum satu baris kode proyek dikompilasi: `swiftc` mencoba `sandbox-exec` dan ditolak sandbox bertingkat harness review. Ini **bukan kegagalan kode/test repo** dan bukan bukti test merah (sama seperti gate r1). Karena itu jalur fallback yang diminta dipakai dan dilaporkan terpisah.

### 1.2 Jalur fallback (sandbox flag, bukan perubahan perilaku test)

```
$ swift build --disable-sandbox
Build complete! (2.29s)                        # exit 0

$ swift test --disable-sandbox
...
Test Suite 'DataPrepStudioPackageTests.xctest' passed
	 Executed 178 tests, with 0 failures (0 unexpected) in 18.407 (18.428) seconds
```

178/178, 0 failure, 0 skip — klaim “178/178” **terverifikasi**. Ini = 167 test r1 + 11 test `P2RemediationTests`.

```
$ swift test --disable-sandbox --filter P2RemediationTests
Test Suite 'P2RemediationTests' passed
	 Executed 11 tests, with 0 failures (0 unexpected) in 0.134 (0.136) seconds
```

Kesimpulan: suite hijau, 11 test regresi benar-benar ada dan dieksekusi (bukan di-skip).

---

## 2. Status temuan r1 (B-01..B-04, M-01..M-04, M-08)

| ID r1 | Status reviewer | Bukti probe (ringkas) |
|---|---|---|
| **B-01** crash header collision | **FIXED** | `a,a,a_2 → [a, a_2, a_2_2]`, `a,a_2,a → [a, a_2, a_3]`, `a,a,a_2,a_2 → [a, a_2, a_2_2, a_2_3]`, `,,a → [column1, column2, a]`; semua unik, import sukses, exit 0. Tidak ada jalur `DataFrame.append` duplikat: `CSVImport.swift:297` memakai nama dari `columnNames` (unik), `DataEngine.swift:898-906` selalu `removeColumn` dulu. |
| **B-02** sampled min/max exact | **FIXED** | quick (threshold 5, sample 3, 20 baris): `basis.isSampled=true`, `statLabel=sampled(3,20)`, `min=sampledValue(int 0) isExact=false`, `max=sampledValue(int 13) isExact=false`. Full: `statLabel=exact(20)`, `min=value(int 0) isExact=true`, `max=value(int 19) isExact=true`. Date & decimal sampled juga `sampledValue`/`isExact=false`. |
| **B-03** crash cancellation `schemaOverride` | **FIXED (crash) / PARTIAL (atomicity)** | Dua jalur (no-op `.string`, konversi `.integer`) → `CancellationError`, **tidak ada SIGILL/exit 132**, exit 0. Namun jalur konversi tetap meng-commit mutasi: state setelah error `type=integer`, baris `["1"], [""]`, cell `invalid(abc)` — lihat N-04. |
| **B-04** reload tidak setia transform | **FIXED (skenario r1)** | drop `b` + reorder `c,a` → evict (`columnCount=2`) → reload: kolom `["c","a"]`, rows identik, count 2, `columnOrder=["c","a"]`. `.keepOriginal` (`abc`) → evict → reload: tetap `["abc"]`, `type=string`. Multi-transform, auto-eviction (budget), dan override-lalu-drop juga konsisten; tidak ada silent resurrection. Edge `rejectOperation` → N-06. |
| **M-01** `failed` di-cap 5 | **FIXED** | 7 invalid: `attempted=8, succeeded=1, failed=7, failedExamples=5`; policy `.rejectOperation` → `failed=7, examples=5`; `.keepOriginal` → `failed=7`, applied string. |
| **M-02** null/empty/invalid collapse | **FIXED (level engine)** | `.emptyString` policy: `[value(1) | null, value(2) | empty]`; default policy: `[value(1) | null, value(2) | null]`; konversi gagal: `invalid(abc)` dengan `invalidOriginal=abc`. `rows` tetap string tampilan (lihat N-09). |
| **M-03** round-trip null/empty/token | **PARTIAL** | Default config lulus: `null / empty / value(NA)` → export `1,` `2,""` `3,"NA"` → re-import cells identik. **Gagal** untuk `emptyStringPolicy: .emptyString` dan `nullRepresentation` kustom — N-01/N-02. |
| **M-04** date/decimal parity | **PARTIAL** | `yyyy-MM-dd` + `8.0` → export `2024-01-02,8.0` → schema tetap `[date, decimal]`, rows sama; datetime juga `[datetime]`. **Gagal** untuk `decimalSeparator: ","` — N-03. |
| **M-08** “in use” = pinned | **FIXED (kontrak)** | Budget 1 byte: A di-pin → import B tidak mengevict A (`isResident=true`, `isPinned=true`, `pinnedDatasetCount=1`); `evict(A)` eksplisit → `datasetPinned`; `unpin` → A dievict. Kontrak terdokumentasi di `DataEngine.swift:653-657` + DEC-BRIEF-9 (`decision-log.md:27`). |

**Catatan M-05 (tidak diminta diperbaiki, tetapi relevan gate):** probe mereproduksi: source 2 baris → diubah 4 baris → `evict` → `reload` sukses, `rowCount=4`, `generation=0`, `status=succeeded`, `diagnostics=0` (tanpa deteksi staleness). Deferral-nya **tidak** tercantum di DEC-BRIEF-11 — lihat N-07.

---

## 3. Exit criteria P2 (TASKS.md)

| Exit criterion | Status reviewer | Bukti |
|---|---|---|
| Import/profile/export integration hijau | **PASS** | 178/178 (18.4 s); `P2IntegrationTests` ikut hijau |
| Main-thread responsiveness guard | **PASS (caveat kualitas test)** | Suite hijau; test ticker tidak diubah dan masih hanya `ticks > 0` (caveat r1 tidak ditutup) |
| Sampled-vs-exact labeling benar | **PASS** | Probe B-02: min/max sampled `isExact=false`, `isSampled=true`; full exact dan nilai 0/19 benar |
| Memory/handle contract terbukti | **PASS untuk skenario r1; FAIL untuk edge N-06** | drop/reorder/keepOriginal/auto-evict/override-drop/pin semuanya lulus; tetapi reload dataset `.rejectOperation` melempar `conversionRejected` (handle tak dapat dipulihkan) |
| Source file tidak berubah saat export | **PASS** | Tidak ada perubahan kode di jalur ini; test source-safety/parity tetap hijau |
| Fixture corpus | **PASS** | `spikes/fixtures/small.csv` + `dirty.csv` dipakai `P2IntegrationTests` |

Tidak ada exit criterion yang gagal total, tetapi “memory/handle contract” belum bisa disebut terbukti menyeluruh karena N-06 (§5.6: hasil evicted dapat direkomputasi dari source+config).

---

## 4. Tabel temuan baru

Severity: **blocking** = harus diperbaiki sebelum gate; **major** = gap kontrak signifikan, harus ditutup atau **diratifikasi** deferralnya; **minor** = edge/polish. Semua saran **tidak diterapkan** reviewer.

| ID | Sev | Kriteria / Spek | Lokasi | Bukti (ringkas) | Expected vs Actual | Saran (tidak diterapkan) |
|---|---|---|---|---|---|---|
| **N-01** | major | §4.4/§4.8/§6.4: null vs empty deterministik & round-trip dengan settings terekam; M-03 | `Sources/DataEngine/CSVExport.swift:76-90`; `Sources/DataEngine/DataEngine.swift:625-639`; `Sources/DataEngine/CSVImport.swift:427-439` | Config `emptyStringPolicy: .emptyString`: original cells `null / empty / value(NA)`; export `id,name\n1,\n2,""\n3,"NA"\n`; re-import dengan config sama → `empty / empty / value(NA)` (null **hilang**), tanpa error/warning | Null harus tetap null; aktual: null diekspor sebagai field kosong yang oleh policy `.emptyString` dibaca sebagai empty string | Export harus memilih `nullRepresentation` yang merupakan missing token bila policy `.emptyString`, atau menolak/warn saat `nullRepresentation` kosong & policy `.emptyString`; tambahkan test round-trip untuk policy non-default |
| **N-02** | major | §4.8 null representation; M-03 “validasi nullRepresentation / tolak-warn jika ambigu” | `Sources/DataEngine/CSVExport.swift:76-90`; `Sources/DataEngine/DataEngine.swift:625-639` | `nullRepresentation: "MISSING"` (bukan token default): export `1,MISSING` untuk null dan `2,MISSING` untuk nilai literal “MISSING”; re-import → keduanya `value(MISSING)`. Original `null / value(MISSING)` → after `value(MISSING) / value(MISSING)` | Null dan literal harus tetap terbedakan; aktual byte identik, null hilang silent | Validasi `nullRepresentation ∈ missingValueTokens` (selain kosong dengan policy `.missing`), atau quote nilai yang sama dengan `nullRepresentation` walau bukan token; test kolisi |
| **N-03** | major | §4.2 import dialog (null tokens + empty-string policy); §6.4; A2/§8 (keputusan tidak boleh senyap) — M-04 | `Sources/DataEngine/CSVExport.swift:123-126`; `Sources/DataEngine/DataEngineModels.swift:365-394` (`CSVExportSettings` tanpa decimal separator); `Sources/DataEngine/DataEngine.swift:625-639` | Config `decimalSeparator: ","` (delimiter `;`): import `8,5` → `.decimal`; export `v\n8.5\n`; re-import dengan config terekam → `.string` (`8,5` tidak lagi diparse). `thousandsSeparator: "."` juga `.decimal → .string` | Schema/nilai harus reproducible dengan settings terekam; aktual type regression untuk locale decimal comma, tanpa warning | Tambah `decimalSeparator`/`thousandsSeparator` (atau format decimal) ke `CSVExportSettings` dan warisi dari `CSVImportConfig`; test parity locale |
| **N-04** | major | §5.4 cancellation/stale-result; robustness API publik (kelanjutan B-03) | `Sources/DataEngine/DataEngine.swift:481-544` (mutasi `:516-527` sebelum `try profiler.profile` `:533`) | Task dibatalkan → `schemaOverride(.integer)` melempar `CancellationError`; **setelah itu** `schema(for:).type == .integer`, preview `[["1"], [""]]`, cell `invalid(abc)` | Operasi yang gagal karena cancellation tidak boleh mengubah dataset (atomik: cek cancellation sebelum mutasi, atau rollback, atau selesaikan lalu jangan lempar) | Pindahkan `Task.checkCancellation()` sebelum blok mutasi (dan/atau snapshot+rollback); test regresi harus meng-assert state **tidak berubah** setelah `CancellationError` |
| **N-05** | major | §5.6 “Evicted results can be recomputed from source and configuration” (lingkup B-04) | `Sources/DataEngine/DataEngine.swift:519` (config override type dicatat, policy tidak); `:689-701`; `:837-868` | Config `invalidValuePolicy: .rejectOperation`; import `v\n1\nabc` (sukses, tipe string); `schemaOverride(.integer, .keepOriginal)` sukses (`applied=string`); `evict`; `reload` → `ImportError.conversionRejected(column: "v", failed: 1)`; handle tetap evicted | Reload mereproduksi state yang pernah valid, atau menolak eviction sejak awal; aktual reload gagal dan handle tidak dapat dipulihkan | Jangan biarkan `importCSV` menerapkan `columnTypeOverrides` dengan policy config lalu re-apply policy per-call; simpan policy per kolom di config replay, atau reload tanpa menerapkan override saat import; test skenario ini |
| **N-06** | major (kepatuhan) | Protokol §8 (DEC-BRIEF) + standar gate (deferral major harus diratifikasi owner) | `docs/plan/decision-log.md:29` (DEC-BRIEF-11); `docs/implementation/STATE.md:39,43,93`; `docs/implementation/TASKS.md:40,41` | Probe M-05 mereproduksi reload tanpa deteksi source berubah. DEC-BRIEF-11 hanya menyebut M-06, M-07, M-09, M-10 — **tidak ada M-05**. STATE menyebut “M-05/M-06/M-07/M-09/M-10 didefer resmi (DEC-BRIEF-11)” dan “Keputusan Tertunda: Tidak ada” | Deferral M-05 harus diratifikasi eksplisit di decision-log (atau M-05 ditutup); aktual: klaim ratifikasi tidak benar | Tambahkan DEC-BRIEF untuk M-05 (opsi: deteksi fingerprint/stale, atau definisi resmi “reload selalu recompute + generation tidak berubah”) dan koreksi STATE/TASKS; jangan menulis “diratifikasi” untuk item yang tidak ada di decision-log |
| **N-07** | major (kepatuhan/ kontrak) | §4.2 “Null tokens and empty-string policy”; A2/§8; M-03 | `Sources/DataEngine/CSVImport.swift:230-242,427-439`; `Sources/DataEngine/DataEngineModels.swift:10-15` | CSV QUOTE_ALL: `"NA"` → `value(NA)` (bukan null), `""` → `empty`; CSV unquoted: `NA` → `null`, empty → `null`. Dengan `columnTypeOverrides: ["v": .integer]` dan `""` quoted: 2 baris → `invalid("")` + 1 diagnostic conversion failure; unquoted empty → `null`, tanpa failure | `EmptyStringPolicy` yang terdokumentasi (“An empty field is a missing/null value”) dan null tokens berlaku untuk field; aktual: quoting mengubah semantik dan policy di-bypass, tanpa DEC-BRIEF/update dokumentasi | Ratifikasi konvensi “quoted = literal” sebagai keputusan owner + dokumentasikan di Spek/import contract; pertimbangkan flag `treatQuotedFieldsAsLiteral` (default kompatibel) dan test untuk file QUOTE_ALL serta quoted-empty pada kolom non-string |
| **N-08** | minor | §3.5 null/empty/invalid **visually** distinguishable | `Sources/DataEngine/DataEngineModels.swift:620-640`; `Sources/DataEngine/PreviewPageGenerator.swift:44-52` | `PreviewCell.invalid(abc).displayString == ""`; `PreviewPage.rows` untuk invalid = `""` (sama dengan null/empty) | Grid/`rows` harus bisa membedakan; aktual hanya `cells` yang membedakan, `rows` collapse | Sediakan `displayString` untuk invalid (mis. original/“<invalid>”) atau dokumentasikan `cells` sebagai satu-satunya API tampilan; UI Explore wajib memakai `cells` |
| **N-09** | minor | §3.5 column identity/order; API `schema(for:)` vs `columnOrder` | `Sources/DataEngine/DataEngine.swift:255-262,419-420,566-575` | Reorder `c,a,b`: preview `["c","a","b"]`, `columnOrder=["c","a","b"]`, tetapi `schema(for:).map(name)=["a","b","c"]` (sebelum & sesudah reload) | Konsumen yang memakai schema untuk urutan kolom mendapat urutan berbeda dari preview/export | Dokumentasikan bahwa schema = metadata tipe tanpa urutan tampilan, atau urutkan schema mengikuti `columnOrder`; test kontrak urutan |
| **N-10** | minor | §4.3/§3.5 bounded preview; r1 m-02 | `Sources/DataEngine/DataEngine.swift:141-148` (`min(100, …)` hardcoded) | `DataEngine(maxPreviewRows: 3)` import 20 baris: `preview()` rows=3/limit=3, tetapi `ImportResult.previewPages[0]` rows=20, limit=100 | Batas engine berlaku juga untuk preview hasil import; aktual masih 100 hardcoded | Gunakan `min(maxPreviewRows, …)`; test import preview bound. (Sisa minor r1 m-02.) |
| **N-11** | minor | Kualitas test / kontrak cancellation | `Tests/DataEngineTests/P2RemediationTests.swift:89-112` | Test cancellation hanya meng-assert `CancellationError`; tidak meng-assert state dataset tidak berubah (dan memang berubah — N-04) | Test harus menutup kontrak atomik/“tidak ada partial commit” | Tambah assertion schema/preview sebelum == sesudah setelah error |

**Jumlah temuan baru:** 0 blocking, 7 major, 4 minor (11 total). Temuan N-01/N-02/N-03/N-07 berada di dalam kontrak M-03/M-04 yang oleh TASKS/STATE diklaim FIXED; N-06 adalah gap ratifikasi.

---

## 5. Detail bukti probe

Probe = package SPM `/tmp/p2r2probe` (executable) dengan `.package(path: "/Volumes/.../swift-data-prep")`, hanya memakai API publik `DataEngine`. Setiap perintah dijalankan sebagai proses terpisah supaya trap/crash terdeteksi via exit code. `/tmp/p2r2probe` dan direktori data dihapus setelah review.

### 5.1 B-01 — header collision (FIXED)

```
$ ./.build/debug/P2Probe b01
B01 header=[a,a,a_2] names=["a", "a_2", "a_2_2"] unique=true rows=1
B01 header=[a,a_2,a] names=["a", "a_2", "a_3"] unique=true rows=1
B01 header=[a,a,a_2,a_2] names=["a", "a_2", "a_2_2", "a_2_3"] unique=true rows=1
B01 header=[a,a,a] names=["a", "a_2", "a_3"] unique=true rows=1
B01 header=[id,id,id_2] names=["id", "id_2", "id_2_2"] unique=true rows=1
B01 header=[a_2,a,a_2] names=["a_2", "a", "a_2_2"] unique=true rows=1
B01 header=[,,a] names=["column1", "column2", "a"] unique=true rows=1
B01 header=[a,,a] names=["a", "column2", "a_2"] unique=true rows=1
EXIT=0
```

Alokasi memakai `Set` semua nama yang sudah keluar (`CSVImport.swift:455-478`), jadi nama literal yang menabrak suffix generated tidak lagi menghasilkan duplikat. Tidak ada `append` duplikat yang tersisa di `Sources/DataEngine` (grep `append(column`: hanya `CSVImport` dengan nama unik dan `DataEngine.append` setelah `removeColumn`).

### 5.2 B-02 — sampled vs exact (FIXED)

```
$ ./.build/debug/P2Probe b02
B02 sampled basis.isSampled=true scanned=3/20
B02 sampled statLabel=sampled(sample: 3, total: 20) min=sampledValue(int(0) sample=3 total=20) isExact=false isSampled=true max=sampledValue(int(13) sample=3 total=20) isExact=false isSampled=true
B02 full basis.isSampled=false scanned=20/20
B02 full statLabel=exact(20) min=value(int(0)) isExact=true isSampled=false max=value(int(19)) isExact=true isSampled=false
B02 full minValue=Optional(0) maxValue=Optional(19)
B02 sampled-typed column=d min=sampledValue(date(2024-01-01T00:00:00Z) sample=4 total=12) isExact=false isSampled=true max=sampledValue(date(2024-01-10T00:00:00Z) sample=4 total=12) isExact=false isSampled=true statLabel=sampled(sample: 4, total: 12)
B02 sampled-typed column=x min=sampledValue(double(0.5) sample=4 total=12) isExact=false isSampled=true max=sampledValue(double(9.5) sample=4 total=12) isExact=false isSampled=true statLabel=sampled(sample: 4, total: 12)
EXIT=0
```

Nilai sampled (0..13) jelas berasal dari sample, bukan full scan (0..19), jadi label sampled konsisten dengan nilai — bukan sekadar label. `ProfileStatistic`/`ProfileLabel` sesuai DEC-BRIEF-10.

### 5.3 B-03 / N-04 — cancellation

```
$ ./.build/debug/P2Probe b03-convert
B03 convert before type=string
B03 convert outcome=threw CancellationError: CancellationError()
B03 convert stateAfter type=integer rows=[["1"], [""]] cells=["value(1)", "invalid(abc)"]
EXIT=0

$ ./.build/debug/P2Probe b03-noop
B03 noop before type=string
B03 noop outcome=threw CancellationError: CancellationError()
B03 noop stateAfter type=string rows=[["1"], ["abc"]] cells=["value(1)", "value(abc)"]
EXIT=0
```

Tidak ada lagi fatal error/exit 132 di kedua jalur (B-03 crash FIXED). Tetapi jalur konversi mengubah tipe menjadi `integer` dan men-null-kan `abc` **sebelum** melempar; jalur no-op tidak bermutasi. Ini N-04.

### 5.4 B-04 — reload fidelity

```
$ ./.build/debug/P2Probe b04
B04 drop-reorder before columns=["c", "a"] rows=[["3", "1"], ["6", "4"]] schema=["a", "c"] order=["c", "a"]
B04 drop-reorder evicted columnCount=2 order=["c", "a"]
B04 drop-reorder after columns=["c", "a"] rows=[["3", "1"], ["6", "4"]] schema=["a", "c"] order=["c", "a"] rowCount=2
B04 keepOriginal before=[["1"], ["abc"]] after=[["1"], ["abc"]] afterCells=["value(1)", "value(abc)"] type=string
B04 multi before=["b", "a"]/[["2", "1"], ["5", "4"]] after=["b", "a"]/[["2", "1"], ["5", "4"]] schema=["a:integer", "b:string"]
B04 auto-evict A isResident=false status=stale columnCount=2 before=["c", "a"]
B04 auto-evict after columns=["c", "a"] rows=[["3", "1"]]
B04 override-then-drop after columns=["a"] schema=["a"]
B04 failed-override before=["value(1)", "invalid(abc)", "invalid(ddd)"] after=["value(1)", "invalid(abc)", "invalid(ddd)"]
EXIT=0
```

Tombstone menyimpan `columnOrder`/`schema`/`transformOverrides` (`DataEngine.swift:815-835`); `applyTransforms` me-replay override dari source lalu membuang kolom yang tidak ada di tombstone (`:837-868`). Auto-eviction memakai jalur tombstone yang sama, jadi temuan r1 tidak kembali lewat budget eviction.

### 5.5 N-05 — reload gagal untuk `rejectOperation` + keepOriginal

```
$ ./.build/debug/P2Probe b04policy
RP1 imported type=string failed=-1
RP1 override applied=string failed=1
RP1 reload threw ImportError: conversionRejected(column: "v", failed: 1, examples: ["abc"])
RP2 noop override applied=string
RP2 reload ok
```

Penyebab: `schemaOverride` menulis `sourceConfig.columnTypeOverrides[column] = newType` (`DataEngine.swift:519`) tetapi **tidak** menyimpan policy per kolom. Saat reload, `csvImport` menerapkan override dengan `invalidValuePolicy` config (`.rejectOperation`) sehingga import melempar sebelum `applyTransforms` sempat me-replay `.keepOriginal`. Skema/urutan benar untuk kasus normal (RP2).

### 5.6 M-01 — conversion counts (FIXED)

```
$ ./.build/debug/P2Probe m01
M01 convertToNull attempted=8 succeeded=1 failed=7 examples=5 policy=convertToNull
M01 reject column=v failed=7 examples=5
M01 keepOriginal attempted=8 succeeded=1 failed=7 examples=5 applied=string
```

`failureCount` dihitung terpisah dari contoh yang di-cap (`ColumnConverter.swift:200-210,355-365`).

### 5.7 M-02 — preview cells (FIXED level engine)

```
$ ./.build/debug/P2Probe m02
M02 emptyStringPolicy cells=["value(1) | null", "value(2) | empty"] rows=[["1", ""], ["2", ""]]
M02 defaultPolicy cells=["value(1) | null", "value(2) | null"] rows=[["1", ""], ["2", ""]]
M02 invalid cells=["value(1)", "invalid(abc)"] rows=[["1"], [""]] invalidOriginal=Optional("abc") display=
M02 quoted-empty-in-int cells=["value(1)", "invalid()"] rows=[["1"], [""]]
M02 whitespace cells=["value( ) | null"]
```

`cells` membedakan null/empty/invalid; `rows` masih collapse (N-08). `invalid()` tanpa original untuk quoted-empty di kolom integer adalah konsekuensi N-07.

### 5.8 M-03 — round-trip null/empty/literal (PARTIAL)

```
$ ./.build/debug/P2Probe m03
M03 default original=["value(1) | null", "value(2) | empty", "value(3) | value(NA)"] equal=true after=[...]
M03 default exported="id,name\n1,\n2,\"\"\n3,\"NA\"\n"
M03 emptyStringPolicy original=["value(1) | null", "value(2) | empty", "value(3) | value(NA)"] equal=false after=["value(1) | empty", "value(2) | empty", "value(3) | value(NA)"]
M03 emptyStringPolicy exported="id,name\n1,\n2,\"\"\n3,\"NA\"\n"
M03 customNull original=["value(1) | null", "value(2) | empty", "value(3) | value(MISSING)"] equal=false after=["value(1) | value(MISSING)", "value(2) | empty", "value(3) | value(MISSING)"]
M03 customNull exported="id,name\n1,MISSING\n2,\"\"\n3,MISSING\n"
M03 nullTokenNA original=["value(1) | null", "value(2) | empty", "value(3) | value(NA)"] equal=true after=[...]
M03 nullTokenNA exported="id,name\n1,NA\n2,\"\"\n3,\"NA\"\n"
```

Default dan `nullRepresentation: "NA"` (token) lulus. `emptyStringPolicy: .emptyString` dan `nullRepresentation: "MISSING"` gagal (N-01/N-02). Export default tidak menurunkan null representation dari token config, hanya dari `settings.nullRepresentation`.

### 5.9 M-04 — date/decimal parity (PARTIAL)

```
$ ./.build/debug/P2Probe m04
M04 date-decimal before=["d:date", "v:decimal"] after=["d:date", "v:decimal"] rowsEqual=true exported="d,v\n2024-01-02,8.0\n2024-03-04,9.0\n"
M04 datetime before=["dt:datetime"] after=["dt:datetime"] exported="dt\n2024-01-02 03:04:05\n"
M04 decimal before=["decimal"] after=["decimal"] exported="v\n8.0\n8.5\n"

$ ./.build/debug/P2Probe decimal
DS1 comma-decimal before=["decimal"] after=["string"] cellsBefore=["value(8.5)", "value(9.25)"] cellsAfter=["value(8.5)", "value(9.25)"] exported="v\n8.5\n9.25\n"
DS2 thousands before=["decimal"] after=["string"] cellsBefore=["value(1234.5)"] cellsAfter=["value(1234.5)"] exported="v\n1234.5\n"
```

Kasus r1 (date ISO, decimal integral) FIXED; kasus locale decimal comma tidak (N-03). `CSVExportSettings` tidak punya field decimal/thousands sama sekali (`DataEngineModels.swift:365-394`).

### 5.10 M-08 — pin = in-use

```
$ ./.build/debug/P2Probe m08
M08 afterPin isPinned=true pinnedCount=1
M08 afterSecondImport isResident=true status=succeeded
M08 explicitEvict threw datasetPinned(B6680C13-...)
M08 afterUnpin isResident=false
```

### 5.11 M-05 — source change tidak terdeteksi

```
$ ./.build/debug/P2Probe m05
M05 before rowCount=2 generation=0
M05 after-source-change rowCount=4 generation=0 status=succeeded diagnostics=0
M05 missing-source reload threw ImportError: fileNotFound(".../m05b.csv")
```

`EvictedDataset` tidak menyimpan fingerprint (`DataEngine.swift:38-50`) dan `reload` tidak membandingkan apa pun sebelum recompute (`:689-701`). Source hilang ditolak eksplisit (baik); source berubah diterima diam-diam (M-05/N-06).

### 5.12 Regresi lain yang diprobe

```
$ ./.build/debug/P2Probe regress
R1 quote-all schema=["id:integer", "v:string"] cells=["value(1) | value(NA)", "value(2) | empty", "value(3) | value(x)"]
R2 unquoted schema=["id:integer", "v:string"] cells=["value(1) | null", "value(2) | null", "value(3) | value(x)"]
R3 export-quote equal=true exported="id,text\n1,\"a,b\"\n2,\"say \"\"hi\"\"\"\n3,\"line1\nline2\"\n4,\n5,\"\"\n6,\"NA\"\n"
R4 header before=["a,b", "c\"d", "e"] after=["a,b", "c\"d", "e"] equal=true exported="\"a,b\",\"c\"\"d\",e\n1,2,3\n"
R5 reorder preview=["c", "a", "b"] schema=["a", "b", "c"] order=["c", "a", "b"]
R5 reorder-after-reload preview=["c", "a", "b"] schema=["a", "b", "c"] order=["c", "a", "b"]
R6 preview rows=3 limit=3 importPreviewRows=20 importPreviewLimit=100
R7 nullRepresentation-collision original=["value(1) | null", "value(2) | value(MISSING)"] after=["value(1) | value(MISSING)", "value(2) | value(MISSING)"] exported="id,name\n1,MISSING\n2,MISSING\n"
R8 semicolon exported="a;b\n1;NULL\n" schema=["a:integer", "b:string"]
R9 reload-failure before=["value(1)", "invalid(abc)"] after=["value(1)", "invalid(abc)"] importFailed=1 diagnostics=1
R10 noop attempted=1 succeeded=1 failed=0 rows=["value(1)", "null"]
R11 schemaOverrideProfile statLabel=exact(20) min=notApplicable isExact=false isSampled=false

$ ./.build/debug/P2Probe quoted
Q1 quoted-empty-int cells=["value(1)", "invalid()", "invalid()"] failed=2 diagnostics=1
Q2 unquoted-empty-int cells=["value(1)", "null", "null"] failed=-1
```

Interpretasi:
- R1/R2/Q1/Q2: perubahan semantik quoted field nyata dan tidak terdokumentasi (N-07): `"NA"` → literal, `""` → empty walau policy `.missing`, dan quoted-empty pada kolom integer menjadi conversion failure.
- R3/R4: export quoting untuk comma/quote/newline/unicode, header ber-delimiter, dan token literal tetap benar (regresi positif).
- R5: schema vs columnOrder berbeda urutan (N-09), sebelum & sesudah reload (stabil, bukan regresi reload).
- R6: `maxPreviewRows` belum berlaku untuk `ImportResult.previewPages` (N-10).
- R7: kolisi `nullRepresentation` (N-02).
- R9: reload mempertahankan cell invalid + diagnostic (baik).

---

## 6. Kualitas test regresi

**Yang benar:** 11 test baru ada, dieksekusi, dan menguji kontrak yang diklaim. Diff test tidak melemahkan test lama: `DataEngineTests.swift` hanya mengganti pattern-match `.exact` (API lama) dengan `intValue` + menambah `isExact`; `P2IntegrationTests.swift` hanya mengganti nama tipe `ProfileStatistic.sampled` → `ProfileLabel.sampled`. Tidak ada assertion yang dihapus/dilonggarkan, tidak ada test yang di-skip.

**Apakah merah di commit lama (`1efa326`)?** Analisis terhadap API lama (`git show 1efa326:Sources/...`):
- 8/11 test dapat dikompilasi di `1efa326` dan akan merah: B-01 (proses trap `SIGILL`), B-03 (trap `first!`), dua test reload B-04 (assertion gagal), M-01 (failed 5 vs 7), M-04 (schema `.string`/`.integer`), dan reject-policy (failed 5 vs 7).
- 3/11 test **tidak dapat dikompilasi** di `1efa326` karena memakai API baru: `ProfileStatistic.sampledValue` (B-02), `PreviewPage.cells`/`PreviewCell` (M-02, M-03). Untuk ketiganya, “merah sebelum fix” hanya berlaku dalam arti compile-error; itu wajar karena B-02/M-02/M-03 memang mengubah API (DEC-BRIEF-10), tetapi klaim TASKS “test regresi merah sebelum fix” tidak bisa dibuktikan literal untuk ketiganya.

**Celah cakupan assertion (mengapa N-01..N-05 lolos):**
| Test | Celah |
|---|---|
| `testNullEmptyAndLiteralTokenRoundTrip` (`:210-231`) | Hanya config default; tidak menguji `emptyStringPolicy: .emptyString` atau `nullRepresentation` kustom (N-01/N-02) |
| `testDateAndDecimalParityRoundTrip` (`:235-260`) | Hanya decimal titik; tidak menguji `decimalSeparator` (N-03) |
| `testSchemaOverrideCancellationThrowsInsteadOfTrapping` (`:89-112`) | Tidak meng-assert state tidak berubah setelah `CancellationError` (N-04/N-11) |
| `testReloadPreservesDroppedColumnsAndOrder` (`:116-138`) | Memakai `evict` eksplisit; tidak menguji kombinasi policy config + override (N-05). Auto-eviction hanya diprobe reviewer |
| `testSampledMinMaxAreNeverExact` (`:49-85`) | Tidak meng-assert nilai min/max sampled; walau probe reviewer menunjukkan nilai benar (0..13) |
| `testImportProfileExportDoNotBlockMainActor` (P2Integration) | Masih `ticks > 0`; tidak mengukur gap/blok (caveat r1 tidak ditutup) |

---

## 7. Kepatuhan protokol, scope, dan ledger

| Aspek | Penilaian |
|---|---|
| §2 loop / verify | Commit per task dengan pesan `P2/TASK-*`; `scripts/verify.sh` tidak dapat dijalankan di harness review (sandbox manifest), fallback `--disable-sandbox` hijau 178/178. Tidak ada bukti sesi melompati verify; angka 178 konsisten. |
| §4 scope control | Tidak ada scope creep: diff `4890a0f` hanya `Sources/DataEngine` (7 file) + `Tests/DataEngineTests` (3 file); `ece4f46` hanya docs. P2-DESIGN/UI tetap TODO/BLOCKED. |
| §7 anti self-review | Review ini sesi/agent berbeda, read-only; reviewer tidak mengubah kode/test/ledger. |
| §8 DEC-BRIEF | **Pelanggaran:** (a) deferral M-05 tidak diratifikasi padahal STATE menyebutnya “didefer resmi (DEC-BRIEF-11)” — N-06; (b) konvensi import “quoted = literal” yang mengubah arti `EmptyStringPolicy` dipilih tanpa DEC-BRIEF/update Spek — N-07 (A2: “JANGAN pilih diam-diam”). |
| A4 (larangan menyetel test) | Tidak ada test yang dilemahkan/dihapus. Perubahan assertion lama murni adaptasi API + penambahan `isExact`. |
| Kejujuran STATE/readiness | Sebagian positif (residual benchmark/settings/format dicatat terbuka; gate-readiness mempertahankan catatan r1). Namun klaim “M-01..M-04 FIXED”, “M-05..M-10 didefer resmi”, dan “Keputusan Tertunda: Tidak ada” **overclaim** terhadap bukti di atas. |
| Benchmark | Tidak ada klaim 1M/RSS baru; deferral benchmark diratifikasi (DEC-BRIEF-11, M-06). |
| Sumber tidak berubah | Import read-only; export source protection & parity tetap hijau. |

**Ratifikasi yang benar-benar ada di decision-log:** DEC-BRIEF-8 (replay transform), DEC-BRIEF-9 (pin = in-use), DEC-BRIEF-10 (pisah `ProfileStatistic`/`ProfileLabel`), DEC-BRIEF-11 (gate scope = engine + deferral M-06/M-07/M-09/M-10), dan lingkup REM-1 (B-01..B-04 + M-01..M-04 + M-08). Semua bertanda “RATIFIKASI owner”. Yang **tidak** ada: M-05 dan keputusan konvensi quoted-literal.

---

## 8. Sisa risiko & deferral yang diratifikasi

Diratifikasi (boleh tetap terbuka untuk gate engine ini):
1. **M-06** benchmark 1M/release + angka RSS — DEC-BRIEF-11 → P6. Exit criterion “large-file MUST be measured” masih terbuka.
2. **M-07** persistensi settings ke `*.dataprep` — DEC-BRIEF-11 → P3.
3. **M-09** histogram numeric + confidence type suggestion (§4.3) — DEC-BRIEF-11.
4. **M-10** export preflight (estimasi row/col + warning unresolved errors) — DEC-BRIEF-11.
5. **M-08** kontrak “in use = pinned” — DEC-BRIEF-9 (bukan deferral, melainkan definisi kontrak).
6. Gate scope = **engine**; P2-DESIGN dan `[UI]` Explore di luar gate ini — DEC-BRIEF-11.

Tidak diratifikasi / masih terbuka:
- **M-05** reload tanpa fingerprint/staleness (N-06) — major.
- Sisa minor r1 (m-01..m-12) yang tidak masuk lingkup REM-1; salah satunya (m-02) masih terlihat di N-10. Tidak diprobe ulang seluruhnya; status “backlog” dapat diterima **hanya** jika benar-benar dicatat di backlog STATE (sebagian belum).

Risiko residual lain yang dicatat reviewer (bukan temuan baru): budget memakai estimasi, bukan RSS; preview query O(n log n); UI Explore belum ada sehingga kontrak `cells` belum dikonsumsi; responsiveness guard masih lemah secara assertion.

---

## 9. Limitasi review & pertanyaan untuk owner

1. **Verifikasi resmi:** `./scripts/verify.sh` gagal hanya karena `sandbox-exec` ditolak harness review (kompilasi manifest), bukan kode. Apakah owner menerima `swift test --disable-sandbox` sebagai bukti setara? (Sama seperti r1.)
2. **M-03/M-04 partial:** Apakah sisa round-trip untuk `emptyStringPolicy: .emptyString`, `nullRepresentation` kustom, dan `decimalSeparator` non-default dianggap **blocking** (karena klaim “FIXED” tidak benar) atau **didefer** dengan DEC-BRIEF? Rekomendasi reviewer: tutup minimal N-01/N-02/N-03 atau ratifikasi eksplisit sebagai deferral + koreksi STATE.
3. **Konvensi quoted-literal:** perlu keputusan owner (DEC-BRIEF) dan update dokumentasi import/`EmptyStringPolicy`, atau flag kompatibilitas. Saat ini perilaku import berubah untuk file QUOTE_ALL tanpa catatan.
4. **Cancellation atomicity:** standar yang diinginkan — cek cancellation sebelum mutasi (lebih murah) atau rollback (lebih kuat)? N-04 perlu test yang meng-assert state tidak berubah.
5. **M-05:** definisi resmi “reload selalu recompute” atau “deteksi stale + generation baru”? Tanpa ratifikasi, major ini menghalangi PASS.
6. **Reload `rejectOperation` (N-05):** apakah reload boleh menolak (error eksplisit) untuk dataset yang pernah valid, atau harus selalu berhasil? Jika boleh menolak, eviction sebaiknya ditolak lebih awal agar handle tidak terjebak metadata-only.

---

## 10. Lampiran — perintah & output ringkas

```bash
# 0) keadaan tree
git status --short            # kosong
git log --oneline -6          # ece4f46 4890a0f c2accd0 1efa326 bb32045 5a6cd81

# 1) jalur resmi (gagal karena sandbox harness, bukan kode)
./scripts/verify.sh           # sandbox-exec: sandbox_apply: Operation not permitted; exit 1

# 2) fallback
swift build --disable-sandbox # Build complete! (2.29s)
swift test --disable-sandbox  # 178 tests, 0 failures, 18.407 s
swift test --disable-sandbox --filter P2RemediationTests  # 11 tests, 0 failures, 0.134 s

# 3) probe (package SPM /tmp/p2r2probe, path dependency; dihapus setelah review)
/.build/debug/P2Probe b01 | b02 | b03-convert | b03-noop | b04 | m01 | m02 | m03 | m04 | m08 | m05 | quoted | b04policy | decimal | regress
```

**Kebersihan:** tidak ada perubahan kode/test/STATE/TASKS/decision-log; `git status --short` sebelum review kosong; satu-satunya file baru adalah laporan ini. `/tmp/p2r2probe` dan seluruh direktori data probe dihapus setelah review.
