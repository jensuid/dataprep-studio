# Laporan Gate P2 (round 3) — Data Engine & Explore

- **Tanggal:** 2026-12-01 (Asia/Jakarta)
- **Reviewer:** sesi/agent independen `p2-gate-reviewer-r3` — tidak menulis kode yang direview, tanpa konteks percakapan sesi implementasi
- **Commit yang direview:** `40f1d4c` (HEAD, `main`; docs) di atas `c096494` (REM-2 kode); riwayat: `40f1d4c` ← `c096494` ← `aa45347` (r2 FAIL) ← `ece4f46`/`4890a0f` (REM-1)
- **Keadaan tree sebelum review:** bersih (`git status --short` kosong, 0 entri); `git log --oneline -6`: `40f1d4c`, `c096494`, `aa45347`, `ece4f46`, `4890a0f`, `c2accd0`
- **Sifat review:** read-only. Satu-satunya file yang ditulis reviewer adalah laporan ini. Semua probe dijalankan di `/tmp` (package SPM terpisah + path dependency), lalu dihapus.
- **Keputusan akhir:** rekomendasi reviewer di bawah; **PASS/FAIL tetap diratifikasi owner**.

---

## VERDICT: **FAIL**

Semua **7 major r2** benar-benar ditutup atau diratifikasi, dan tidak ada **blocking baru**:

- B-01..B-04, M-01/M-02/M-08, N-01..N-05, N-08..N-11, dan M-05 fingerprint **lulus probe independen** (termasuk trap/exit code per proses, reload replay, cancellation atomicity, dan fingerprint).
- `./scripts/verify.sh` tidak dapat dijalankan penuh di harness review (sandbox manifest, bukan kode); fallback `swift build/test --disable-sandbox` **190/190 hijau, 0 failure/0 skip**, dan filter `P2Remediation2Tests|P2RemediationTests` **23/23** (12 + 11).

Namun **M-04 masih PARTIAL**, dan ini bukan sekadar polish:

1. **Major baru N-12:** export desimal memakai `String(Double)`; untuk nilai dengan magnitudo kecil/besar Swift menghasilkan notasi ilmiah (`1e-05`, `1e+16`, `1e+17`). Teks itu ditulis **tanpa tanda titik desimal** dan **tanpa quote**, lalu **tidak dapat diparse** oleh importir dengan settings terekam. Seluruh kolom berubah `.decimal` → `.string` secara **senyap** (tanpa diagnostic/conversion failure). Ini terjadi juga pada konfigurasi locale N-03 (`decimalSeparator: ","`): `0,00001` → `1e-05`; `10000000000000000,0` → `1e+16`. Kontrak di header `CSVExport.swift` sendiri (“decimals keep a decimal point”) dilanggar. M-04/M-03 diklaim FIXED dan M-04 tidak punya deferral yang diratifikasi; r1 bahkan mencatat “format export §4.8 (M-04/M-10)” perlu DEC-BRIEF, bukan hanya backlog.
2. **N-13 (minor):** source hilang saat reload sekarang dilaporkan sebagai `EngineError.sourceChangedOnReload`, bukan `ImportError.fileNotFound`; diagnosis menjadi menyesatkan (regresi perilaku dari REM-2).
3. **N-14 (minor):** N-08 hanya PARTIAL — `.invalid(original: "")` (mis. quoted-empty pada kolom integer) masih `displayString == ""`, sama dengan null/empty; §3.5 “visually distinguishable” hanya terpenuhi lewat `cells`, bukan `rows`.
4. **N-15 (minor, kualitas test/klaim):** klaim “12 test regresi” tidak akurat. Pada eksperimen terhadap tree `ece4f46`, **3 dari 12 test baru sudah PASS** (custom-token round-trip, quoted-literal, quoted-empty-invalid) dan 1 test (M-05) hanya merah sebagai compile-error karena API baru. Delapan sisanya benar-benar merah secara perilaku.
5. **N-16 (minor, ledger):** STATE/gate-readiness masih memuat pernyataan basi/berkontradiksi (“gate round 2 PENDING”, “reload tanpa fingerprint → P3”, “decimal memakai representasi Double”, “167/167”, “Gap” yang sudah fixed) sementara baris lain mengklaim semua FIXED.
6. **N-17 (minor):** `CSVExportSettings` mengizinkan `decimalSeparator == thousandsSeparator` (tanpa validasi) → output ambigu `1.234.5` yang tidak dapat diimpor.
7. **N-18 (minor, pre-existing):** default export tidak mewarisi `delimiter` dari config import; nilai string yang mengandung delimiter import ditulis tanpa quote dan re-import dengan settings terekam berakhir `malformedRow`.

Standar verdict yang diberikan menempatkan PASS-WITH-CAVEATS hanya jika **tidak ada major baru** dan major tersisa **sudah diratifikasi deferralnya**. Karena M-04 masih partial (N-12) dan tidak ada DEC-BRIEF yang mendefer kelas ini, **PASS maupun PASS-WITH-CAVEATS tidak dapat direkomendasikan**. Ini bukan penolakan atas remediasi REM-2 yang nyata dan terbukti; ini penolakan atas klaim “M-04 FIXED” dan penutupan gate di atas major yang belum selesai/diratifikasi. Jika owner meratifikasi N-12 sebagai deferral eksplisit (dan menerima N-13..N-18 sebagai minor), PASS-WITH-CAVEATS menjadi dapat dipertahankan.

---

## 1. Eksekusi verifikasi

### 1.1 Keadaan tree

```
$ git status --short
(empty)
$ git log --oneline -6
40f1d4c P2/docs: close TASK-P2-REM-2 and record ratified r2 decisions
c096494 P2/TASK-P2-REM-2: close gate r2 N-01..N-11 + source fingerprint
aa45347 P2/gate r2: FAIL — 0 blocking/7 major; record N-01..N-11
ece4f46 P2/docs: record gate r1 remediation and ratified decisions
4890a0f P2/TASK-P2-REM-1: fix gate r1 blocking + contract majors
c2accd0 P2/gate r1: FAIL — record blocking findings, reopen overstated claims
```

