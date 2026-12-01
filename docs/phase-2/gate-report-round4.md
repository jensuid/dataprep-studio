# Laporan Gate P2 (round 4) — Data Engine & Explore

- **Tanggal:** 2026-12-01 (Asia/Jakarta)
- **Reviewer:** sesi/agent independen `p2-gate-reviewer-r4` — tidak menulis kode yang direview, tanpa konteks percakapan sesi implementasi
- **Commit yang direview:** `655e56a` (HEAD, `main`; docs) di atas `67b7164` (REM-3 kode); riwayat: `655e56a` ← `67b7164` ← `258c815` (r3 FAIL) ← `40f1d4c`/`c096494` (REM-2) ← `aa45347`
- **Keadaan tree sebelum review:** bersih (`git status --short` kosong, 0 entri)
- **Sifat review:** read-only. Satu-satunya file yang ditulis reviewer adalah laporan ini. Semua probe dijalankan di `/tmp` (package SPM terpisah + path dependency, API publik saja), lalu dibersihkan.
- **Keputusan akhir:** rekomendasi reviewer di bawah; **PASS/FAIL tetap diratifikasi owner**.

---

## VERDICT: **PASS-WITH-CAVEATS**

Alasan ringkas:

1. **Semua blocking/major r1–r3 tertutup atau deferral-nya diratifikasi owner.** B-01..B-04, M-01..M-04, M-08, N-01..N-05, N-08..N-11, dan N-12..N-18 lulus probe independen. Tidak ada **blocking baru** dan tidak ada **major baru**.
2. **N-12 (satu-satunya major r3, sekaligus penutup M-04) benar-benar fixed.** Nilai desimal yang di Swift menjadi notasi ilmiah (`1e-05`, `1e+16`, `1e+17`) kini diekspor fixed-point, punya titik/koma desimal, tidak mengandung `e`, dan re-import tetap `.decimal` dengan nilai/rows identik — termasuk locale `,`/`.`, nilai 17 digit `12345678901234567` (≈`1.2345678901234567e16`), nilai negatif, dan magnitudo ekstrem (`1e±100`, `1e±308`, `Double.greatestFiniteMagnitude`, `5e-324`).
3. **N-13, N-14, N-17, N-18 fixed sesuai kontrak** (missing vs changed, `<invalid>`, validasi separator, delimiter warisan + quote benar).
4. **Exit criteria P2 terpenuhi** (integration, responsiveness, sampled-vs-exact, memory/handle, source safety) — dengan caveat kualitas assertion responsiveness yang sudah tercatat sejak r1.
5. **196/196 terverifikasi** (fallback `--disable-sandbox`; jalur resmi gagal hanya karena sandbox manifest), filter remediasi **29/29**.

Caveat yang membuat verdict bukan **PASS**:

- **N-19 (minor, ledger):** `docs/phase-2/gate-readiness.md:41` masih menyebut N-13 sebagai sisa gap, bertentangan dengan banner/§3.6/STATE yang menyatakan N-13 fixed; batas fingerprint (false positive mtime-only / false negative size+mtime) juga belum didokumentasikan seperti diminta r3.
- **N-20 (minor, klaim test):** "6 test regresi" sebenarnya **5 merah perilaku + 1 merah compile** (N-13 memakai API baru `sourceMissingOnReload`). Tidak ada test yang hijau di commit lama, jadi substansinya kuat, tetapi metode sebaiknya dicatat seperti REM-2 (N-15).
- **N-21 (minor, pre-existing):** validasi export menolak `decimal == thousands` dan separator yang sama dengan delimiter, tetapi **menerima newline/quote sebagai separator numerik** dan menghasilkan output yang tidak dapat di-round-trip dengan config import yang valid.
- **N-22 (minor, pre-existing, kelas yang sama dengan N-18):** export default hanya mewarisi delimiter/date/decimal/thousands — **tidak** mewarisi `encoding` dan `quoteCharacter`. Config import non-default (mis. isoLatin1 atau quote `'`) tidak dapat di-round-trip dengan settings terekam; export latin1 menghasilkan mojibake saat re-import, quote `'` menghasilkan `malformedRow`.

Ini bukan penolakan atas remediasi REM-3: seluruh temuan blocking/major tertutup dan perilaku inti terbukti. Ini penolakan untuk menutup gate tanpa caveat, karena masih ada minor terbuka (baru + residual) yang tidak diratifikasi sebagai deferral.

---

## 1. Eksekusi verifikasi

### 1.1 Keadaan tree

```
$ git status --short
(empty)
$ git log --oneline -6
655e56a P2/docs: close TASK-P2-REM-3 (gate r3 minors/major fixed)
67b7164 P2/TASK-P2-REM-3: close gate r3 N-12..N-18
258c815 P2/gate r3: FAIL — 0 blocking/1 major; record N-12..N-18
40f1d4c P2/docs: close TASK-P2-REM-2 and record ratified r2 decisions
c096494 P2/TASK-P2-REM-2: close gate r2 N-01..N-11 + source fingerprint
aa45347 P2/gate r2: FAIL — 0 blocking/7 major; record N-01..N-11
```

