# P6 Pivot UI — Copy deck (English)

> **Card:** `TASK-P6-009` · **Status: FROZEN 2026-12-06** (owner visual sign-off; `FROZEN.md` §P6).
> Copy = **verbatim untuk card `[UI]` P6-010** setelah melewati **error presentation contract**
> §7.3 (prefix/angka/label). Semua kalimat perilaku dipetakan ke kontrak engine nyata:
> `Sources/Domain/PivotPlan.swift`, `Sources/Execution/PivotExecutor.swift`,
> `Sources/Execution/ExecutionModels.swift`, `docs/phase-6/p6-002-pivot.md` §2.
> Angka dalam `{…}` = data fixture desain; implementasi memakai nilai engine nyata.
> Tidak ada copy yang menjanjikan fitur yang tidak ada (multi-measure, sort manual, top-N).
>
> **Revisi r1 (2026-12-06):** memperbaiki temuan R1-B4 (prefix/angka/label fungsi),
> R1-B5 (`(empty)`), R1-B1 (Revert), R1-M2 (Run gagal), R1-M5 (satu banner),
> R1-M6 (state machine), R1-M8 (fixture Diagnostics), R1-m4 (info vs warning).

---

## 1. Entry point — Add Step (native Menu)

| Elemen | Copy |
|---|---|
| Menu group | `Clean` · `Reshape` · `Combine` · `Output` (FROZEN grouping) |
| Reshape items | `Aggregate` · `Unpivot` · **`Pivot`** |
| Pivot menu label | `Pivot` |
| Pivot menu SF Symbol (proposal) | `square.grid.3x3`; **jangan** fallback ke `tablecells` (dipakai Select/Remove) — bila simbol tidak tersedia, ajukan alternatif ke owner |
| Node title default | `Pivot` |
| Node card summary | `{rows} × {columns}` setelah preview/run; sebelum itu `Not previewed` |
| Node card status | vocabulary FROZEN saja: `idle` → `stale` (setelah Apply) → `ok` (setelah Run); **tidak ada** status `draft`/`preview`/`error` |
| Node card kind line | `Reshape · pivot` (inspector), `Pivot` (outline) |

Menu = native `Menu`/`Section` (FROZEN); tidak ada chrome menu kustom di desain ini.
Native menu otomatis keyboard-accessible; label item tidak diberi shortcut baru.

## 2. Inspector header & tabs

| Elemen | Copy |
|---|---|
| Header title | `Pivot` |
| Kind line | `Reshape · pivot · selected step` |
| Learn button (accessible name) | `Learn about Pivot` |
| Tab 1 | `Config` |
| Tab 2 | `Preview` |
| Tab 3 | `Diagnostics` |
| Tabs accessible name | `Inspector sections` |
| Collapse button | `Collapse inspector` / `Show inspector` |

## 3. Config — banner slot (satu banner, FROZEN)

| State | Copy |
|---|---|
| Draft bersih, belum pernah apply (node baru) | **Start here** — `Choose at least one row key, the pivot column, and one measure.` |
| Draft bersih, applied/current | **Ready** — `The configuration is applied. Run to produce the result.` |
| Draft kotor (berbeda dari saved) | **Unapplied changes** — `Preview them on the input, or Apply to update the flow. Nothing has run.` |
| Preview sukses, draft masih kotor | **Preview ready** — `{4} rows × {4} columns. Nothing has run. Apply commits the step; Run produces the result.` |
| Preview sukses, draft bersih/applied | **Applied — run to update.** — `The step and downstream nodes are stale. Nothing was executed.` |
| Preview basi (draft berubah setelah preview) | **Preview out of date** — `The configuration changed after the last preview. Preview changes again to see output columns.` |
| Preview berjalan | **Previewing…** — `The input is being scanned. Cancel to stop.` |
| Run selesai | **Run completed** — `{4} rows in {0.3 s}. This is the last completed result.` |
| Run gagal (limit keras ditemukan saat Run) | **Pivot can't run** — `{presented engine message}` |

Tidak boleh ada dua banner status sekaligus (R1-M5): banner "Unapplied" **atau** "Preview ready",
bukan keduanya. "Ready" hanya sah saat draft bersih dan tidak ada perubahan.

## 4. Config — sections

### 4.1 Concept card (FROZEN P5-004 pattern, collapsed)

| Elemen | Copy |
|---|---|
| Collapsed title | `What Pivot does · 40 sec` |
| What | `Pivot turns the distinct values of one column into new columns. Each output row is one key combination; each cell aggregates the matching rows.` |
| Why | `Use it when you need a matrix — for example, one row per region and one column per status.` |
| Before → after | `7,992 rows × 12 columns → 4 rows × 4 columns` |
| Caution | `The output columns depend on the data. Preview before Apply; a high-cardinality column can hit the 1,000-column limit.` |
| Learn more link | `Learn more about Pivot` |
| Dismiss | `Dismiss` |