### 1.2 `./scripts/verify.sh` (jalur resmi)

```
$ ./scripts/verify.sh
verify: swift build
error: 'swift-data-prep': Invalid manifest (compiled with: [... swiftc ... Package.swift ...])
sandbox-exec: sandbox_apply: Operation not permitted
error: ExitCode(rawValue: 1)
$ echo $?
1
```

Kegagalan terjadi **saat kompilasi manifest SwiftPM**, sebelum satu baris kode proyek dikompilasi: `swiftc` mencoba `sandbox-exec` dan ditolak sandbox bertingkat harness review. Ini **bukan kegagalan kode/test repo** dan bukan bukti test merah (sama seperti gate r1/r2). Fallback yang diminta dipakai dan dilaporkan terpisah.

### 1.3 Jalur fallback (sandbox flag, bukan perubahan perilaku test)

```
$ swift build --disable-sandbox
Build complete! (5.52s)                                  # exit 0

$ swift test --disable-sandbox
Test Suite 'All tests' passed
     Executed 190 tests, with 0 failures (0 unexpected) in 80.783 (80.846) seconds

$ swift test --disable-sandbox --filter 'P2Remediation2Tests|P2RemediationTests'
Test Suite 'Selected tests' passed
     Executed 23 tests, with 0 failures (0 unexpected) in 0.999 (1.262) seconds
```

190/190, 0 failure, 0 skip — klaim “190/190” **terverifikasi**. Ini = 178 test r2 + 12 test `P2Remediation2Tests`. Filter 23 = 12 (`P2Remediation2Tests`) + 11 (`P2RemediationTests`).

### 1.4 Metode probe

Probe = package SPM `/tmp/p2r3probe` (executable) dengan `.package(path: "/Volumes/.../swift-data-prep")`, hanya memakai API publik `DataEngine`/`CSVImport`. Setiap subperintah dijalankan sebagai **proses terpisah** supaya trap/crash terdeteksi dari exit code. `/tmp/p2r3probe`, `/tmp/p2r3old`, dan seluruh direktori data probe dihapus setelah review.

---

## 2. Status temuan r1/r2 (B-01..B-04, M-01..M-04/M-08, N-01..N-11)

| ID | Status reviewer | Bukti probe (ringkas) |
|---|---|---|
| **B-01** crash header collision | **FIXED** | `a,a,a_2 → [a,a_2,a_2_2]`, `a,a_2,a → [a,a_2,a_3]`, `a,a,a_2,a_2 → [a,a_2,a_2_2,a_2_3]`, `a,a,a → [a,a_2,a_3]`, `,,a → [column1,column2,a]`, `a,,a → [a,column2,a_2]`, `id,id,id_2 → [id,id_2,id_2_2]`; semua unik, exit 0, jalur engine juga unik. Header ber-delimiter/quote tetap unik. |
| **B-02** sampled vs exact | **FIXED** | quick (threshold 5, sample 3, 20 baris): `isSampled=true`, `scanned=3/20`, `min=0 isExact=false`, `max=13 isExact=false`; full: `statLabel exact`, `min=0`/`max=19` `isExact=true`. Date & decimal sampled juga `sampledValue`, `isExact=false`. |
| **B-03** crash cancellation | **FIXED (crash) + N-04 FIXED (atomicity)** | Dua jalur (`.integer`, `.string`) → `CancellationError`, exit 0, tanpa trap. Setelah error: schema/preview/config/generation/status **identik**. Jalur sukses tetap commit (`v:integer`, `failed=1`, `invalid(abc)`). |
| **B-04** reload fidelity | **FIXED** | drop `b` + reorder `c` ke depan → evict → reload: kolom `["c","a"]`, schema `[c:integer,a:integer]`, rows `[3,1],[6,4]` identik. `.keepOriginal abc` → reload tetap `[1],[abc]` `v:string`. override-lalu-drop → reload `["b"]`, `[2]`. Tidak ada silent resurrection. |
| **M-01** failure counts | **FIXED** | 8 nilai (1 valid, 7 invalid): `attempted=8, succeeded=1, failed=7, failedExamples=5`; `.rejectOperation` → `conversionRejected(v,7)`; `.keepOriginal` → `failed=7`, `applied=string`. |
| **M-02** null/empty/invalid | **FIXED (engine)** | `.emptyString`: `[value(1), empty]`; default: `[value(1), null]`; conversion gagal: `invalid(abc)`, `invalidOriginal=abc`, `display=abc`. `cells` membedakan; `rows` lihat N-08/N-14. |
| **M-03** null/empty/token round-trip | **FIXED (default, `.emptyString`, token terekam)** | Default: cells identik (`1,` / `2,""` / `3,"NA"`). `.emptyString`: `1,NA` / `2,""` / `3,"NA"` → cells identik. Custom token “MISSING” terekam → cells identik termasuk variasi case `missing`. **Caveat:** config `emptyStringPolicy: .emptyString` **tanpa token non-kosong** tidak dapat mengekspor null (error eksplisit) — lihat §8. |
| **M-04** date/decimal parity | **PARTIAL → N-12** | Date (`yyyy-MM-dd`/datetime) dan desimal `8.0/8.5`, locale `1.234,5`/`8,5`/`-2.000,25`, integer `1.234`/`12.345.678` round-trip benar. **Gagal** untuk nilai desimal yang diformat Swift sebagai eksponen (`1e-05`, `1e+16`, `1e+17`): re-import `.decimal → .string`. |
| **M-08** in-use = pinned | **FIXED (kontrak)** | Budget 1 byte: A dipin → import B tidak mengevict A (`isResident=true`, `isPinned=true`, `pinnedCount=1`); `evict(A)` → `datasetPinned`; `unpin` → A dievict (`evicted=2`). |
| **N-01** `.emptyString` round-trip | **FIXED** | Original `[value(1); null]`, `[value(2); empty]`, `[value(3); value(NA)]`; export `1,NA` / `2,""` / `3,"NA"`; re-import cells **identik**, schema `id:integer,name:string`. |
| **N-02** custom null representation | **FIXED** | `nullRepresentation: "MISSING"` tanpa token → `EngineError.invalidOperation` (eksplisit). Dengan token terekam → export `1,MISSING` (null, unquoted) vs `2,"MISSING"` (literal, quoted); re-import cells identik. Case-variant `missing` juga aman. |
| **N-03** decimal/thousands export | **FIXED untuk nilai non-eksponen** | Export `"1.234,5"`, `"8,5"`, `"-2.000,25"`; re-import `v:decimal`, rows/cells sama. Integer `1.234` / `12.345.678` → `1234` / `12345678`. **Caveat:** nilai eksponen tetap gagal (N-12). |
| **N-04** cancellation atomicity | **FIXED** | Cancellation sebelum commit: `schemaSame=true, previewSame=true, configSame=true, generationSame=true, statusSame=true` untuk kedua jalur. |
| **N-05** reload `.rejectOperation` + keepOriginal | **FIXED** | Override `v:integer` policy `keepOriginal` pada config `.rejectOperation` → evict → reload **sukses**, `resident=true`, schema `v:string`, cells `[1],[abc]` sama, config tetap `rejectOperation` + override `v:integer`. Auto-eviction dan beberapa overrides juga diprobe (complex reload) — konsisten. |
| **N-06** deferral M-05 | **FIXED (ratifikasi DEC-BRIEF-12)** | `docs/plan/decision-log.md:31` — “opsi B — fingerprint source (size+mtime); reload menolak file yang berubah”, **RATIFIKASI owner**. Perilaku fingerprint terverifikasi; lihat N-13/residual. |
| **N-07** quoted = literal | **FIXED (ratifikasi DEC-BRIEF-13)** | `docs/plan/decision-log.md:32` — opsi A, **RATIFIKASI owner**. Perilaku: unquoted `NA`/empty → null; `"NA"` → literal; `""` → empty; quoted-empty pada override integer → `invalid(original:"")` + `failed=1` + 1 diagnostic (bukan silent null). Dokumentasi ada di doc-comment `EmptyStringPolicy` (`DataEngineModels.swift:10-18`) + `isMissing` (`CSVImport.swift:427-443`). |
| **N-08** invalid display | **PARTIAL (minor) — N-14** | `invalid(abc).displayString == "abc"`, `invalidOriginal=abc` (baik). Tetapi `invalid(original:"").displayString == ""`, sama dengan null/empty. Test meng-assert `""` sehingga tidak menutup §3.5 untuk kasus empty-original. |
| **N-09** schema vs columnOrder | **FIXED** | 5 permutasi reorder (`0→3`, `3→0`, `0→1`, `2→0`, `1→2`): `schema == columnOrder` dan ordenya sama; setelah evict+reload identik (`preview=c,a,b,d`, schema/order sama, cells sama). |
| **N-10** import preview bound | **FIXED** | `DataEngine(maxPreviewRows: 3)` + import 20 baris: `previewPages[0].limit=3`, `rows=3`, `total=20`; `engine.preview(limit:100)` → `limit=3`, `rows=3`. |
| **N-11** cancellation state assertion | **FIXED** | `P2Remediation2Tests` meng-assert schema/preview/config setelah `CancellationError`; probe menambah `generation`/`status` juga tidak berubah. |