### 1.2 `./scripts/verify.sh` (jalur resmi)

```
$ ./scripts/verify.sh
verify: swift build
[0/1] Planning build
error: 'swift-data-prep': Invalid manifest (compiled with: [... swiftc ... Package.swift ...])
sandbox-exec: sandbox_apply: Operation not permitted
error: ExitCode(rawValue: 1)
$ echo $?
1
```

Kegagalan terjadi **saat kompilasi manifest SwiftPM**, sebelum satu baris kode proyek dikompilasi: `swiftc` mencoba `sandbox-exec` dan ditolak sandbox bertingkat harness review. Ini **bukan kegagalan kode/test repo** dan bukan bukti test merah (sama seperti review r1–r3). Fallback yang diminta dipakai dan dilaporkan terpisah.

### 1.3 Jalur fallback (sandbox flag, bukan perubahan perilaku test)

```
$ swift build --disable-sandbox
Build complete! (5.36s)                                  # exit 0

$ swift test --disable-sandbox
Test Suite 'All tests' passed
     Executed 196 tests, with 0 failures (0 unexpected) in 21.950 (21.995) seconds

$ swift test --disable-sandbox --filter 'P2Remediation3Tests|P2Remediation2Tests|P2RemediationTests'
Test Suite 'Selected tests' passed
     Executed 29 tests, with 0 failures (0 unexpected) in 0.480 (0.493) seconds

$ swift test --disable-sandbox --filter P2Remediation3Tests
     Executed 6 tests, with 0 failures (0 unexpected) in 0.087 (0.088) seconds

$ swift test --disable-sandbox --filter 'P2Remediation2Tests|P2RemediationTests'
     Executed 23 tests, with 0 failures (0 unexpected) in 0.296 (0.301) seconds
```

196/196, 0 failure, 0 skip — klaim **196/196 terverifikasi**. Ini = 190 test r3 + 6 test `P2Remediation3Tests`; filter 29 = 6 + 12 (`P2Remediation2Tests`) + 11 (`P2RemediationTests`).

### 1.4 Metode probe

Probe = package SPM `/tmp/p2r4probe` (executable) dengan `.package(path: "/Volumes/.../swift-data-prep")`, hanya memakai API publik `DataEngine`/`CSVImport`/`PreviewCell`. Setiap subperintah dijalankan sebagai **proses terpisah** supaya trap/crash terdeteksi dari exit code (semua exit 0 kecuali dua probe negatif yang memang mendeteksi N-22). 24 subperintah dalam run konsolidasi + 3 probe tambahan (TSV/quote/encoding). `/tmp/p2r4probe`, `/tmp/p2r4old`, dan seluruh direktori data probe dihapus setelah review.

---

## 2. Status temuan r1–r3

### 2.1 Blocking/major r1–r3

| ID | Status reviewer | Bukti probe (ringkas) |
|---|---|---|
| **B-01** crash header collision | **FIXED** | `a,a → [a,a_2]`; `a,a,a_2 → [a,a_2,a_2_2]`; `a,a_2,a → [a,a_2,a_3]`; `a,a,a_2,a_2 → [a,a_2,a_2_2,a_2_3]`; `a,a,a → [a,a_2,a_3]`; `,,a → [column1,column2,a]`; `a,,a → [a,column2,a_2]`; `id,id,id_2 → [id,id_2,id_2_2]`; header ber-delimiter/quote `["a,b", "c\"d", "e"]` unik; semua exit 0, urutan = schema. |
| **B-02** sampled vs exact | **FIXED** | quick (threshold 5, sample 3, 20 baris): `isSampled=true`, `scanned=3/20`, `min=sampledValue(0,3,20) isExact=false`, `max=sampledValue(13,3,20) isExact=false`; full: `scanned=20/20`, `min=value(0) isExact=true`, `max=value(19)`; nilai sampled ≠ full. |
| **B-03** crash cancellation | **FIXED** | Dua jalur (`.integer`, `.string`) → `CancellationError`, exit 0, tanpa trap; setelah error schema/preview/generation/status **identik**. |
| **B-04** reload fidelity | **FIXED** | drop `b` + reorder `c` ke depan → evict → reload: `order=["c","a"]`, `schema=c:integer,a:integer`, rows `[[3,1],[6,4]]` identik; `.keepOriginal abc` → reload tetap `v:string`, `[[1],[abc]]`; override-lalu-drop juga hidup. |
| **M-01** failure counts | **FIXED** | 8 nilai (1 valid, 7 invalid): import-override `attempted=8, succeeded=1, failed=7, failedExamples=5`; `.rejectOperation` → `conversionRejected(v,7,5 examples)`; `.keepOriginal` → `failed=7`, `applied=string`; jalur `schemaOverride` juga `8/1/7/5`. |
| **M-02** null/empty/invalid | **FIXED (engine)** | `.emptyString`: `1,` → empty, `2,""` → empty, `3,NA` → null; default: `1,` → null, `2,""` → empty, `3,NA` → null; conversion gagal → `invalid(abc)` + `invalidOriginal=abc` + `display=abc`. |
| **M-03** null/empty/token round-trip | **FIXED** | Default: `[null, empty, value(NA)]` → export `id,name\n1,\n2,""\n3,"NA"\n` (byte identik) → re-import cells/rows identik. |
| **M-04** date/decimal parity | **FIXED (N-12)** | Date `yyyy-MM-dd`, datetime, decimal `8.0/9.5` → export `2024-01-02,8.0,2024-01-02 03:04:05` → re-import schema `date,decimal,datetime` + rows sama. Desimal eksponen/Eropéan ditutup N-12/N-03. |
| **M-08** in-use = pinned | **FIXED (kontrak)** | Budget 1 byte: A dipin → import B tidak mengevict A (`isResident=true`, `isPinned=true`, `pinnedCount=1`); `evict(A)` → `datasetPinned`; `unpin` → A dievict (`isResident=false`), `pinnedCount=0`. |

