# DEC-BRIEF-26 — Expression language / calculated fields (RATIFIED)

> **Status: RATIFIED oleh owner 2026-12-06 — semua rekomendasi (Opsi A) untuk D1–D10.**
> Ratifikasi membuka `TASK-P6-011` (BUILD). Implementasi: parser/AST/type checker
> murni di Domain, evaluator row-wise di Execution, `Operation.calculatedField` +
> `NodeKind.calculatedField`, **schema v8** + migrasi v7→v8 backup. Tanpa UI.
>
> **Acuan Spek:** Release 1.x — *"Calculated fields with a deliberately small,
> documented expression language"*; **out of scope eksplisit:** *unbounded
> expression language*, *full scripting runtime*, *arbitrary SQL editor*.
> Prinsip engine yang sudah berlaku: deterministik, NULL eksplisit, error tidak
> pernah silent, schema persisted + migrasi backup.

---

## 0. Ringkasan keputusan

| # | Pertanyaan | Rekomendasi |
|---|---|---|
| D1 | Bentuk operasi | `Operation.calculatedField(name:expression:)`, **satu kolom baru per node** |
| D2 | Sintaks | Aritmetika + perbandingan + logika + `&` (concat) + `IF/COALESCE/ROUND/ABS/LOWER/UPPER/TRIM/LENGTH`; **tanpa** SQL/agregasi/subquery |
| D3 | Referensi kolom | **Selalu `[Nama Kolom]`** (kurung siku; tanpa identifier polos) |
| D4 | Literal | integer, decimal (`1.25`), string `'...'` (`''` escape), `TRUE/FALSE`, `NULL` |
| D5 | Tipe | Inferensi statis dari tipe kolom + literal; hasil boleh `integer/decimal/string/boolean/date` |
| D6 | NULL | **Propagasi ketat**: operand NULL → hasil NULL; `IS NULL` / `IS NOT NULL` untuk menguji |
| D7 | Error runtime | Parse/tipe/kolom = **error keras**; kegagalan per baris (÷0, overflow) = **NULL + warning ber-count** |
| D8 | Nama kolom hasil | Wajib unik; tabrakan = **error** (bukan suffix diam-diam) |
| D9 | Persistensi | **schema v8** + migrasi v7→v8 + backup; ekspresi disimpan sebagai teks |
| D10 | Batas | Ekspresi ≤ 4.096 char, kedalaman ≤ 64; **1 kolom/node**; tanpa `NOW/RAND` |

---

## D1 — Bentuk operasi

**Opsi**
- **A (rekomendasi).** Node baru `Operation.calculatedField(name:expression:)` +
  `NodeKind.calculatedField`; satu kolom baru per node, input tetap.
  Komposabel (dua node = dua kolom), undo/redo/persistensi memakai jalur yang
  sudah ada, dan kontraknya kecil.
- **B.** Satu node berisi daftar kolom (`[(name, expression)]`). Lebih sedikit
  node, tetapi menambah UI draft/validasi/undo per-item dan blending nama.
- **C.** Ekspresi ditempel di operasi lain (mis. filter dengan ekspresi).
  Memperbesar scope semua operasi; tolak untuk v1.

**Rekomendasi A.** Reasoning: satu operasi = satu kontrak deterministik; rantai
node sudah didukung; kartu engine lebih kecil dan bisa dirilis tanpa menunggu
desain multi-kolom.

## D2 — Sintaks: subset kecil yang didokumentasikan

**Opsi**
- **A (rekomendasi).** Aritmetika (`+ - * /`), perbandingan (`= <> < <= > >=`),
  logika (`AND OR NOT`), concat `&`, `IS [NOT] NULL`, dan delapan fungsi:
  `IF(cond,a,b)`, `COALESCE(a,...)`, `ROUND(x,digits)`, `ABS(x)`, `LOWER(s)`,
  `UPPER(s)`, `TRIM(s)`, `LENGTH(s)`.
- **B.** A + fungsi tanggal/string lanjutan (`DATE`, `SUBSTR`, `REPLACE`, …).
  Setiap fungsi menambah aturan tipe/NULL/locale; tunda sampai ada kebutuhan nyata.
- **C.** SQL-like lengkap. Bertentangan langsung dengan batas Spek.

**Rekomendasi A.** Reasoning: cukup untuk kasus nyata (harga×qty, status→label,
concat, pembagian aman, pembulatan), tetap bisa diuji tuntas, dan tidak menjadi
"scripting runtime".

## D3 — Referensi kolom: selalu `[Nama Kolom]`

**Opsi**
- **A (rekomendasi).** Hanya `[nama]`; nama apa pun boleh (spasi, titik, `+`,
  case dipertahankan), tidak ada ambiguitas dengan fungsi/keyword. `]` di dalam
  nama tidak didukung (nama seperti itu jarang; validasi menolak dengan pesan).
- **B.** Identifier polos + fallback `[nama]`. Lebih ringkas untuk kolom seperti
  `amount`, tetapi ambigu (`and`, `IF`), dan kolom dengan spasi jadi kasus khusus.
