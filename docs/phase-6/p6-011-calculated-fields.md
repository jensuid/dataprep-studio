# TASK-P6-011 — Calculated fields (expression language, engine)

> **Status: DONE (2026-12-06).** DEC-BRIEF-26 **DIRATIFIKASI owner 2026-12-06**
> (semua rekomendasi, Opsi A D1–D10) lalu diimplementasikan. Engine + persistensi
> + tes; **tanpa UI** (Add Step belum menawarkan, inspector belum ada).
> `scripts/verify.sh` hijau **654/654** (baseline 573 + 81 tes baru).

Acuan: `DataPrep_Studio_Improved_Software_Specification_v2.md` Release 1.x
(calculated fields, "deliberately small, documented expression language"),
§4.4 (determinisme), §6.4 (tipe/NULL), §8.1 (schema + backup).
Kontrak: `docs/phase-6/dec-brief-26-expression-language.md` +
`docs/plan/decision-log.md` (DEC-BRIEF-26).

---

## 1. Yang dibangun

| Area | File | Isi |
|---|---|---|
| Domain — kontrak | `Sources/Domain/CalculatedField.swift` (**baru**) | `CalculatedFieldError` (pesan user-facing), `CalculatedFieldPlan` (name/expression/AST/tipe/typed-subexpression map), validasi nama (trim, unik, case-sensitive) + limit 4.096 char, output schema = input + 1 kolom nullable |
| Domain — bahasa | `Sources/Domain/Expression/ExpressionAST.swift` (**baru**) | AST (`Expression`, literal, 12 binary + 2 unary operator, 8 fungsi), `ExpressionLimits` (4.096 / 64 / 1 kolom), `ExpressionSyntaxError` (posisi 0-based), `ExpressionTypeError` |
| | `Sources/Domain/Expression/ExpressionTokenizer.swift` (**baru**) | Integer/decimal tanpa eksponen, `'string'` dengan `''`, `[Nama Kolom]` verbatim, keyword case-insensitive |
| | `Sources/Domain/Expression/ExpressionParser.swift` (**baru**) | Recursive descent sesuai grammar §2; precedence OR < AND < NOT < comparison < `+ - &` < `* /` < unary `-`; comparison tidak bisa dirantai; depth ≤ 64; semua error membawa posisi |
| | `Sources/Domain/Expression/ExpressionTypeChecker.swift` (**baru**) | Inferensi statis (integer/decimal/string/boolean/date/datetime), tanpa coercion string↔number, tanpa aritmetika tanggal, `/` selalu decimal, `AND/OR/NOT` boolean, unifikasi `IF`/`COALESCE` (int+decimal → decimal), arity check, `annotatedTypes` untuk normalisasi runtime |
| Domain — kosakata | `Sources/Domain/Models.swift` | `Operation.calculatedField(name:expression:)`, `NodeKind.calculatedField` (1 input) |
| Execution | `Sources/Execution/CalculatedFieldExecutor.swift` (**baru**) | Evaluasi row-wise, propagasi NULL ketat, `IS NULL`/`COALESCE`, ÷0/overflow/non-finite → NULL per baris + **satu** warning `calculatedField.evaluationFailures` (count + contoh + nomor baris 1-based); error statis dilempar sebelum satu baris pun dievaluasi |
| | `Sources/Execution/OperationExecutor.swift` | Dispatch + `OperationValidation` (kind, structural error) |
| Persistence | `Sources/Persistence/ProjectModels.swift` / `ProjectStore.swift` | **schema v8** + migrasi v7→v8 + backup sibling (jalur migrasi generik yang sudah ada); ekspresi disimpan sebagai **teks asli**, bukan AST |
| Compile surface | `WorkspaceUI` (`OperationDraft`, `OperationEditorView`, `WorkspaceModel`, `NodeStyle`), `Learning` (`ConceptCard`) | Project v8 yang berisi calculated-field node tetap bisa dibuka/dirender; **tidak** ada form editor, **tidak** ditawarkan di Add Step |
| Tes | `Tests/DomainTests/ExpressionParserTests.swift` (31), `ExpressionTypeCheckerTests.swift` (18), `CalculatedFieldPlanTests.swift` (10), `Tests/ExecutionTests/CalculatedFieldOperationTests.swift` (18), `Tests/PersistenceTests/SchemaV8Tests.swift` (4) | **81 tes baru**; total **654/654** |