### 2.2 Temuan N-01..N-18 dan minor r1–r3

| ID | Status reviewer | Bukti probe (ringkas) |
|---|---|---|
| **N-01** `.emptyString` round-trip | **FIXED** | Original `[null, empty, value(NA)]`; export `id,name\n1,NA\n2,""\n3,"NA"\n`; re-import cells identik, null tetap null. |
| **N-02** custom null representation | **FIXED** | Token `MISSING` terekam → export `1,MISSING` (null) vs `2,"MISSING"` (literal) → round-trip identik; token tak terekam → `invalidOperation`, tidak ada file. |
| **N-03** decimal/thousands export | **FIXED** | Locale `; , .`: export `1.234,5 / 8,5 / -2.000,25`, re-import `.decimal` + cells sama; integer `1.234 / 12.345.678` → `1234 / 12345678`, `.integer`. |
| **N-04** cancellation atomicity | **FIXED** | `schemaSame=true, previewSame=true, generationSame=true, statusSame=true` untuk kedua jalur. |
| **N-05** reload `.rejectOperation` + keepOriginal | **FIXED** | Override `v:integer` policy `keepOriginal` pada config `rejectOperation` → evict → reload sukses (`resident=true`), `v:string`, rows `[[1],[abc]]` sama. |
| **N-06** deferral M-05 | **FIXED (ratifikasi DEC-BRIEF-12)** | `decision-log.md:31` — fingerprint size+mtime, **RATIFIKASI owner**; perilaku terverifikasi (lihat N-13). |
| **N-07** quoted = literal | **FIXED (ratifikasi DEC-BRIEF-13)** | `decision-log.md:32` — opsi A, **RATIFIKASI owner**. `NA` → null; `"NA"` → literal; `""` → empty; quoted-empty pada override integer → `invalid("")` + `failed=1` + 1 issue. |
| **N-08** invalid display | **FIXED** | `invalid(abc).displayString == "abc"`, `invalidOriginal == "abc"`; kasus empty ditutup N-14. |
| **N-09** schema vs columnOrder | **FIXED** | Reorder `a→3`: order/schema/preview `["b","c","d","a"]`; setelah evict+reload tetap sama. |
| **N-10** import preview bound | **FIXED** | `maxPreviewRows=3` + 20 baris: `previewPages[0].limit=3`, rows=3, total=20; `engine.preview(limit:100)` → limit=3, rows=3. |
| **N-11** cancellation state assertion | **FIXED (assertion state) + caveat** | Test meng-assert schema/preview/config; `generation`/`status` hanya dikonfirmasi probe reviewer, tidak di-assert test. Perilaku benar; daya regresi test sedikit lebih lemah dari klaim. |
| **N-12** decimal eksponen | **FIXED** | Tidak ada `e-`/`e+`; titik/koma desimal ada; re-import `.decimal`; nilai Double dan rows identik untuk kedua locale, nilai 17 digit (≈`1.2345678901234567e16`), negatif, dan magnitudo ekstrem. Lihat §5.1. |
| **N-13** source hilang vs berubah | **FIXED** | Hapus source → `sourceMissingOnReload`, metadata `stale`/non-resident; ubah isi (size beda) → `sourceChangedOnReload`; dua error string berbeda. |
| **N-14** invalid-empty display | **FIXED** | `cells == invalid(original:"")`, `displayString == "<invalid>"`, `rows == "<invalid>"`; null/empty tetap `""` dan berbeda dari invalid. |
| **N-15** klaim "12 test regresi" | **FIXED** | STATE:36 dan TASKS:42 kini menulis "12 test (8 regresi perilaku + 3 kontrak/ratifikasi + 1 compile-red; N-15)". |
| **N-16** ledger basi/kontradiksi | **PARTIAL → N-19** | Angka 196/196, M-04, "Gap" sudah dikoreksi; tetapi readiness:41 masih menyebut N-13 sebagai sisa, dan batas fingerprint belum didokumentasikan. |
| **N-17** validasi separator | **FIXED** | `decimal==thousands`, `decimal==delimiter`, `thousands==delimiter`, dan collision warisan (`decimal` eksplisit `.` vs `thousands` warisan `.`) → `invalidOperation`, **tidak ada file output/temp**; kasus valid tetap round-trip. |
| **N-18** delimiter export | **FIXED** | Import `;` + nilai `a;b` → export default `id;name\n1;"a;b"\n` (quote benar) → re-import rows sama; delimiter eksplisit `|`/`,` menang dan round-trip; TSV (`\t`) juga round-trip. |