- **C.** Tanpa kurung, escape dengan backtick/quote. Menambah aturan escaping.

**Rekomendasi A.** Satu bentuk = satu aturan; UI nanti bisa menyisipkan `[kolom]`
otomatis saat pengguna memilih kolom.

## D4 — Literal

`123`, `1.25` (tanpa pemisah ribuan/eksponen di v1), `'teks'` dengan `''` untuk
kutip tunggal, `TRUE`/`FALSE`, `NULL`; keyword tidak case-sensitive.

**Opsi alternatif:** double-quote string (ambigu dengan identifier di banyak
bahasa) atau kutip ganda+kurung. **Rekomendasi:** kutip tunggal saja.

## D5 — Tipe & inferensi

| Ekspresi | Aturan |
|---|---|
| `[kolom]` | tipe kolom asli (nullable) |
| `+ - *` | numerik saja; int⊕int → integer dengan **overflow = error** (bukan wrap); ada decimal → decimal |
| `/` | selalu **decimal**; pembagi 0 → NULL + warning (baris itu) |
| `&` | string ⊕ string → string; operand non-string = error tipe statis |
| perbandingan | tipe sama (atau int/decimal campuran) → boolean; date hanya dengan date |
| `AND/OR/NOT` | boolean saja |
| `IF` | cabang harus satu tipe (int/decimal boleh menyatu) |
| `COALESCE` | semua argumen satu tipe |
| `ROUND/ABS` | numerik |
| `LOWER/UPPER/TRIM/LENGTH` | string (`LENGTH` → integer) |
| `IS NULL` | boolean |

**Tanpa** coercions implisit string↔number (mis. `'5' + 1` = error tipe), dan
**tanpa** aritmetika tanggal di v1 (hanya perbandingan + `IS NULL`). Tipe hasil
disimpan di schema kolom baru; nullability selalu `true`.

## D6 — NULL

**Opsi**
- **A (rekomendasi).** Propagasi ketat: operand NULL → hasil NULL; `IF(NULL,…)`
  → NULL; `AND/OR` dengan NULL → NULL. `IS NULL`/`IS NOT NULL` dan `COALESCE`
  adalah satu-satunya cara menguji/mengganti NULL.
- **B.** Three-valued logic SQL (NULL AND FALSE = FALSE, dst.). Lebih "benar" di
  SQL, tetapi menambah tabel kebenaran yang harus dipelajari pengguna dan diuji.
- **C.** NULL sebagai false/0. Menyesatkan; tolak.