Tidak ada dependency baru, tidak ada token/warna baru, tidak ada perubahan
`docs/design/` (UI = card desain terpisah).

---

## 2. Kontrak yang diuji (D1–D10)

| # | Keputusan | Bukti |
|---|---|---|
| D1 | Satu kolom baru per node, input tetap | `testPlanTrimsNameInfersTypeAndAppendsOneColumn`, `testIntegerMultiplicationAppendsColumnAndPropagatesNull` (row count & kolom input tidak berubah) |
| D2 | Aritmetika/perbandingan/logika/`&` + 8 fungsi, tanpa SQL/agregasi/subquery | `testAllEightFunctionsParse`, `testNestedFunctionCalls`; parser tidak mengenal SELECT/agregasi |
| D3 | Kolom **selalu** `[Nama]` | `testColumnReferenceKeepsArbitraryName` (spasi/titik/`+`), `testBareIdentifierNeedsBrackets`; `]` di nama = akhir referensi |
| D4 | Literal int/decimal/`'string'`/TRUE/FALSE/NULL, keyword case-insensitive | `testNumericLiterals`, `testStringLiteralEscapesSingleQuote`, `testKeywordsAreCaseInsensitive` |
| D5 | Inferensi statis, tanpa coercion implisit, tanpa aritmetika tanggal | `ExpressionTypeCheckerTests` (18 tes): `testArithmeticRejectsText`, `testComparisonRejectsMixedNonNumericTypes`, `testDivisionIsAlwaysDecimal` |
| D6 | Propagasi NULL ketat + `IS NULL`/`COALESCE` | `testStrictNullLogicDoesNotUseSQLThreeValuedLogic`, `testIsNullAndIsNotNullObserveNull`, `testComparisonPropagatesNull` |
| D7 | Error statis keras; ÷0/overflow per baris = NULL + warning ber-count | `testUnknownColumnThrowsColumnNotFound`, `testStaticTypeErrorThrowsBeforeEvaluatingRows`, `testNameCollisionThrowsBeforeEvaluatingRows`, `testDivisionIsDecimalAndZeroBecomesNullWithOneCountedWarning`, `testIntegerOverflowBecomesNullAndWarns`, `testWarningCountsEveryFailedRowWithOneExample` |
| D8 | Nama hasil unik, tabrakan = error | `testCaseSensitiveNameCollision`, `testNameCollisionThrowsBeforeEvaluatingRows` |
| D9 | Schema v8 + migrasi + backup, ekspresi = teks asli | `SchemaV8Tests`: round-trip (termasuk spasi/kutip), teks tidak valid tetap tersimpan & divalidasi saat dipakai, migrasi v7→v8 + 1 backup byte-identik, buka ulang tanpa migrasi kedua |
| D10 | 4.096 char / depth 64 / purity | `testExpressionLengthLimit`, `testExpressionAtDepthLimitParses`, `testExpressionBeyondDepthLimitIsRejected`; evaluator tanpa I/O/`NOW`/`RAND`/state antar-baris |

---

## 3. Keputusan implementasi di dalam delegasi (tidak mengubah D1–D10)

Ini penyelesaian detail yang tidak diputuskan eksplisit di DEC-BRIEF; dicatat
agar review tidak menganggapnya improvisasi senyap.

1. **`datetime` sebagai tipe hasil.** `[kolom_datetime]` menyalin tipe aslinya
   (`ColumnType.datetime`), karena D5 menyatakan `[kolom]` = tipe kolom asli.
   Perbandingan tetap **wajib tipe identik**, jadi `date` vs `datetime` = error.
2. **Perbandingan boolean.** `= <> < <= > >=` diizinkan untuk boolean dengan
   urutan `false < true`, konsisten dengan urutan kolom pivot (DEC-BRIEF-28 D2).
3. **`ROUND` selalu decimal**, digit wajib integer, pembulatan away-from-zero.
   Faktor non-finite/0 (mis. `ROUND(x, 1000)`) = kegagalan per baris → NULL.
4. **`LENGTH` = jumlah grapheme cluster** (`String.count`), bukan byte; `TRIM`
   memakai whitespace+newline seperti cleanup P3. Keduanya deterministik dan
   tidak bergantung locale.