**Rekap:** 0 blocking/0 major terbuka; 4 minor baru (N-19..N-22) + residual yang tercatat di §8.

---

## 3. Exit criteria P2 (TASKS.md)

| Exit criterion | Status reviewer | Bukti |
|---|---|---|
| Import/profile/export integration hijau | **PASS** | 196/196 (21.95 s), `P2IntegrationTests` 4 test hijau; 0 skip |
| Main-thread responsiveness guard | **PASS (caveat kualitas test)** | Suite hijau; `testImportProfileExportDoNotBlockMainActor` masih hanya `ticks > 0`, tidak mengukur gap/blok (caveat r1 tidak ditutup; bukan regresi) |
| Sampled-vs-exact labeling benar | **PASS** | B-02: sampled `isExact=false`/`isSampled=true`, nilai 0..13 dari sample 3/20; full 0..19 exact |
| Memory/handle contract terbukti | **PASS** | drop/reorder/keepOriginal/reject+keepOriginal/pin/evict/reload semua lulus; fingerprint menolak source berubah; source hilang dibedakan |
| Source file tidak berubah saat export | **PASS** | Export ke source (termasuk `overwritePolicy: .overwrite`) → `exportWouldOverwriteSource`; bytes source utuh |
| Fixture corpus | **PASS** | `P2IntegrationTests` tetap memakai `spikes/fixtures/small.csv` (10k) + `dirty.csv` |
| Export parity (kriteria pendukung M-03/M-04, bukan baris exit eksplisit) | **PASS + caveat N-21/N-22** | Normal/eksponen/locale/delimiter/null/token lulus; gap tersisa hanya config non-default (encoding/quote) dan separator numerik newline — lihat §4/§8 |

---

## 4. Tabel temuan baru

Severity: **blocking** = harus diperbaiki sebelum gate; **major** = gap kontrak signifikan, harus ditutup atau **diratifikasi** deferralnya; **minor** = edge/polish. Semua saran **tidak diterapkan** reviewer.

| ID | Sev | Kriteria / Spek | Lokasi | Bukti (ringkas) | Expected vs Actual | Saran (tidak diterapkan) |
|---|---|---|---|---|---|---|
| **N-19** | minor (ledger) | §8 single source of truth; N-16 residual | `docs/phase-2/gate-readiness.md:41`; tidak ada catatan batas fingerprint di `STATE.md`/`decision-log.md` | Readiness:4 (banner) dan STATE:108 menyatakan N-12..N-18 tertutup/N-13 fixed, tetapi readiness:41 masih "Sisa: bedakan file hilang vs berubah (N-13)". `grep` batas fingerprint (false positive/negative) di STATE/decision-log: kosong | Satu status konsisten + batas fingerprint terdokumentasi (rekomendasi r3 §8); aktual kontradiksi internal + batas tidak tercatat | Hapus kalimat "Sisa … (N-13)" atau ubah menjadi "N-13 fixed di `67b7164`"; tambahkan satu baris di Backlog/decision-log: fingerprint size+mtime → touch-only ditolak, perubahan konten dengan size+mtime sama dapat lolos |
| **N-20** | minor (kualitas klaim test) | Protokol §2/§4 (test regresi merah sebelum fix); N-15 | `STATE.md:37`; `TASKS.md:43`; pesan commit `67b7164`; `Tests/DataEngineTests/P2Remediation3Tests.swift:28,50,74,94,115,137` | Eksperimen tree `258c815` (pre-fix) + 6 test baru: **5 merah perilaku** (N-12 dot, N-12 locale, N-14, N-17, N-18; 16 failures, 1 unexpected), **N-13 merah compile** karena `sourceMissingOnReload` belum ada. Tidak ada test yang PASS di tree lama | Klaim "6 test regresi" dapat dipertahankan secara substansi (tidak ada yang hijau di commit lama), tetapi metode "5 perilaku + 1 compile-red" perlu dicatat seperti REM-2/N-15 | Ubah narasi menjadi "6 test: 5 regresi perilaku + 1 compile-red (API baru N-13)" di STATE/TASKS/commit berikutnya; tidak perlu memaksa test lama merah untuk penambahan case error |
| **N-21** | minor (pre-existing; settings validation) | §4.8 output export harus dapat diimpor dengan settings; §4.2 validasi separator import | `Sources/DataEngine/DataEngine.swift:668-684` (hanya cek kesetaraan); `Sources/DataEngine/CSVExport.swift:169-192` (`formatInteger`/`formatDecimal`) | `thousandsSeparator: "\n"` pada kolom integer 1234 → diekspor `"1\n234"` (quoted, embedded newline); `thousandsSeparator: "\""` → `"1""234"`; tidak ada error. Import menolak separator newline (`CSVImport.validate`), jadi artefak tidak dapat di-round-trip dengan config valid mana pun | Export menolak separator newline/quote seperti import, atau mendokumentasikan batasan; aktual menerima dan menghasilkan output non-round-trip | Tambahkan validasi `!decimalSeparator.isNewline`, `!thousandsSeparator.isNewline` (dan quote/escape) di jalur export; test negatif. Bukan regresi REM-3 — N-17 hanya mensyaratkan kesetaraan |
| **N-22** | minor (pre-existing; kelas N-18) | §4.2 "record import settings … reproducible"; §4.8 export encoding; M-03/M-04 parity | `Sources/DataEngine/DataEngine.swift:652-666` (hanya delimiter/date/decimal/thousands yang diwarisi); `DataEngineModels.swift:373,389` (`encoding` default `.utf8`); `CSVExport.swift:102,249-259` (tulis dengan `settings.encoding`, quote hardcoded `"`) | Import isoLatin1 `café` → export default UTF-8 (bytes `… 99,97,102,195,169`) → re-import dengan config isoLatin1 → `cafÃ©`; import quote `'` dengan nilai `a,b` → export `1,"a,b"` → re-import dengan config quote `'` → `ImportError.malformedRow(line:2, expected 2, actual 3)` | Default export mewarisi `encoding`/`quoteCharacter` (atau menolak/memberi warning saat config tidak representable); aktual silent mismatch. `escapeCharacter` terbukti aman (doubled-quote diterima parser) | Wariskan `encoding`/`quoteCharacter` bila setting nil (butuh parameter quote di `CSVExport`), atau tolak/warn + UI wajib menampilkan encoding/quote; test parity encoding non-UTF8 dan quote non-default. Kandidat REM-4 sebelum UI Explore |