**Temuan r2:** 0 blocking/7 major/4 minor — semuanya tertutup atau diratifikasi. Dari temuan r1, **M-04** masih PARTIAL dengan kelas baru N-12.

---

## 3. Exit criteria P2 (TASKS.md)

| Exit criterion | Status reviewer | Bukti |
|---|---|---|
| Import/profile/export integration hijau | **PASS** | 190/190 (80.8 s), `P2IntegrationTests` 4 test hijau; tidak ada skip |
| Main-thread responsiveness guard | **PASS (caveat kualitas test r1 tidak ditutup)** | Suite hijau; `testImportProfileExportDoNotBlockMainActor` masih hanya `ticks > 0`, tidak mengukur gap/blok |
| Sampled-vs-exact labeling benar | **PASS** | Probe B-02: sampled min/max `isExact=false`, nilai 0..13 dari sample; full 0..19 exact |
| Memory/handle contract terbukti | **PASS untuk skenario gate; caveat fingerprint** | drop/reorder/keepOriginal/reject+keepOriginal/auto-evict/override-drop/preview-limit replay/pin semua lulus; false-positive/negative fingerprint = residual ratifikasi |
| Source file tidak berubah saat export | **PASS** | Jalur export tidak berubah; suite source-safety/parity hijau |
| Fixture corpus | **PASS** | `P2IntegrationTests` tetap memakai `spikes/fixtures/small.csv` + `dirty.csv` |
| Export parity (M-03/M-04, bukan baris exit eksplisit) | **FAIL untuk desimal eksponen** | N-12: `.decimal → .string` setelah export→re-import |

Tidak ada exit criterion yang gagal total, tetapi klaim M-04 “FIXED” belum dapat dipertahankan menyeluruh (N-12).

---

## 4. Tabel temuan baru

Severity: **blocking** = harus diperbaiki sebelum gate; **major** = gap kontrak signifikan, harus ditutup atau **diratifikasi** deferralnya; **minor** = edge/polish. Semua saran **tidak diterapkan** reviewer.