5. **Perbandingan int↔decimal memakai `Double`** (sama seperti aggregate);
   integer murni dibandingkan sebagai `Int`. Presisi > 2^53 pada campuran
   mengikuti kontrak decimal yang sudah ada, bukan arbitrary precision.
6. **Normalisasi cabang numerik.** `IF`/`COALESCE` bertipe decimal dapat memilih
   literal integer saat runtime; nilai dinormalisasi ke decimal memakai peta tipe
   statis (`CalculatedFieldPlan.types`). Tanpa ini, integer akan masuk ke kolom
   decimal dan **diam-diam menjadi NULL** — melanggar "error tidak pernah
   silent".
7. **Kegagalan per baris bersifat terminal.** Kegagalan tidak diubah menjadi
   NULL lalu diperiksa `IS NULL`/`COALESCE`: kalau tidak, baris yang berhasil
   di-COALESCE tetap dihitung gagal (count tidak jujur). Konsekuensi: `([a]/0)
   IS NULL` menghasilkan NULL, bukan TRUE; didokumentasikan di komentar executor.
8. **Tanpa short-circuit SQL untuk `FALSE AND NULL`.** D6 memilih propagasi
   ketat, jadi hasilnya NULL (bukan FALSE); dievaluasi/ dipropagasikan sesuai
   urutan operand tanpa efek samping.
9. **Arity/ fungsi tidak dikenal** = error statis (`Unknown name 'SUM'…`),
   bukan fungsi yang diam-diam diabaikan.
10. **Nama kosong setelah trim / ekspresi kosong** = error sebelum parse.

---

## 4. A4 (perubahan assertion yang sudah ada — dicatat)

| File | Perubahan | Alasan |
|---|---|---|
| `Tests/PersistenceTests/SchemaV3/V4/V5/V6/V7Tests.swift`, `Tests/LearningTests/LearningBoundaryTests.swift`, `Tests/WorkspaceUITests/LearningSliceTests.swift`, `Tests/WorkspaceUITests/ReshapeSliceTests.swift` | pin `ProjectSchema.current` / `ProjectStore.schemaVersion` / hasil open **7 → 8** | schema v8 adalah kontrak baru; tes historis tetap menguji migrasi dari versinya masing-masing |
| `Tests/WorkspaceUITests/WorkspaceModelTests.swift`, `ReshapeSliceTests.swift` | Add Step = semua `NodeKind` **kecuali** `.input`, `.pivot`, `.calculatedField` | calculated field sengaja engine-only (sama seperti Pivot); UI menyusul lewat card desain |
| `Tests/DomainTests/TestMatrixP1Tests.swift` | `allOperations` + `.calculatedField` | round-trip Codable untuk kasus baru |

Tidak ada assertion yang dilemahkan: semua pin versi naik mengikuti bump, dan
pengecualian Add Step tetap ketat (setara dengan semua kind yang ditawarkan).

---

## 5. Bukti verifikasi

```
bash scripts/verify.sh
verify: swift build   → sukses
verify: swift test    → Executed 654 tests, with 0 failures (0 unexpected)
```

Rincian suite baru: parser **31**, type checker **18**, plan **10**, executor
**18**, schema v8 **4**. Tidak ada tes lama yang dihapus.

---

## 6. Di luar cakupan / residual (Backlog)

- **UI editing** calculated fields (form ekspresi, validasi live, pemilih kolom,
  Add Step, auto-insert `[kolom]`) — butuh addendum desain (`[UI]`, C1/C5).
  Sampai itu ada, node dari project v8 tampil netral dan inspector menampilkan
  copy "not available in this build".
- UI copy untuk warning `calculatedField.evaluationFailures` (Learning
  `QualityHint`) — saat ini memakai fallback generik; masuk card copy/learning
  bila UI dibuka.
- Fungsi tanggal/string lanjutan (`DATE`, `SUBSTR`, `REPLACE`, …) dan
  aritmetika tanggal — ditolak untuk v1 (D2/D5).
- Agregasi/subquery/SQL, `NOW()`/`RAND()`, fungsi pengguna, akses file/jaringan
  — non-goal eksplisit DEC-BRIEF-26 §6.
- Benchmark evaluasi 1M baris — tidak wajib untuk card ini; kandidat
  `DataEngineBench` bila ada keluhan performa.