**Jumlah temuan baru:** 0 blocking, **0 major**, **4 minor** (N-19..N-22).

Catatan severity: N-22 dan N-21 **bukan regresi REM-3**; keduanya pre-existing dan berada di kelas yang sama dengan N-18 (yang dinilai minor oleh r3 dan kemudian diperbaiki). N-22 dapat dipromosikan menjadi major bila owner menganggap "parity untuk setiap config import yang terekam" bersifat normatif; rekomendasi reviewer: minor + catat, perbaiki sebelum UI Explore atau jadikan REM-4.

---

## 5. Detail bukti probe

### 5.1 N-12 — desimal fixed-point (FIXED)

Import titik, nilai yang `String(Double)`-nya eksponen; export default:

```
N12 dot export:
v
0.00001
10000000000000000.0
100000000000000000.0
-0.00001
-10000000000000000.0
12345678901234568.0
0.000000000000000001
123.456
0.0
-0.0
PASS n12.dot.noExponent
PASS n12.dot.decimalPoint
PASS n12.dot.reimport.decimal
PASS n12.dot.rowsEqual
PASS n12.dot.valuesEqual
```

Locale `;` + decimal `,` + thousands `.`:

```
N12 comma export:
v
0,00001
10.000.000.000.000.000,0
-0,00002
12.345.678.901.234.568,0
0,000000000000000001
-100.000.000.000.000.000,0
PASS n12.comma.noExponent / decimalPoint / thousandsGrouping / negativeSmall
PASS n12.comma.reimport.decimal / rowsEqual / valuesEqual
```

Presisi & magnitudo ekstrem (export → re-import, perbandingan `Double`):

```
EXTRA extreme before (diringkas dari `Optional(...)`)=[1e+100, 1e-100, 1e+308, 1e-308, 1.7976931348623157e+308, 5e-324]
EXTRA extreme after  (diringkas dari `Optional(...)`)=[1e+100, 1e-100, 1e+308, 1e-308, 1.7976931348623157e+308, 5e-324]
PASS extra.extreme.noExponent / reimport / valuesEqual
```

input 17 digit `12345678901234567` (≈`1.2345678901234567e16`) → `Double` `1.2345678901234568e16` → export `12345678901234568.0` → re-import `Double` identik; nilai negatif `-0.00001`/`-1e17` juga identik. Ini menutup N-12 **dan** M-04 untuk kelas nilai yang sebelumnya `.decimal → .string`.

### 5.2 N-13 — source hilang vs berubah (FIXED)

```
PASS n13.missing.error            # sourceMissingOnReload
PASS n13.missing.metadata         # isResident=false, status=stale
PASS n13.changed.error            # sourceChangedOnReload (size berubah)
N13 touch-only reload=rejected sourceChangedOnReload
```

Batas fingerprint: touch-only (konten sama, mtime berubah) **ditolak** (false positive) — konsekuensi DEC-BRIEF-12. Probe "size sama + mtime dikembalikan" bersifat timing-sensitive: pada satu run diterima (`rows=[[1],[9]]`), pada run konsolidasi ditolak; jadi false negative tidak dapat direproduksi deterministik. Ini residual kapabilitas, bukan regresi.

### 5.3 N-14 — invalid-empty display (FIXED)

```
PASS n14.invalid.cell      # invalid(original: "")
PASS n14.invalid.display   # "<invalid>"
PASS n14.invalid.rows      # "<invalid>" ≠ "" (null/empty)
PASS n14.null.rows / n14.empty.rows
PASS n14.nullDiffersInvalid
```