Card tetap mengikuti kontrak P5-004 (in-flow, session dismiss, Learner Mode OFF default);
spike tidak mengubah perilaku learning.

### 4.2 Rows (keys)

| Elemen | Copy |
|---|---|
| Section title | `Rows` |
| Help | `One output row per unique combination of these columns, in this order.` |
| Empty state | `No row key yet. Choose at least one column.` |
| Add control | `+ Add column` |
| Chip accessible name | `Row key {name}, position {n} of {m}` |
| Move up / down | Tombol per chip `Move {name} up` / `Move {name} down` (target ≥24×24) + `⌘↑` / `⌘↓` saat chip fokus (pola P5 Group by, bukan Step actions menu) |
| Reorder hint | `⌘↑ / ⌘↓ to reorder.` |
| Remove accessible name | `Remove row key {name}` (target ≥24×24) |
| Duplicate prevention | Add menolak duplikat: `{name} is already a row key.`; planner tetap menolak `Key column '{name}' is listed more than once.` |
| Empty-name error | `Column names must not be empty.` |
| No-key error | `Choose at least one column to keep as a row key.` |
| NULL note (help) | `A NULL key forms its own row; an empty string "" is a value.` |

### 4.3 Columns from (pivot column)

| Elemen | Copy |
|---|---|
| Section title | `Columns from` |
| Label | `Pivot column` |
| Placeholder | `Choose a column` |
| Help | `Each distinct value becomes one column, sorted by value for the column's type.` |
| Secondary help | `NULL values are skipped and counted in Diagnostics.` |
| Empty error | `Choose a column whose values become the new columns.` |
| Unknown column error | `Column not found: {name}` |
| Type suffix (field) | `· {type}` (e.g. `status · string`, `order_date · date`) |
| Accessibility name | `Pivot column, selected {name} {type}` |

Tidak ada picker "sort columns" di v1 (kontrak engine D2); urutan = engine.

### 4.4 Values (one measure)

| Elemen | Copy |
|---|---|
| Section title | `Values` |
| Function label | `Measure` |
| Function options (urutan FROZEN `AggregateFunction.allCases`) | `Count rows (count(*))` · `Count values` · `Count distinct` · `Sum` · `Average` · `Minimum` · `Maximum` |
| Value column label | `Value column` |
| Value placeholder | `Choose a column` |
| count(*) state | Picker **diganti teks statis** `All rows` (bukan select disabled); accessible name `Value column: all rows` |
| Help | `One measure per cell. Missing combinations are NULL, not 0.` |
| Invalid value for function | `Choose a value column for {ui function label}.` — engine raw: `Choose a value column for {engine function name}.` (lihat §7.3) |
| count(*) with value | `count(*) does not take a value column; every other aggregation needs one.` |
| Unsupported type (raw engine) | `{Sum} needs a number column; '{name}' is {type}.` / `{Min} cannot aggregate column '{name}' of type {type}.` (presented: `Minimum`/`Maximum`, §7.3) |

### 4.5 Output columns

| State | Copy |
|---|---|
| Not previewed | **Not previewed** — `Output columns depend on the data and appear after Preview changes.` |
| Not previewed, valid | `The pivot cannot know its columns until it scans the pivot column.` |
| Preview out of date | **Preview out of date** — `Preview changes again to list the current columns.` |
| Previewed, normal | Table headers `Name` / `Type`; note `{4} rows × {4} columns · sorted by value.` |
| Renamed | Row marker `renamed` + note `{1} value(s) already used a name; a numeric suffix was added.` |
| Empty-string pivot value | Header `(empty)` (engine D7); on collision `(empty)_2`; accessible name `empty string value column{, renamed}` |
| Wide warning | Banner: `{presented engine message}` + note `Warnings start above {50} columns or {10,000,000} cells.` |
| Hard error | Banner: `{presented engine message}` + note `Errors start above {1,000} columns or {100,000,000} cells.` |
| Empty input | `Input has no rows; the pivot produced no rows.` + schema key-only |
| Accessibility table name | `Pivot output columns, {n} items` |
| Accessibility row | `{name}, {type}{, renamed}` |

Guardrail disclosure (always, caption):
`A pivot warns above 50 columns or 10,000,000 cells and fails above 1,000 columns or 100,000,000 cells.`

### 4.6 NULL disclosure (details)

Summary: `How Pivot handles NULLs`