| ID | Sev | Kriteria / Spek | Lokasi | Bukti (ringkas) | Expected vs Actual | Saran (tidak diterapkan) |
|---|---|---|---|---|---|---|
| **N-12** | **major** | §4.8 export date/decimal formatting + settings reproducible; M-04 (dan N-03) | `Sources/DataEngine/CSVExport.swift:174-188` (`formatDecimal`; guard `:177-179`), header kontrak `:5-10`; inheritance `DataEngine.swift:658-663` | Import `v:decimal` nilai `0.00001`, `10000000000000000.0`, `100000000000000000.0` → export `1e-05`, `1e+16`, `1e+17` (unquoted, tanpa titik desimal) → re-import dengan config sama → `v:string`; locale `;`/`,`/`.`: `0,00001` → `1e-05`, `10000000000000000,0` → `1e+16` → `v:string`; tanpa diagnostic/conversion | Export harus dapat diparse balik oleh settings terekam (schema/nilai sama); aktual: notasi ilmiah tidak dikenali `ColumnParsing.normalizedNumber`, seluruh kolom turun ke `.string` secara senyap | Format desimal tanpa eksponen (fixed-point/`Decimal`/formatter), atau dukung eksponen di parser import; tambah test parity `1e-5`/`1e16` untuk kedua locale; jika didefer, buat DEC-BRIEF eksplisit dan koreksi klaim M-04 |
| **N-13** | minor | §5.6 handle lifecycle; diagnosis error API publik | `Sources/DataEngine/DataEngine.swift:752-755`; error `:1000,1012` | File source dihapus setelah import+evict → `reload` melempar `EngineError.sourceChangedOnReload`, bukan `ImportError.fileNotFound` (r2 mencatat `fileNotFound`) | File hilang dan file berubah harus dapat dibedakan untuk diagnosis/recovery; aktual disatukan sebagai “changed” | Cek keberadaan file lebih dulu (`fileNotFound`/error khusus `sourceMissingOnReload`), atau pesan yang menyebut kedua kemungkinan; test regresi |
| **N-14** | minor | §3.5 null/empty/invalid **visually** distinguishable; N-08 | `Sources/DataEngine/DataEngineModels.swift:635-642`; test `P2Remediation2Tests.swift:216-226` | `PreviewCell.invalid(original: "").displayString == ""` (quoted-empty pada override integer); `PreviewPage.rows` juga `""`, sama dengan null/empty. `invalid(abc)` baru terbedakan | `rows`/grid harus bisa membedakan invalid; aktual hanya `cells` yang membedakan (didokumentasikan sebagai “prefer cells”) | Beri sentinel tampilan untuk invalid empty (mis. `""` vs `∅`/`<invalid>`), atau nyatakan resmi `cells` satu-satunya API tampilan + update test/§3.5; STATE jangan menulis N-08 FIXED tanpa caveat |
| **N-15** | minor (kualitas test/klaim) | Protokol §2/§4 (test regresi merah sebelum fix); klaim TASKS/STATE | `Tests/DataEngineTests/P2Remediation2Tests.swift:73-94,205-226`; `STATE.md:36,94`; `TASKS.md:42`; commit `c096494` message | Eksperimen pada tree `ece4f46` + test baru: 11 test dapat dikompilasi (M-05 tidak, API baru), **3 PASS** (`testCustomNullRepresentationRoundTripsWhenRecordedAsToken`, `testQuotedFieldsAreLiteralAndUnquotedTokensAreNull`, `testQuotedEmptyOnIntegerOverrideIsInvalidNotSilentlyNull`), **8 FAIL**; M-05 merah hanya compile-error | Klaim “12 test regresi” berarti setiap test merah di commit lama; aktual 3 adalah contract/ratification test yang sudah benar di kode lama (N-07 memang ratifikasi, bukan perubahan perilaku) | Koreksi narasi menjadi “12 test: 8 regresi perilaku + 3 kontrak/ratifikasi + 1 compile-red (API baru)”; tambahkan catatan metode ke TASKS/STATE; tidak perlu memaksa test lama merah untuk item ratifikasi |
| **N-16** | minor (ledger/kepatuhan) | §8 single source of truth; kejujuran STATE/TASKS | `STATE.md:60,85,106,107`; `docs/phase-2/gate-readiness.md:13,19,41,42` | `STATE.md:85` masih “gate round 2 PENDING”; `:106` “reload tanpa fingerprint … → P3” (sudah diimplementasi); `:107` “decimal memakai representasi Double” (masih benar untuk kasus N-12 tetapi bertentangan dengan “FIXED”); `:60` menulis FIXED sekaligus “Gap” M-03/M-04; readiness masih 167/167 | Satu status yang konsisten dan dapat dipercaya sesi berikutnya; aktual kontradiksi/basi | Update STATE/readiness: tandai M-04 partial (N-12), hapus residual fingerprint, samakan angka 190/190, hapus “Gap” yang sudah fixed atau beri label historis |
| **N-17** | minor | §4.8 pengaturan export harus menghasilkan output yang dapat diimpor; validasi settings | `DataEngine.swift:652-664`, `DataEngineModels.swift:380-394`, `CSVExport.swift:174-188` | Config `decimal = ",", thousands = "."`; export dengan `CSVExportSettings(decimalSeparator: ".")` eksplisit → `1.234.5` (integer digroup dengan `.`, desimal juga `.`), re-import → `.string` | Settings export yang saling bertentangan harus ditolak (`invalidOperation`) seperti validasi import; aktual menghasilkan output ambigu tanpa error | Validasi `decimalSeparator != thousandsSeparator` (dan delimiter) di jalur export; test negatif |
| **N-18** | minor (pre-existing, bukan REM-2) | §4.8 export dialog (delimiter) / parity round-trip dengan settings terekam | `DataEngineModels.swift:369-394` (default `delimiter: ","`), `DataEngine.swift:652-664` (hanya date/decimal/thousands yang diwarisi) | Import `delimiter: ";"`, nilai string `a;b`; export default → `v,w\n1,a;b\n` (tanpa quote); re-import dengan config `;` → `ImportError.malformedRow` | Export default sebaiknya mewarisi delimiter config (seperti decimal/thousands), atau mendokumentasikan bahwa caller wajib menyetel delimiter; aktual round-trip gagal tanpa peringatan | Warisi delimiter dari `sourceConfig` bila settings tidak eksplisit, atau tambahkan peringatan/test parity multi-kolom; test N-03 saat ini lolos kebetulan karena nilai desimal mengandung koma |