Catatan residual: nilai string literal `"<invalid>"` juga tampil `"<invalid>"` di `rows` (kolaps dengan invalid-empty). `cells` tetap membedakan; ini edge sentinel, bukan pelanggaran §3.5 untuk trio null/empty/invalid. Lihat §8.

### 5.4 N-17 — validasi separator (FIXED)

```
PASS n17.sameSeparators.error / noFile
PASS n17.decimalEqualsDelimiter.error / noFile
PASS n17.thousandsEqualsDelimiter.error / noFile
PASS n17.explicitDecimalOverInheritedThousands.error / noFile
PASS n17.valid.export / roundTrip
PASS n17.noTempFiles
```

Keempat kombinasi menghasilkan `EngineError.invalidOperation`, tidak membuat file output, dan tidak meninggalkan temp file; ekspor valid tetap round-trip.

### 5.5 N-18 — delimiter warisan (FIXED)

```
N18 inherited export:
id;name
1;"a;b"
PASS n18.inherit.delimiter / quote / roundTrip

N18 explicit export:
id|name
1|a;b
PASS n18.explicit.wins / roundTrip / explicitComma.roundTrip
```

TSV juga lulus: export `"id\tname\n1\t\"a\tb\"\n"` → re-import rows sama. Header yang mengandung delimiter ikut ter-quote (`id;"a;b"`), dan delimiter eksplisit sama dengan delimiter import juga bekerja.

### 5.6 B-01..B-04, M-01/M-02/M-08, N-01..N-11

Lihat tabel §2 (ringkasan output probe; detail mentah pada log probe reviewer). Poin tambahan:

- B-03 cancellation deterministik dengan `withUnsafeCurrentTask { $0?.cancel() }`; kedua jalur mengembalikan `CancellationError` dan **tidak ada** perubahan state.
- M-01 juga memeriksa jalur `schemaOverride` (bukan hanya import override).
- N-03 integer grouping dan locale export kini tidak lagi ter-quote karena delimiter warisan `;`; re-import tetap benar.

### 5.7 Regresi/edge positif lain (REM-3)

```
PASS regress.defaultDelimiterNil        # CSVExportSettings().delimiter == nil
PASS regress.explicitDelimiter          # eksplisit ";" tetap ";"
PASS regress.storeDatasetFallback       # dataset tanpa source → delimiter ","
PASS regress.badDelimiter.empty/multi/newline
PASS regress.sourceSafety               # export ke source ditolak
PASS regress.rowsCellsConsistency
PASS regress.zeroNegatives              # 0.0 / -1.5 / -1e-7 round-trip
PASS regress.inheritedThousandsCollision
```

Jadi perubahan `CSVExportSettings.delimiter` menjadi opsional **tidak** merusak default lama (dataset tanpa source tetap `,`), validasi delimiter lama tetap jalan, dan source safety tidak berubah.

---

## 6. Kualitas test & klaim

### 6.1 Suite dan test baru

- 196/196 hijau (0 failure/0 skip), 6 test `P2Remediation3Tests` benar-benar dieksekusi.
- Tidak ada `XCTSkip`/test dihapus. Satu assertion lama diubah: `P2Remediation2Tests.swift:225` `displayString == "" → "<invalid>"` — konsekuensi kontrak N-14, bukan pelemahan; perilaku baru diuji juga oleh test N-14.

### 6.2 Eksperimen "merah sebelum fix" (tree `258c815`)

`git archive 258c815` ke `/tmp/p2r4old`, test REM-3 disalin, metode N-13 dikeluarkan karena API `sourceMissingOnReload` belum ada:

```
Test Suite 'P2Remediation3Tests' failed
Executed 5 tests, with 16 failures (1 unexpected) in 0.370 seconds
- testConflictingExportSeparatorsAreRejected      FAIL (Expected invalidOperation; file dibuat)
- testExponentMagntitudeDecimalsRoundTrip         FAIL (masih "1e-05"/"1e+17"; reimport .string)
- testExponent...WithLocaleSeparators             FAIL (masih eksponen; reimport .string)
- testExportInheritsImportDelimiterByDefault      FAIL (header "id,name"; reimport malformedRow)
- testInvalidEmptyCellDisplayIsSentinel           FAIL (display "" ≠ "<invalid>")
```

Kesimpulan: **5/6 merah perilaku**, **1/6 merah compile** (N-13). Tidak ada test yang hijau di commit lama — berbeda dengan kasus N-15 (3 test sudah hijau). Substansi regresi kuat; yang perlu dikoreksi hanya narasi "6 regresi" (N-20).

### 6.3 Koreksi N-15

`STATE.md:36` dan `TASKS.md:42` sudah menulis klasifikasi REM-2 yang benar ("8 regresi perilaku + 3 kontrak/ratifikasi + 1 compile-red; N-15"). Ini memenuhi temuan r3 N-15.

### 6.4 Celah cakupan test yang tersisa