**Rekomendasi A.** Reasoning: paling mudah dijelaskan ("NULL merambat; gunakan
COALESCE"), deterministik, dan konsisten dengan perilaku import
(`convertToNull`). `IF([x] IS NULL, 0, [x])` adalah idiom yang sah.

## D7 — Error: keras vs per-baris

| Kegagalan | Perilaku |
|---|---|
| Sintaks salah | **error keras** + posisi karakter ("Expected ')', found end of expression at 12") |
| Kolom tidak ada / duplikat `[...]` tidak valid | **error keras** sebelum run |
| Tipe tidak cocok (statis) | **error keras** (mis. `[name] + 1`) |
| Nama kolom hasil kosong/tabrakan | **error keras** |
| ÷0, overflow int, konversi tak terduga per baris | **NULL untuk baris itu** + satu warning `calculatedField.evaluationFailures` dengan count + contoh |

**Opsi alternatif:** semua kegagalan per baris → NULL (termasuk tipe statis).
**Tolak:** kesalahan tipe statis harus ketahuan sebelum Apply, bukan setelah
ribuan baris menjadi NULL.

## D8 — Nama kolom hasil

Wajib tidak kosong (setelah trim), tidak sama (case-sensitive) dengan kolom input
mana pun. **Tabrakan = error** dengan saran nama lain, bukan suffix `_2` otomatis:
pengguna secara eksplisit mengetik nama baru, jadi menamainya ulang diam-diam
lebih membingungkan daripada di operasi turunan (Aggregate/Unpivot) yang namanya
dihitung engine.

## D9 — Persistensi

`Operation.calculatedField` + `NodeKind.calculatedField` adalah kosakata
persisted → **schema v8**; migrasi v7→v8 menulis ulang manifest + backup
`.pre-migration-v7-*` (pola yang sama dengan v3–v7). Ekspresi disimpan sebagai
**teks asli** (bukan AST), sehingga ekspresi yang ditulis versi lama tetap bisa
ditampilkan dan divalidasi ulang; build lama menolak v8 via gerbang versi.

## D10 — Batas & determinisme

- Panjang ekspresi ≤ **4.096** karakter; kedalaman sarang ≤ **64**; satu kolom
  baru per node (konstanta kebijakan, bisa dipertajam nanti).
- **Purity:** tidak ada `NOW()`, `RAND()`, akses file/jaringan, subquery,
  agregasi, atau state antar-baris. Input sama → output sama; cache signature =
  hash `Operation` (nama + ekspresi) + fingerprint upstream.
- Evaluasi **row-wise** atas tabel input; jumlah baris tidak berubah.

## 2. Grammar (v1)

```
expression     := orExpr
orExpr         := andExpr (OR andExpr)*
andExpr        := notExpr (AND notExpr)*
notExpr        := NOT notExpr | comparison
comparison     := additive (( '=' | '<>' | '<' | '<=' | '>' | '>=' ) additive)?
                | additive IS [NOT] NULL
additive       := multiplicative (( '+' | '-' | '&' ) multiplicative)*
multiplicative := unary (( '*' | '/' ) unary)*
unary          := '-' unary | primary
primary        := INTEGER | DECIMAL | STRING | TRUE | FALSE | NULL
                | '[' columnName ']' | function '(' [expression (',' expression)*] ')'
                | '(' expression ')'
```

Contoh yang harus didukung (dan menjadi test orakel):

```
[price] * [qty]
IF([status] = 'paid', [amount], 0)
LOWER([name]) & ' <' & [email] & '>'
COALESCE([discount], 0)
ROUND([amount] / 3, 2)
[deleted_at] IS NULL
NOT ([flag] AND [qty] > 0)
```

## 3. Peta implementasi (sudah dieksekusi sebagai TASK-P6-011, 2026-12-06)

| File | Isi |
|---|---|
| `Sources/Domain/CalculatedField.swift` | **baru** — error, `Operation`-level validation, nama/tipe |
| `Sources/Domain/Expression/` | **baru** — tokenizer, parser, AST, type checker (murni, tanpa DataFrame) |
| `Sources/Execution/CalculatedFieldExecutor.swift` | **baru** — evaluator atas `TypedValue`, warning per-baris, summary |
| `Sources/Execution/OperationExecutor.swift` | dispatch |
| `Sources/WorkspaceUI/*`, `Sources/Learning/*` | compile-surface saja (Add Step belum ditawarkan; UI = addendum desain) |
| `Sources/Persistence/ProjectModels.swift` | **schema v8** + komentar |
| Tests | parser (~20), type checker (~10), executor (~12), schema v8 (~4) |

## 4. Draft jawaban DEC-BRIEF (untuk decision-log)

```
DEC-BRIEF-26: expression language / calculated fields (Release 1.x)
  Konteks: Spek meminta "deliberately small, documented expression language";
           out of scope: unbounded language, scripting runtime, SQL editor.
  Keputusan owner:
    D1 satu kolom baru per node (A) ;
    D2 subset: aritmetika + perbandingan + logika + '&' + 8 fungsi (A) ;
    D3 kolom selalu [Nama] (A) ;
    D4 literal int/decimal/'string'/TRUE/FALSE/NULL (A) ;
    D5 inferensi statis, tanpa coercion implisit, tanpa aritmetika tanggal (A) ;
    D6 propagasi NULL ketat + IS NULL/COALESCE (A) ;
    D7 error statis keras, kegagalan per baris = NULL + warning count (A) ;
    D8 nama hasil wajib unik, tabrakan = error (A) ;
    D9 schema v8 + backup (A) ;
    D10 batas 4.096 char / depth 64 / purity (A).
  Acuan Spek: Release 1.x (calculated fields), §4.4 (determinisme),
              §6.4 (tipe/NULL), §8.1 (schema + backup).
  Status: DIRATIFIKASI owner 2026-12-06 (semua Opsi A) — diimplementasikan
          sebagai TASK-P6-011 (lihat docs/phase-6/p6-011-calculated-fields.md).
```

## 5. Pertanyaan yang perlu dijawab owner (default = rekomendasi) — DIJAWAB 2026-12-06: semua A

1. **D1**: satu kolom baru per node? (A) — atau node multi-kolom (B).
2. **D2**: subset + 8 fungsi itu cukup? (A) — atau tambah fungsi tanggal/string (B).
3. **D3**: wajib `[Nama Kolom]`? (A) — atau identifier polos (B).
4. **D4**: literal `'string'` kutip tunggal + `''` escape? (A).
5. **D5**: tanpa coercion implisit dan tanpa aritmetika tanggal di v1? (A).
6. **D6**: propagasi NULL ketat (bukan three-valued logic)? (A).
7. **D7**: error statis keras; ÷0/overflow → NULL + warning ber-count? (A).
8. **D8**: nama hasil tabrakan = error (bukan `_2`)? (A).
9. **D9**: schema v8 + migrasi + backup? (A).
10. **D10**: batas 4.096 char / depth 64 / purity? (A).

## 6. Yang secara eksplisit TIDAK dibangun

SQL editor, scripting runtime, agregasi/subquery di dalam ekspresi, akses
file/jaringan, `NOW()`/`RAND()`, fungsi yang ditulis pengguna, tipe arbitrer,
dan UI/inspector (addendum desain terpisah). Ini menjaga Spek "deliberately
small" dan menghindari permukaan keamanan interpreter.