- `A NULL value in the pivot column is skipped; the rows are counted in Diagnostics.`
- `A NULL row key forms its own output row; an empty string "" is a normal value.`
- `A cell with no matching rows is NULL — never 0 and never "".`
- `sum, average, min and max ignore NULL; count(*) counts rows, count(column) counts non-NULL values.`
- `If every pivot value is NULL, the step fails with "there is nothing to pivot".`

## 5. Footer

| Tombol | Copy | State |
|---|---|---|
| Revert | `Revert` | **enabled saat draft kotor**, disabled saat draft bersih (FROZEN ST-23/24) |
| Preview | `Preview changes` | disabled saat draft invalid/running |
| Apply | `Apply` | disabled saat draft invalid atau preview error; enabled saat valid |
| Run (toolbar) | `Run` | disabled saat draft kotor; enabled saat applied + stale |

Hint di atas footer saat belum preview dan draft valid:
`Preview to reveal output columns before applying.` (caption, bukan banner)

## 6. Preview tab

| Elemen | Copy |
|---|---|
| KPI | `{7,992} × {12}` → `{4} × {4}` (multi-key: `{12} × {5}`) |
| Banner preview | **Preview only — nothing has run.** — `Apply commits the configuration; Run produces the result.` |
| Banner run | **Run completed** — `{4} rows in {0.3 s}. This is the last completed result.` |
| Banner run gagal | **Pivot can't run** — `{presented engine message}`; node `failed`, Diagnostics `operation.invalidConfiguration` |
| Table region name | `Pivot result` |
| NULL cell | `⊘ NULL` (accessible `NULL`) |
| Empty string cell | `""` (accessible `empty string`) |
| Zero cell | `0` (bukan NULL) |
| Footnote | `Cells with no matching rows are NULL. Column order is sorted by pivot value.` |
| Row-key column header | nama kolom asli |
| Derived header | nama final engine (termasuk `(empty)`, `_2` bila tabrakan) |
| Multi-key | KPI + header memakai semua row key; matriks dapat scroll horizontal dengan kolom key pertama sticky |

Tidak ada tombol export baru; Export FROZEN tetap di toolbar.

## 7. Errors & warnings

### 7.1 Hard errors (banner merah; Apply disabled saat preview)

| Sumber | Raw engine message | Ditampilkan (setelah §7.3) |
|---|---|---|
| `tooManyColumns` (dibungkus `ExecutionError.invalidConfiguration`) | `Invalid operation configuration: The pivot column has 7992 distinct values; at most 1000 columns are supported. Filter the pivot column or aggregate first.` | `The pivot column has 7,992 distinct values; at most 1,000 columns are supported. Filter the pivot column or aggregate first.` |
| `tooManyCells` | `Invalid operation configuration: The pivot would produce R rows × C columns; at most 100000000 cells are supported. Filter the data or choose a lower-cardinality pivot column.` | grouped `R`/`C`/`100,000,000` |
| `noPivotValues` | `Invalid operation configuration: Every row has a NULL value in the pivot column 'status'; there is nothing to pivot (7992 row(s) affected).` | grouped `7,992` |
| `noKeyColumns` | `Choose at least one column to keep as a row key.` | sama |
| `columnNotFound` | `Column not found: {name}` | sama |
| `unsupportedType` | `Invalid operation configuration: Min cannot aggregate column 'flag' of type boolean.` | `Minimum cannot aggregate column 'flag' of type boolean.` |

**Diagnostics:** error limit/`noPivotValues` saat **Run** tampil sebagai
`operation.invalidConfiguration` (bukan `pivot.*`); saat **Preview** hanya banner (tidak masuk
Diagnostics). `pivot.*` hanya untuk warning/info nyata dari executor.

### 7.2 Warnings (banner kuning / Diagnostics; Apply tetap enabled)

| Code | Copy |
|---|---|
| `pivot.wideOutput` | `The pivot produces {4} row(s) × {58} column(s). Preview before applying.` |
| `pivot.renamedColumns` | `{1} pivot value(s) produced a column name that was already taken; a numeric suffix was added.` |
| `pivot.nullPivotValues` | `{2} row(s) have a NULL value in the pivot column; those rows are not included in the matrix.` |
| `pivot.nullKeys` | `{1} row(s) have a NULL key; NULL keys form their own row.` |

### 7.3 Info (bukan warning; Apply tetap enabled)

| Code | Copy |
|---|---|
| `pivot.emptyInput` | `Input has no rows; the pivot produced no rows.` |

### 7.4 Error presentation contract (presentation-only; engine tidak diubah)

UI menerima `ExecutionError.localizedDescription`. Sebelum menampilkan:

1. **Strip prefix** `Invalid operation configuration: ` (satu kali, hanya bila ada).
2. **Group digits** pada token bilangan bulat ≥ 1000 memakai grouping `,` deterministik
   (`7992`→`7,992`, `1000`→`1,000`, `100000000`→`100,000,000`). Token di dalam kutip nama kolom
   tidak diubah.
3. **Map nama fungsi** pada awal/akhir kalimat yang dikenal:
   `Min`→`Minimum`, `Max`→`Maximum`, `Choose a value column for min.`→
   `Choose a value column for Minimum.`, `… for max.`→`… for Maximum.`,
   `… for count distinct.`→`… for Count distinct.`, `… for count.`→`… for Count values.`,
   `… for count(*).`→`… for Count rows (count(*)).`
4. **Tidak** mengubah kata lain, urutan, tanda baca, atau angka di bawah 1000.

Contoh test (raw → displayed) yang wajib lulus di P6-010:

```
Invalid operation configuration: The pivot column has 7992 distinct values; at most 1000 columns are supported. Filter the pivot column or aggregate first.
→ The pivot column has 7,992 distinct values; at most 1,000 columns are supported. Filter the pivot column or aggregate first.

Invalid operation configuration: Every row has a NULL value in the pivot column 'status'; there is nothing to pivot (7992 row(s) affected).
→ Every row has a NULL value in the pivot column 'status'; there is nothing to pivot (7,992 row(s) affected).

Invalid operation configuration: Min cannot aggregate column 'flag' of type boolean.
→ Minimum cannot aggregate column 'flag' of type boolean.
```

Bila presenter tidak diimplementasikan, P6-010 **wajib** menampilkan raw string apa adanya
(termasuk prefix/angka mentah); jangan mengklaim copy ini verbatim.

## 8. Announcements (VoiceOver / live region)

| Trigger | Announcement |
|---|---|
| Pivot ditambahkan | `Pivot added. Configure rows, columns from, and values.` |
| Pilih pivot column | `Pivot column {name}, {type}.` |
| Preview mulai | `Previewing pivot on {7,992} rows.` |
| Preview sukses | `Preview ready. {4} rows, {4} columns.` |
| Preview warning | `Preview ready with warnings. {1} warning.` |
| Preview gagal | `Pivot preview failed. {presented message}` |
| Preview basi | `Preview out of date. Preview changes again.` |
| Apply | `Pivot applied. The step and downstream are stale.` |
| Revert | `Draft reverted to the applied configuration.` |
| Run selesai | `Pivot run completed. {4} rows, {4} columns.` |
| Run gagal | `Pivot run failed. {presented message}` |
| Output table difokuskan | `Pivot result, {4} rows, {4} columns.` |
| Rename/kolom berubah | `{1} output column renamed to avoid a duplicate.` |

## 9. P6-005 — `distinct` sampled (Explore FROZEN, copy-only)

Canonical copy juga ada di `explore-distinct-addendum.md` §2.

| Konteks | Copy |
|---|---|
| Column meta, sampled | `distinct ≥ {3,412}` (tanpa `· sampled`; baris sudah punya `(sample)`) |
| Column meta, full | `distinct {3,412}` (tidak berubah) |
| Detail key, sampled | `Distinct ≥ {5} · sampled` |
| Tooltip/help sampled | `Lower bound from a sample of {10,000} of {248,310} rows.` (tooltip/`help` saja, bukan baris baru) |
| Accessible value sampled | `Distinct at least {5}, sampled from {10,000} of {248,310} rows.` |
| Detail hint | **tidak ada baris baru**; gunakan tooltip/help yang sama |

Aturan: `≥` **hanya** saat basis sampled; jangan pernah pada full profile; jangan
mengubah label `~ sampled`/angka min/max; angka tetap mono 12. Tambahan karakter `≥ `
pada meta diuji tidak memotong `lineLimit(1)` di 320 px; bila terpotong, tooltip tetap
satu-satunya jalan (tanpa wrap).

## 10. Microcopy rules

1. Sentence case untuk label; istilah engine (`count(*)`, `NULL`, `Pivot`) dipertahankan.
2. Angka: ribuan dengan koma (`7,992`), desimal titik (`184,320.50`), mono 12; error engine
   melewati §7.4 sebelum ditampilkan.
3. Jangan menyebut "exact" untuk statistik sampled.
4. Jangan menjanjikan "sorted by value" untuk tipe campuran — kolom selalu satu tipe.
5. Error selalu menyebut akibat + langkah berikut (mis. "Filter the pivot column…").
6. "columns from" tetap lowercase `from` (bukan `From`) sesuai P5 sentence case.
7. Status node tidak pernah dikarang: hanya `idle`/`stale`/`ok`/`failed` dari
   `NodeExecutionStatus` (FROZEN).