| Test / area | Celah |
|---|---|
| `testMissingSourceIsReportedSeparately` (N-13) | Hanya file hilang; jalur "changed" diuji test REM-2 (`testReloadRejectsChangedSourceFile`, size berubah) — cukup, tetapi bukan satu test terpadu |
| `testConflictingExportSeparatorsAreRejected` (N-17) | Hanya `decimal == thousands`; `separator == delimiter` tidak di-assert (probe reviewer menutup) |
| `testExportInheritsImportDelimiterByDefault` (N-18) | Tidak menguji encoding/quote non-default (N-22) maupun separator numerik newline (N-21) |
| `testExponentMagntitudeDecimalsRoundTrip` (N-12) | Tidak menguji magnitudo ekstrem (`1e308`, `5e-324`) — probe reviewer menutup |
| `testCancelledSchemaOverrideLeavesDatasetUntouched` (N-11) | Tidak meng-assert `generation`/`status` (sudah dicatat r3; perilaku benar via probe) |
| `testImportProfileExportDoNotBlockMainActor` (lama) | Masih `ticks > 0`, tidak mengukur gap/blok |

---

## 7. Kepatuhan protokol, scope, dan ledger

| Aspek | Penilaian |
|---|---|
| §2 loop / verify | Commit per task `P2/TASK-*`; `scripts/verify.sh` gagal hanya karena sandbox manifest; fallback hijau 196/196. Angka konsisten (190 + 6). |
| §4 scope control | **Tidak ada scope creep**: `67b7164` hanya `Sources/DataEngine` (3 file) + `Tests/DataEngineTests` (1 file baru + 1 baris assertion); `655e56a` hanya docs. Tidak ada perubahan Domain/Persistence/UI. |
| §7 anti self-review | Review ini sesi/agent berbeda, read-only; reviewer tidak mengubah kode/test/ledger. |
| §8 DEC-BRIEF | **DEC-BRIEF-12/13/14 ada dan bertanda RATIFIKASI owner** (`decision-log.md:31,32,34`), termasuk lingkup REM-3 (`:34`). Deferral **M-06/M-07/M-09/M-10 tetap tercatat** di DEC-BRIEF-11 (`:29`); M-08 = DEC-BRIEF-9 (`:27`); M-05 = DEC-BRIEF-12. Gate scope = engine. |
| A4 (larangan menyetel test) | Tidak ada test dihapus/di-skip; satu assertion diubah karena kontrak N-14 dan dijelaskan di commit/STATE. |
| Kejujuran STATE/readiness | Positif: M-04/N-12..N-18, angka 196, dan "Gap" sudah dikoreksi. **Residual:** readiness:41 masih basi (N-19), narasi "6 regresi" (N-20), dan r1 minor `m-01..m-12` tidak pernah masuk Backlog STATE (hanya "minor sisanya backlog" di decision-log P2-REM-1). |
| Dokumentasi N-07 | Konvensi quoted=literal terdokumentasi di doc-comment + decision-log; perilaku diuji. |
| Benchmark | Tidak ada klaim 1M/RSS baru; deferral M-06 tetap. |
| Sumber tidak berubah | Import read-only; export source protection + symlink tetap; probe menegaskan penolakan. |

**Ratifikasi yang benar-benar ada:** DEC-BRIEF-8 (replay transform), 9 (pin = in-use), 10 (pisah statistik/label), 11 (gate engine + deferral M-06/M-07/M-09/M-10), 12 (fingerprint), 13 (quoted = literal), 14 (fixed-point decimals + lingkup REM-3), P2-REM-1/2/3 scope. **Tidak ada** deferral untuk N-12/N-13/N-14/N-17/N-18 — dan memang sudah diperbaiki.

---

## 8. Sisa risiko & deferral

**Diratifikasi (boleh tetap terbuka untuk gate engine ini):**

1. **M-06** benchmark 1M/release + angka RSS — DEC-BRIEF-11 → P6.
2. **M-07** persistensi settings ke `*.dataprep` — DEC-BRIEF-11 → P3.
3. **M-09** histogram numeric + confidence type suggestion (§4.3) — DEC-BRIEF-11.
4. **M-10** export preflight (estimasi row/col + warning unresolved errors) — DEC-BRIEF-11.
5. **M-08** kontrak "in use = pinned" — DEC-BRIEF-9.
6. **M-05/N-06** fingerprint size+mtime — DEC-BRIEF-12 (pilihan implementasi, bukan deferral).
7. Gate scope = **engine**; P2-DESIGN dan `[UI]` Explore di luar gate ini — DEC-BRIEF-11.

**Terbuka (minor, tidak menghalangi gate tetapi jangan dianggap tertutup):**