**Jumlah temuan baru:** 0 blocking, **1 major**, **6 minor** (7 total) — ditambah catatan residual di §8.

---

## 5. Detail bukti probe

### 5.1 B-01 — header collision (FIXED)

```
B01 header=[a,a,a_2] names=["a", "a_2", "a_2_2"] unique=true rows=1
B01 header=[a,a_2,a] names=["a", "a_2", "a_3"] unique=true rows=1
B01 header=[a,a,a_2,a_2] names=["a", "a_2", "a_2_2", "a_2_3"] unique=true rows=1
B01 header=[a,a,a] names=["a", "a_2", "a_3"] unique=true rows=1
B01 header=[,,a] names=["column1", "column2", "a"] unique=true rows=1
B01 header=[a,,a] names=["a", "column2", "a_2"] unique=true rows=1
B01 header=[id,id,id_2] names=["id", "id_2", "id_2_2"] unique=true rows=1
B01 engine names=["a", "a_2", "a_2_2"] unique=true
B01 special names=["a,b", "c\"d", "e"] unique=true
EXIT=0
```

### 5.2 B-02 — sampled vs exact (FIXED)

```
B02 quick basis.isSampled=true scanned=3/20 statLabel.sampled=true min.isExact=false min.isSampled=true minValue=Optional(0) maxValue=Optional(13)
B02 full basis.isSampled=false statLabel.isExact=true min.isExact=true minValue=Optional(0) maxValue=Optional(19)
B02 typed column=d type=date isSampled=true min.isExact=false min.isSampled=true minValue=date(2024-01-01)
B02 typed column=x type=decimal isSampled=true min.isExact=false min.isSampled=true minValue=decimal(0.5) maxValue=decimal(9.5)
```

Nilai sampled (0..13) berasal dari sample 3 baris, bukan full scan (0..19), jadi label sampled konsisten dengan nilai.

### 5.3 B-03 / N-04 — cancellation

```
B03 type=integer outcome=CancellationError
B03 type=integer schemaUnchanged=true schema=v:string
B03 type=string outcome=CancellationError
B03 type=string schemaUnchanged=true schema=v:string
B03 survived (no trap)
N04 type=integer CancellationError schemaSame=true previewSame=true configSame=true generationSame=true statusSame=true
N04 type=string  CancellationError schemaSame=true previewSame=true configSame=true generationSame=true statusSame=true
N04 success applied=v:integer failed=1 cells=[value(1)], [invalid(abc)]
```

Tidak ada SIGILL/trap; kegagalan cancellation tidak mengubah dataset. Jalur sukses tetap meng-commit hasil konversi.

### 5.4 B-04 — reload fidelity

```
B04 drop-reorder resident=true columns=["c", "a"] order=["c", "a"]/["c", "a"] schemaBefore=c:integer,a:integer schemaAfter=c:integer,a:integer rowsEqual=true rows=[3,1], [6,4]
B04 keepOriginal equal=true rows=[1], [abc] schema=v:string
B04 override-then-drop equal=true columns=["b"] rows=[2]
CX before schema=b:decimal,a:date order=["b", "a"] cells=[1234.5 | 2024-01-02T00:00:00Z], [8.5 | 2024-03-04T00:00:00Z]
CX after  schema=b:decimal,a:date order=["b", "a"] cells=[...] equal=true
CX preview-limit importRows=4 partial=true reloadedRows=4 rows=[0], [1], [2], [3]
CX convertToNull equal=true diagnostics=1/1 status=succeededWithWarnings
```

### 5.5 N-01 / N-02 — null, empty, token

```
N01 original cells=[value(1) | null], [value(2) | empty], [value(3) | value(NA)]
N01 exported="id,name\n1,NA\n2,\"\"\n3,\"NA\"\n"
N01 after cells=[value(1) | null], [value(2) | empty], [value(3) | value(NA)] equal=true

N02 unrecorded token error=EngineError.invalidOperation(nullRepresentation must match one of the recorded missingValueTokens)
N02 recorded original=[value(1) | null], [value(2) | value(MISSING)]
N02 recorded exported="id,name\n1,MISSING\n2,\"MISSING\"\n"
N02 recorded after equal=true
N02 case-variant exported="id,name\n1,missing\n2,\"MISSING\"\n" → after=[null], [value(MISSING)]
X collision before=[null], [value(missing)], [empty] exported="v\nMISSING\n\"missing\"\n\"\"\n" after equal=true
```

### 5.6 N-03 — decimal / thousands

```
N03 import schema=v:decimal rows=[1234.5], [8.5], [-2000.25]
N03 exported="v\n\"1.234,5\"\n\"8,5\"\n\"-2.000,25\"\n"
N03 reimport schema=v:decimal rowsEqual=true cellsEqual=true
N03 int importSchema=n:integer exported="n\n1.234\n12.345.678\n"
N03 int reimportSchema=n:integer rows=[1234], [12345678]
```

Export memakai default delimiter `,` sementara config `;`; nilai desimal mengandung koma sehingga ter-quote dan tetap terbaca. Ini juga alasan test N-03 lolos (lihat N-18).

### 5.7 N-04 / N-05 — atomicity dan reload policy

```
N05 override applied=v:string failed=1
N05 reload resident=true schema=v:string cellsEqual=true rows=[1], [abc]
N05 configPolicy=rejectOperation configOverrides=["v": "integer"]
X import-override reload schema=v:integer equal=true
X auto-evict override reload resident=true schema=v:string rows=[1], [abc]
X rejected override error=ImportError.conversionRejected(v,1) unchanged=true
```

### 5.8 M-05 — fingerprint