- **N-19** readiness:41 basi + batas fingerprint belum terdokumentasi.
- **N-20** narasi "6 regresi" = 5 perilaku + 1 compile-red.
- **N-21** separator numerik newline/quote diterima export → artefak tidak round-trip.
- **N-22** export default tidak mewarisi encoding/quoteCharacter → parity gagal untuk config non-default (latin1, quote `'`).
- **Fingerprint:** false positive touch-only (reload ditolak) dan false negative konten berubah dengan size+mtime sama (probe tidak deterministik; batas inheren).
- **M-10 terkait:** sel invalid (`invalid(original:"")`) diekspor sebagai null representation lalu re-import menjadi `null`; tidak ada warning. Ini konsisten dengan nilai frame (convertToNull) tetapi menghilangkan status invalid; termasuk kelas warning export M-10 yang didefer.
- **`<invalid>` sentinel** kolaps dengan nilai string literal `"<invalid>"` di `rows` (cells tetap membedakan).
- **Responsiveness guard** masih `ticks > 0` (caveat r1, bukan regresi).
- **N-11**: test cancellation tidak meng-assert `generation`/`status`.
- **r1 minor `m-01..m-12`** tidak terenumerasi di Backlog STATE (disposisi "minor sisanya backlog" diratifikasi di decision-log, tetapi traceability ledger lemah).
- **Preview query O(n log n)** per request; budget memakai estimasi, bukan RSS.
- **UI Explore belum ada**, sehingga `cells`/`rows` belum dikonsumsi UI; risiko interpretasi visual tetap.

---

## 9. Limitasi review & pertanyaan untuk owner

1. **Verifikasi resmi:** `./scripts/verify.sh` gagal hanya karena `sandbox-exec` ditolak harness review (kompilasi manifest), bukan kode. Apakah owner menerima `swift test --disable-sandbox` sebagai bukti setara? (Sama seperti r1–r3.)
2. **N-22 (encoding/quote):** apakah parity export→re-import untuk **setiap** config import yang terekam bersifat normatif? Jika ya, N-22 sebaiknya dipromosikan menjadi major dan diperbaiki (warisi `encoding`/`quoteCharacter`) sebelum gate ditutup; jika tidak, cukup minor + catat.
3. **N-21 (separator newline/quote):** apakah cukup divalidasi seperti import, atau didokumentasikan sebagai input terlarang?
4. **N-20:** apakah owner menerima klasifikasi "5 regresi perilaku + 1 compile-red" dan meminta koreksi narasi STATE/TASKS?
5. **N-19:** apakah baris readiness:41 dan batas fingerprint cukup dikoreksi di dokumen, atau perlu DEC-BRIEF?
6. **Gate close:** apakah minor N-19..N-22 harus ditutup sebelum gate dinyatakan lulus, atau cukup dicatat sebagai backlog dengan persetujuan owner?

---

## 10. Lampiran — perintah & output ringkas

```bash
# 0) keadaan tree
git status --short            # kosong (0 entri)
git log --oneline -6          # 655e56a 67b7164 258c815 40f1d4c c096494 aa45347

# 1) jalur resmi (gagal karena sandbox harness, bukan kode)
./scripts/verify.sh           # sandbox-exec: sandbox_apply: Operation not permitted; exit 1

# 2) fallback
swift build --disable-sandbox # Build complete! (5.36s)
swift test --disable-sandbox  # 196 tests, 0 failures, 21.950 s
swift test --disable-sandbox --filter 'P2Remediation3Tests|P2Remediation2Tests|P2RemediationTests'
                              # 29 tests, 0 failures
swift test --disable-sandbox --filter P2Remediation3Tests   # 6 tests, 0 failures

# 3) probe (package SPM /tmp/p2r4probe, path dependency; dihapus setelah review)
./.build/debug/P2R4Probe n12 | n13 | n14 | n17 | n18 | b01 | b02 | b03 | b04 |
                          m01 | m02 | m03 | m04 | m08 | n01 | n02 | n02b | n03 |
                          n07 | n08 | n09 | n10 | regress | extra | tsv | quote | enc
#  151 assertion PASS (24 subperintah); probe extra/quote/enc menemukan N-21/N-22

# 4) eksperimen test lama (tree 258c815 via git archive ke /tmp; dihapus)
swift test --disable-sandbox --filter P2Remediation3Tests
# 5 test (N-13 dikeluarkan karena API baru): 5 FAIL perilaku, 16 assertion failure
```

**Kebersihan:** tidak ada perubahan kode/test/STATE/TASKS/decision-log/readiness; `git status --short` sebelum review kosong; satu-satunya file baru adalah laporan ini. `/tmp/p2r4probe`, `/tmp/p2r4old`, dan seluruh direktori data probe dihapus setelah review.

---

## 11. Rekomendasi akhir

**PASS-WITH-CAVEATS.** Semua blocking/major r1–r3 tertutup atau diratifikasi; N-12/M-04 terbukti fixed termasuk kasus ekstrem; exit criteria P2 terpenuhi; suite 196/196 nyata. Gate dapat ditutup **untuk scope engine** dengan caveat minor N-19..N-22 dan residual di §8, asalkan owner (a) menerima N-19..N-22 sebagai minor/backlog atau memutuskan perbaikannya, (b) mengoreksi narasi "6 regresi" di ledger, dan (c) mencatat batas fingerprint. Jika owner menganggap parity encoding/quote (N-22) normatif untuk semua config terekam, verdict berubah menjadi **FAIL** sampai item itu ditutup/diratifikasi — reviewer tidak memutuskan sendiri.