```
M05 same-source reload resident=true rows=[1], [2] gen=0 status=succeeded
M05 size-change error=EngineError.sourceChangedOnReload metaStatus=stale
M05 restored-content-same-size error=EngineError.sourceChangedOnReload
M05 touch-only (same content, mtime+30s): reload REJECTED EngineError.sourceChangedOnReload
M05 same-size+same-mtime changed-content: reload ACCEPTED rows=[1], [9]
M05 missing-source error=EngineError.sourceChangedOnReload
```

Interpretasi:
- Source berubah (size beda) **ditolak** dan handle tetap evicted/stale: sesuai DEC-BRIEF-12.
- Source sama (bytes+mtime) → reload sukses, generation dipertahankan.
- **False positive:** konten identik tetapi mtime berubah (touch/sync) → reload ditolak. Ini konsekuensi langsung opsi size+mtime yang diratifikasi; bukan temuan blocking, tetapi risiko UX yang harus tercatat.
- **False negative:** konten berubah dengan **size sama dan mtime dikembalikan** → reload **menerima** konten baru secara senyap (`1,9`). Ini batas inheren fingerprint size+mtime; decision-log belum mendokumentasikan batas ini.
- Source hilang kini menjadi `sourceChangedOnReload` (N-13).

### 5.9 N-07 / N-08

```
N07 default cells=[null], [value(NA)], [empty]
N07 unquoted-empty-int cells=[value(1)], [null] conversions=[] issues=0
N07 quoted-empty-int cells=[invalid()] display="" conversions=[failed=1 examples=[""]] issues=1
N07 quoted-NA-int cells=[invalid(NA)], [null]
N08 invalid cells=[invalid(abc)] display="abc" rows=[abc]
```

Perilaku quoted-literal sesuai DEC-BRIEF-13; quoted-empty pada integer menjadi invalid terlihat di `cells`, bukan silent null. Namun display empty-original tetap `""` (N-14).

### 5.10 N-09 / N-10 / N-11

```
N09 from=0 to=3 order=["b","c","d","a"] schema=["b","c","d","a"] equal=true
N09 from=3 to=0 order=["a","b","c","d"] schema=["a","b","c","d"] equal=true
N09 from=0 to=1 order=["b","a","c","d"] schema=["b","a","c","d"] equal=true
N09 from=2 to=0 order=["c","b","a","d"] schema=["c","b","a","d"] equal=true
N09 from=1 to=2 order=["c","a","b","d"] schema=["c","a","b","d"] equal=true
N09 after-reload preview=["c","a","b","d"] schema=["c","a","b","d"] order=["c","a","b","d"] equal=true
N10 importPreview limit=3 rows=3 total=20 | enginePreview limit=3 rows=3
```

N-11 tertutup oleh assertion state di test N-04 + probe generation/status.

### 5.11 M-01 / M-02 / M-08

```
M01 convertToNull attempted=8 succeeded=1 failed=7 examples=5 applied=integer
M01 reject error=ImportError.conversionRejected(v,7)
M01 keepOriginal failed=7 applied=string schema=v:string rows=[1],[abc],[def],[ghi],[jkl],[mno],[pqr],[stu]
M02 emptyString cells=[value(1)], [empty]
M02 default cells=[value(1)], [null]
M02 invalid cells=[invalid(abc)] invalidOriginal=Optional("abc") display="abc"
M08 afterPin+importB A.isResident=true A.isPinned=true bResident=true pinnedCount=1
M08 explicit evict pinned error=EngineError.datasetPinned
M08 afterUnpin A.isResident=false evicted=2
```

### 5.12 M-03 / M-04 / N-12

```
M03 default equal=true exported="id,name\n1,\n2,\"\"\n3,\"NA\"\n"
M04 date-decimal before=d:date,v:decimal,dt:datetime after=sama rowsEqual=true
    exported="d,v,dt\n2024-01-02,8.0,2024-01-02 03:04:05\n2024-03-04,9.0,2024-03-05 06:07:08\n"

DE import schema=v:decimal rows=[1e-05], [0.0001], [1000000000000000.0], [1e+16], [1e+17], [0.1], [8], [-1e-05]
DE exported="v\n1e-05\n0.0001\n1000000000000000.0\n1e+16\n1e+17\n0.1\n8.0\n-1e-05\n"
DE reimport schema=v:string rows=[1e-05], [0.0001], [1000000000000000.0], [1e+16], [1e+17], ...
DE reimport conversions=[]

DL (locale ; , .) import schema=v:decimal
DL exported="v\n1e-05\n0,0001\n8,5\n1e+16\n"
DL reimport schema=v:string rows=[1e-05], [0,0001], [8,5], [1e+16]
```

N-12: satu kelas nilai desimal valid (magnitudo < `1e-4` atau ≥ `1e16`) tidak dapat diparse balik dengan settings terekam; tipe kolom turun `.decimal → .string` tanpa warning.

### 5.13 Regresi lain (positif)

```
R quote-all schema=id:integer,text:string cells=[a,b], [say "hi"], [line1\nline2], null, empty, NA
R quote-all exported="id,text\n1,\"a,b\"\n2,\"say \"\"hi\"\"\"\n3,\"line1\nline2\"\n4,\n5,\"\"\n6,\"NA\"\n"
R quote-all reimport equal=true rowsEqual=true
R header-before=["a,b", "c\"d", "e"] after=sama equal=true exported="\"a,b\",\"c\"\"d\",e\n1,2,3\n"
R preview.rows==cells.displayString true
R default-export="a,b\n1,2\n3,\n"
R pipeline custom-null error=EngineError.invalidOperation(...)
R no-token export error=EngineError.invalidOperation(emptyStringPolicy .emptyString requires a non-empty missing token for export nulls)
```

Regresi positif: quoting QUOTE_ALL, header ber-delimiter/quote, konsistensi `rows` vs `cells`, export default dataset sederhana, dan penolakan eksplisit konfigurasi yang tidak dapat round-trip.

---

## 6. Kualitas test

**Yang benar:**
- 12 test baru ada, dieksekusi, dan meng-assert nilai/state (bukan sekadar “tidak crash”): cells equality, schema/order, error type, state unchanged, metadata stale, preview bound.
- Test lama tidak dihapus/di-skip. Dua perubahan test lama memang konsekuensi kontrak:
  - `P2RemediationTests.testReloadPreservesDroppedColumnsAndOrder`: ekspektasi schema `["a","c"]` → `["c","a"]` (N-09).
  - `LifecycleMemoryExportTests.testExportEncodingAndNullRepresentation`: menambah token “NULL” agar skenario encoding/null yang sudah ada tetap valid di bawah validasi N-02.
  - Keduanya bukan pelemahan assertion; tidak ada `XCTSkip`/assertion dihapus.

**Eksperimen “merah sebelum fix” (tree `ece4f46`, `git archive` ke `/tmp`, test baru disalin; M-05 dikeluarkan karena memakai API baru):**

```
Executed 11 tests, with 14 failures (1 unexpected)
PASS: testCustomNullRepresentationRoundTripsWhenRecordedAsToken
PASS: testQuotedFieldsAreLiteralAndUnquotedTokensAreNull
PASS: testQuotedEmptyOnIntegerOverrideIsInvalidNotSilentlyNull
FAIL (behavior): EmptyStringPolicyRoundTrip, CustomNullRepresentationMustBeRecorded,
                 DecimalAndThousands..., CancelledSchemaOverride..., ReloadSucceeds...,
                 InvalidCellDisplay..., ReorderUpdatesSchemaOrder, ImportPreviewHonors...
```

Kesimpulan:
- 8 test adalah regresi perilaku yang valid (merah di `ece4f46`, hijau `c096494`).
- 3 test sudah hijau di `ece4f46`; dua di antaranya memang menguji perilaku yang **tidak berubah** (quoted-literal = N-07 ratifikasi) dan satu menguji round-trip token yang sudah bekerja bila token terekam (bagian N-02 yang bukan inti fix validasi). Klaim “12 test regresi” karenanya **overclaim** (N-15), meski bukan berarti fix tidak teruji: N-02 validasi, N-01, N-03, N-04, N-05, N-08, N-09, N-10, N-11 semuanya punya test yang merah di commit lama.
- M-05 hanya bisa “merah” sebagai compile-error karena `EngineError.sourceChangedOnReload` adalah API baru; ini wajar, tetapi TASKS/STATE sebaiknya menyebut metode verifikasi secara eksplisit.

**Celah cakupan test (yang memungkinkan N-12/N-13/N-14 lolos):**
| Test / area | Celah |
|---|---|
| `testDecimalAndThousandsSeparatorsAreHonoredOnExport` | Hanya `1.234,5/8,5`; tidak menguji nilai yang diformat eksponen (`1e-5`, `1e16`) → N-12 |
| `testReloadRejectsChangedSourceFile` | Hanya perubahan size (tulis 4 baris); tidak menguji mtime-only, size sama, atau file hilang → N-13/residual |
| `testQuotedEmptyOnIntegerOverrideIsInvalidNotSilentlyNull` | Meng-assert `displayString == ""`, jadi mengunci perilaku yang masih ambigu terhadap §3.5 → N-14 |
| `testCancelledSchemaOverrideLeavesDatasetUntouched` | Tidak meng-assert `generation`/`status` (probe reviewer menunjukkan keduanya tetap; minor) |
| `testCustomNullRepresentationRoundTripsWhenRecordedAsToken` | Sudah hijau di commit lama; tidak menambah daya regresi |
| `testImportProfileExportDoNotBlockMainActor` (lama) | Masih `ticks > 0`; tidak mengukur gap/blok (caveat r1 tetap) |

---

## 7. Kepatuhan protokol, scope, dan ledger

| Aspek | Penilaian |
|---|---|
| §2 loop / verify | Commit per task `P2/TASK-*`; `scripts/verify.sh` gagal hanya karena sandbox manifest di harness review; fallback hijau 190/190. Angka 190 konsisten (178 + 12). |
| §4 scope control | Tidak ada scope creep: `c096494` hanya `Sources/DataEngine` (3 file) + `Tests/DataEngineTests` (3 file, 1 baru); `40f1d4c` hanya docs. Tidak ada perubahan Domain/Persistence/UI. |
| §7 anti self-review | Review ini sesi/agent berbeda, read-only; reviewer tidak mengubah kode/test/ledger. |
| §8 DEC-BRIEF | **DEC-BRIEF-12 dan DEC-BRIEF-13 benar-benar ada dan bertanda RATIFIKASI owner** (`decision-log.md:31-32`), begitu pula lingkup REM-2 (`:33`). Deferral M-06/M-07/M-09/M-10 tetap tercatat di DEC-BRIEF-11 (`:29`). Gate scope = engine tetap eksplisit. |
| A4 (larangan menyetel test) | Tidak ada test dihapus/di-skip; dua perubahan test lama dapat dipertanggungjawabkan. Namun klaim “12 regresi” tidak akurat (N-15). |
| Kejujuran STATE/readiness | Sebagian positif (residual benchmark/settings/format dicatat), tetapi ada kontradiksi/basi (N-16) dan klaim “M-04 FIXED”/“N-08 FIXED” yang overclaim terhadap N-12/N-14. |
| Dokumentasi N-07 | Konvensi quoted-literal terdokumentasi di doc-comment kode (`DataEngineModels.swift:10-18`, `CSVImport.swift:427-443`) + decision-log. Spek eksternal (symlink) tidak diubah dan belum menyebut quoting; karena DEC-BRIEF normatif, ini dapat diterima, tetapi sebaiknya spec/import-contract diperbarui saat owner mengedit Spek. |
| Benchmark | Tidak ada klaim 1M/RSS baru; deferral benchmark (M-06) tetap diratifikasi. |
| Sumber tidak berubah | Import read-only; export source protection & parity tetap hijau. |

**Ratifikasi yang benar-benar ada:** DEC-BRIEF-8 (replay transform), DEC-BRIEF-9 (pin = in-use), DEC-BRIEF-10 (pisah `ProfileStatistic`/`ProfileLabel`), DEC-BRIEF-11 (gate scope engine + deferral M-06/M-07/M-09/M-10), DEC-BRIEF-12 (fingerprint), DEC-BRIEF-13 (quoted = literal), REM-1/REM-2 scope. Tidak ada deferral untuk N-12 (format desimal eksponen).

---

## 8. Sisa risiko & deferral

**Diratifikasi (boleh tetap terbuka untuk gate engine ini):**
1. **M-06** benchmark 1M/release + angka RSS — DEC-BRIEF-11 → P6.
2. **M-07** persistensi settings ke `*.dataprep` — DEC-BRIEF-11 → P3.
3. **M-09** histogram numeric + confidence type suggestion (§4.3) — DEC-BRIEF-11.
4. **M-10** export preflight (estimasi row/col + warning unresolved errors) — DEC-BRIEF-11.
5. **M-08** kontrak “in use = pinned” — DEC-BRIEF-9 (definisi kontrak).
6. **M-05/N-06** pendekatan fingerprint size+mtime — DEC-BRIEF-12 (bukan deferral, melainkan pilihan implementasi yang diratifikasi).
7. Gate scope = **engine**; P2-DESIGN dan `[UI]` Explore di luar gate ini — DEC-BRIEF-11.

**Tidak diratifikasi / masih terbuka:**
- **N-12** (major) format desimal eksponen → `M-04` masih partial. Perlu fix atau DEC-BRIEF deferral eksplisit.
- **N-13..N-18** (minor) diagnosis reload, display invalid empty, klaim test, ledger basi, validasi settings, delimiter export.
- **Fingerprint size+mtime** memiliki false positive (touch tanpa perubahan konten → reload ditolak) dan false negative (konten berubah dengan size+mtime sama → diterima senyap). Ini batas inheren pilihan DEC-BRIEF-12; decision-log/STATE sebaiknya mendokumentasikan batas ini secara eksplisit.
- **Config `emptyStringPolicy: .emptyString` tanpa `missingValueTokens` non-kosong** dapat diimpor tetapi **tidak dapat diekspor** (export melempar `invalidOperation` karena tidak ada token null); ini eksplisit, bukan silent, tetapi membatasi §4.8 untuk config yang valid.
- **Export default tidak mewarisi delimiter** import (N-18).
- **Responsiveness guard** masih lemah secara assertion (`ticks > 0`), caveat r1 tidak ditutup.
- **UI Explore belum ada**, sehingga kontrak `cells`/`rows` belum dikonsumsi UI; risiko interpretasi visual tetap.
- **Preview query O(n log n)** per request; budget memakai estimasi, bukan RSS.

---

## 9. Limitasi review & pertanyaan untuk owner

1. **Verifikasi resmi:** `./scripts/verify.sh` gagal hanya karena `sandbox-exec` ditolak harness review (kompilasi manifest), bukan kode. Apakah owner menerima `swift test --disable-sandbox` sebagai bukti setara? (Sama seperti r1/r2.)
2. **N-12 (M-04):** apakah format desimal eksponen dianggap **blocking/major** (klaim “FIXED” tidak benar) atau **didefer** dengan DEC-BRIEF? Rekomendasi reviewer: perbaiki minimal `formatDecimal` agar tidak menghasilkan eksponen (atau dukung eksponen di parser), lalu tambah test parity; jika didefer, ratifikasi eksplisit dan koreksi STATE.
3. **N-13:** apakah reload file hilang sebaiknya mengembalikan error khusus “missing” (bukan “changed”)? Rekomendasi: pisahkan untuk diagnosis/recovery.
4. **N-14:** apakah `displayString` invalid empty harus diberi sentinel, atau `cells` resmi menjadi satu-satunya API tampilan? Jika yang kedua, update §3.5/STATE dan jangan klaim N-08 FIXED tanpa caveat.
5. **N-15:** apakah owner menerima klasifikasi ulang “8 regresi perilaku + 3 kontrak/ratifikasi + 1 compile-red”?
6. **Fingerprint:** apakah false positive mtime-only dapat diterima (mis. tool sync menyentuh file), dan apakah batas false negative perlu dicatat di DEC-BRIEF-12?

---

## 10. Lampiran — perintah & output ringkas

```bash
# 0) keadaan tree
git status --short            # kosong (0 entri)
git log --oneline -6          # 40f1d4c c096494 aa45347 ece4f46 4890a0f c2accd0

# 1) jalur resmi (gagal karena sandbox harness, bukan kode)
./scripts/verify.sh           # sandbox-exec: sandbox_apply: Operation not permitted; exit 1

# 2) fallback
swift build --disable-sandbox # Build complete! (5.52s)
swift test --disable-sandbox  # 190 tests, 0 failures, 80.783 s
swift test --disable-sandbox --filter 'P2Remediation2Tests|P2RemediationTests'
                              # 23 tests, 0 failures, 0.999 s

# 3) probe (package SPM /tmp/p2r3probe, path dependency; dihapus setelah review)
./.build/debug/P2R3Probe b01 | b02 | b03 | b04 | n01 | n02 | n03 | n04 | n05 |
                          n07 | m01 | m02 | m08 | n08n11 | parity | m05 |
                          regress | extra | de | dl | weak | complex

# 4) eksperimen test lama (tree ece4f46 via git archive ke /tmp; dihapus)
swift test --disable-sandbox --filter P2Remediation2Tests
# 11 test (M-05 dikeluarkan karena API baru): 3 PASS, 8 FAIL perilaku
```

**Kebersihan:** tidak ada perubahan kode/test/STATE/TASKS/decision-log/readiness; `git status --short` sebelum review kosong; satu-satunya file baru adalah laporan ini. `/tmp/p2r3probe`, `/tmp/p2r3old`, dan seluruh direktori data probe dihapus setelah review.
