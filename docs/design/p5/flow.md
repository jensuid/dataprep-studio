# P5 — Flow, State Branches & Copy Deck

> **Card:** TASK-P5-DESIGN · Flow map untuk learning layer + Aggregate/Unpivot, cabang state,
> lifecycle concept card/hint, dan copy final (English, konsisten dengan spike Explore/Workspace).
> Status: DRAFT — menunggu review independen + owner visual sign-off.

---

## 1. Flow map

```
Workspace (FROZEN)
  │
  ├─ Add Step ▸ Aggregate ─────────────┐
  ├─ Add Step ▸ Unpivot ───────────────┤
  ├─ Flow Outline / canvas node ───────┤
  └─ Open v3 project (aggregate step) ─┘
                                       ▼
                         Inspector (node terpilih)
                         ┌──────────────────────────────┐
                         │ header: title · kind · Learn │
                         │ hint slot (jika ada warning) │
                         │ tabs Config/Preview/Diag     │
                         │ concept card (collapsed)     │
                         │ config form                  │
                         │ validation                   │
                         │ last run summary             │
                         │ footer Revert/Preview/Apply  │
                         └──────────────────────────────┘
                                       │
             ┌─────────────────────────┼──────────────────────────┐
             ▼                         ▼                          ▼
      Preview changes              Apply                       Learn
      (execute on input,     (commit → node + downstream      (buka card;
       tidak commit)          stale; tidak run)                Esc = tutup)
             │                         │
             ▼                         ▼
      Preview tab: before/after   Run (toolbar / ⌘R)
      + sample + warning          → running → succeeded |
                                    succeededWithWarnings |
                                    failed | cancelled
```

**Tidak ada flow baru di luar Workspace FROZEN.** P5 hanya menambah dua isi `Add Step` dan satu
lapisan penjelasan di dalam inspector.

---

## 2. Golden path (prototype 4 layar)

| Langkah | Layar | Yang terlihat | State |
|---|---|---|---|
| 1 | Aggregate — Configure | `orders.csv` 7,992 × 12; Aggregate dipilih; Group by `channel`, `status`; measures `count(*)`, `sum(total)`, `avg(total)`; output preview `count`/`sum_total`/`avg_total`; concept card collapsed; banner `Unapplied changes`; footer Preview/Apply aktif | draft dirty, valid |
| 2 | Aggregate — Preview | sebelum→sesudah `7,992 → 9 rows`, `12 → 5 columns`; sample 9 grup; label aggregate summary; tidak ada warning | preview selesai, bersih |
| 3 | Unpivot — Configure | Aggregate sudah applied (stale); Unpivot dipilih; `sum_total` + `avg_total` → `metric`/`value`; kept `channel`, `status`, `count`; output `9 → 18 rows`, `5 → 5 columns`; tipe value `decimal` (aman); concept card collapsed | draft dirty, valid |
| 4 | Unpivot — Result | sebelum→sesudah `9 → 18 rows`, `5 → 5 columns`; sample long table; `NULL` vs `""` dibedakan; `metric` name per baris; tidak ada warning | run sukses |

**Alasan memilih contoh ini (C4):** kedua operasi memakai fixture retail Phase 0 yang sama
(`orders.csv`), sehingga angka sebelum→sesudah nyata dan dapat dihitung ulang: 7.992 baris → 9 grup
→ 18 baris long. Contoh "monthly expenses" di Spek §7.3 memakai inspector yang sama; tidak digambar
karena akan menambah fixture kedua yang belum ada di Phase 0.

**Angka yang dipakai (dihitung dari fixture, bukan estimasi):**

| channel | status | count | sum_total | avg_total |
|---|---|---:|---:|---:|
| store | paid | 1.599 | 1.328.748,30 | 830,99 |
| partner | paid | 1.599 | 1.329.281,98 | 831,32 |
| web | refunded | 534 | 444.420,52 | 832,25 |
| store | pending | 533 | 444.035,86 | 833,09 |
| web | paid | 1.597 | 1.327.796,80 | 831,43 |
| partner | refunded | 533 | 442.447,31 | 830,11 |
| web | pending | 533 | 442.644,52 | 830,48 |
| store | refunded | 532 | 441.957,80 | 830,75 |
| partner | pending | 532 | 442.892,79 | 832,51 |

Total `count` = 7.992 (semua baris). Grup berurutan **first-appearance** (kontrak P5-001), bukan
sort/hash.

---

## 3. Cabang state (trigger → tampilan → aksi)

| # | Trigger | Tampilan | Aksi | State ID |
|---|---|---|---|---|
| B1 | Node aggregate/unpivot baru, belum ada konfigurasi | Config: Group by kosong (`Choose at least one column`); Measures kosong; footer Apply disabled; hint info "Start with a column to group by" | pilih kolom | ST-01 |
| B2 | Upstream belum terhubung | banner warning `This step needs an input`; form tetap bisa diisi, Apply disabled | connect | ST-02 |
| B3 | Preview diminta | footer `Preview changes` → spinner di tombol; body tetap; status bar `Running preview on input…` | cancel (Esc) | ST-03 |
| B4 | Preview selesai | tab Preview: before/after + sample + warning; `Preview only — nothing has run` | Apply / Revert | ST-04 |
| B5 | Apply | node + downstream `stale`; banner `Applied — run to update`; preview lama dipertahankan dengan label stale | Run | ST-05 |
| B6 | Run | node running/queued; toolbar Cancel; strip `Running 2 of 4 · Aggregate`; **draft editable, Apply/Preview disabled sampai run selesai/cancel** | Cancel | ST-06 |
| B7 | Sukses | node `succeeded`; counts baru; hint hilang bila tidak ada warning | — | ST-07 |
| B8 | Sukses dengan warning | node `succeededWithWarnings`; hint satu baris; Diagnostics berisi kode | Show details / Dismiss | ST-08 |
| B9 | Gagal | node `failed`; banner error + kode; downstream `blocked — upstream failed`; hasil lama dipertahankan | fix / Run | ST-32 |
| B10 | Dibatalkan | node `cancelled`; copy `Cancelled. Completed results were kept.` | Run | ST-11 |
| B11 | Config berubah setelah sukses | node `stale`; hint stale; preview lama + label | Run | ST-40 |
| B12 | Node disabled | kartu dim `disabled · bypass`; inspector read-only + `Enable`; output = input; counts tidak berubah | Enable | ST-16 |
| B13 | Input 0 baris | preview `0 rows in · 0 rows out`; info `aggregate.emptyInput`: no synthetic global row; Apply tetap boleh | Run/undo | ST-15 |
| B14 | Group kosong (semua kolom Group by hilang) | validation error `Group by needs at least one column`; Apply disabled | fix | ST-13 |
| B15 | Kolom Group by hilang dari input | error `Column "status" is not in the input schema.` + code; field ditandai; Apply disabled | pick another | ST-12 |
| B16 | NULL group key | warning `3 rows have a NULL key. They are kept as their own groups.`; tab Preview menandai baris NULL | Show details | ST-08 |
| B17 | Measure all-NULL | info per measure `Measure 'avg_total' is NULL for every group (no non-NULL value).` | — | ST-09 |
| B18 | Integer overflow | error `Sum overflowed the integer range.` code `aggregate.overflow`; node failed, no wraparound | fix type | ST-10 |
| B19 | Tipe measure tidak didukung (sum string/boolean min-max) | validation error `sum needs a numeric column; "status" is string.`; Apply disabled | pick numeric | ST-14 |
| B20 | Unpivot belum pilih kolom | `No columns selected`; Apply disabled; kepal `Select at least one column to turn into rows.` | pilih | ST-20 |
| B21 | Unpivot kolom hilang | error `Column "sum_total" is not in the input schema.`; selection ditandai; Apply disabled | fix | ST-28 |
| B22 | Unpivot tipe bentrok | warning `integer + decimal → value stored as string`; daftar kolom + tipe; Apply **enabled** (safe fallback) | Show details / change selection | ST-26 |
| B23 | Unpivot name/value collision | info `Output name "count" is taken; it will be saved as count_2.`; Apply tetap enabled (auto-suffix seperti aggregate) | terima/rename | ST-27 |
| B24 | Unpivot daftar kolom panjang (12+) | list scroll maks. 8 baris + search + `Select all`/`Clear`; ringkasan `2 of 12 selected` | scroll/search | ST-29 |
| B25 | Unpivot input 0 baris | `0 rows in · 0 rows out`; tidak ada baris sintetis | — | ST-30 |
| B26 | Hint dismissed | hint row hilang; header `Hints (1)`; badge warning tetap | reopen | ST-39 |
| B27 | Concept card dismissed | card hilang; tombol `Learn` tetap; `Show learning` di menu Learner | reopen | ST-36 |
| B28 | Learner Mode off | card + hint hilang; tombol Learn header tetap; Diagnostics utuh | toggle on | ST-37 |

---

## 4. Lifecycle concept card & quality hint

### 4.1 Concept card

```
Operation dipilih
   │
   ├─ Learner Mode ON ──► card collapsed (1 baris, "What Aggregate does · 40 sec")
   │                         │ klik/Enter
   │                         ▼
   │                      card expanded (what / why / before-after / caution / Learn more)
   │                         │ Dismiss atau Esc
   │                         ▼
   │                      hidden + "Learn" tetap di header
   │
   └─ Learner Mode OFF ─► card hidden; "Learn" tetap di header (buka card tanpa mengubah mode)
```

- **Tidak auto-expand** saat node dipilih (Q8): mencegah reflow tak terduga.
- **Tidak modal, tidak overlay, tidak focus-steal.** Expanded card berada di alur scroll Config.
- **Dismiss** menyembunyikan card untuk sesi; tombol `Learn` membuka lagi. `Esc` menutup card dan
  mengembalikan fokus ke tombol `Learn`.
- **Learn more** membuka sheet referensi (judul + teks panjang + contoh), `Esc` menutup, fokus
  kembali ke tombol asal. Isi berasal dari model konten P5-003; tidak ada network call.
- **Tidak pernah auto-apply** apa pun.

### 4.2 Quality hint

```
Node selesai dengan warning / stale
   │
   ▼
hint slot terisi (1 baris + evidence basis + Show details + Dismiss)
   │
   ├─ Dismiss ──► row hilang; header "Hints (1)" ; badge status tetap
   │                 │ klik "Hints (1)"
   │                 ▼
   │              hint tampil lagi (read-only)
   │
   └─ Warning BARU (kode berbeda / node lain) ──► hint baru muncul (maks 1 per node)
```

- Maksimal **satu** hint per node; hint lama diganti, bukan ditumpuk.
- Tidak ada timer; hint tidak pernah hilang sendiri (§3.8).
- Hint **tidak** memblokir Apply/Preview/Run; tidak memindahkan footer; `Show details` membuka tab
  Diagnostics (bukan dialog).
- Evidence basis selalu ditulis: `exact scan` / `sampled (2,000 rows)` / `heuristic` (§7.2).
- Dismiss hint tidak menghapus diagnostic; badge node dan tab Diagnostics tetap.

---

## 5. Copy deck (English — final untuk review)

### 5.1 Toolbar / Add Step

| Konteks | Copy |
|---|---|
| Add Step menu | `Aggregate — Summarise rows by group` · `Unpivot — Turn columns into rows` |
| Learner Mode toggle (on/off) | label `Learner Mode`; `aria-pressed`; tooltip `Show concept cards and quality hints` / `Hide learning aids (reopen with Learn)` |
| Learn menu (dismissed card) | `Show learning for Aggregate` |
| Run / Cancel | `Run` · `Cancel` |

### 5.2 Aggregate inspector

| Konteks | Copy |
|---|---|
| Title | `Aggregate` |
| Kind line | `Reshape · aggregate · selected step` |
| Group by section | `Group by` · helper `One row per unique combination. NULL is its own group.` |
| Group by empty | `Choose at least one column to group by.` |
| Add column | `Add column` |
| Measures section | `Measures` · helper `Computed for each group.` |
| Add measure | `Add measure` |
| Function labels | `Count rows (count(*))` · `Count values` · `Count distinct` · `Sum` · `Average` · `Minimum` · `Maximum` |
| Column for `count(*)` | `All rows` (disabled picker) |
| Output name preview | `Output column: count` / `Output column: sum_total` |
| Collision | `sum_total already exists → saved as sum_total_2` |
| Output columns heading | `Output columns` |
| Null semantics disclosure | `How NULLs are counted` |
| Null semantics body | `count(*) counts every row in the group, including rows where the measure column is NULL.` · `count(column) counts rows where the column is not NULL. An empty string "" counts.` · `count distinct ignores NULL; "" is a value.` · `sum, average, min and max ignore NULL. A group with no non-NULL values returns NULL, not 0.` · `NULL is its own group key: (East, NULL) is not (NULL, paid).` |
| Advanced | `Advanced settings` → `Group order follows first appearance in the input. Integer sum overflow fails the step; it never wraps.` |
| Validation ok | `Ready` + `Group by "channel" and 2 measures are valid.` |
| Validation error | `Fix the highlighted fields before applying.` |

### 5.3 Unpivot inspector

| Konteks | Copy |
|---|---|
| Title | `Unpivot` |
| Kind line | `Reshape · unpivot · selected step` |
| Columns section | `Columns to rows` · helper `One row per kept row × selected column.` |
| Search | `Search columns` (placeholder) |
| Select all / Clear | `Select all` · `Clear` |
| Selection count | `2 of 12 selected` |
| Empty | `Select at least one column to turn into rows.` |
| Kept columns | `Kept columns` · helper `These stay as identifiers.` |
| Name column | `Name column` · default `name` |
| Value column | `Value column` · default `value` |
| Value type | `Value type` → `decimal` / `string` / `integer` |
| Type conflict | `Mixed types: integer + decimal. The value column will be stored as string so no value is lost.` |
| Type conflict detail | `Affected columns: count (integer), sum_total (decimal).` |
| Name collision | `Output name "count" is taken; it will be saved as count_2.` |
| Empty string vs NULL | `NULL stays NULL. An empty string "" stays an empty string.` |
| Output preview | `9 rows → 18 rows · 5 columns` |

### 5.4 Concept cards (≤ 90 kata untuk what+why)

**Aggregate**
- What: `Aggregate collapses rows into one row per group. You choose the Group by columns and the measures computed for each group.`
- Why: `Use it for totals, counts and averages, or to shrink a large table before joining, charting or exporting.`
- Before/after: `7,992 rows → 9 rows (channel × status); 12 columns → 5.`
- Caution: `NULL is a group of its own. count(*) counts every row; count(column) counts only non-NULL values. sum, avg, min and max return NULL when a group has no values — not 0.`
- Learn more: `Learn more about Aggregate`

**Unpivot**
- What: `Unpivot turns selected columns into rows. Each kept row produces one row per selected column, with a name column and a value column.`
- Why: `Use it when a wide table (one column per month or metric) needs a long shape for charts, aggregation or export.`
- Before/after: `9 rows × 5 columns → 18 rows × 5 columns (2 columns unpivoted).`
- Caution: `If the selected columns have different types, the value column becomes string so nothing is lost silently. NULL stays NULL and "" stays an empty string.`
- Learn more: `Learn more about Unpivot`

### 5.5 Quality hints

| Kode (engine P5-001/P5-002) | Copy |
|---|---|
| `aggregate.nullGroupKeys` | `3 rows have a NULL key. They are kept as their own groups.` |
| `aggregate.nullMeasure` | `Measure 'avg_total' is NULL for every group because no non-NULL value was available.` |
| `aggregate.emptyInput` | `The input has 0 rows; the output has 0 rows. Aggregate does not invent a global row.` |
| `unpivot.mixedTypes` | `Mixed types: integer + decimal. The value column will be stored as string.` |
| `unpivot.mixedTypes` (info/warning only; name suffix is shown in the output preview) | — |
| stale (status) | `This result is stale. Run to update it.` |
| Evidence suffix | `Basis: exact scan` · `Basis: sampled (2,000 rows)` · `Basis: heuristic` |

### 5.6 Preview / before-after

| Konteks | Copy |
|---|---|
| Summary | `7,992 rows → 9 rows` · `12 columns → 5 columns` |
| Group count | `9 groups` |
| Sample label | `Showing 9 of 9 groups` / `Showing 6 of 18 rows` |
| Lineage disclaimer | `Aggregate summary. Cell-level diff needs stable row lineage (not in this build).` |
| Preview only | `Preview only · nothing has run.` |
| Applied/stale | `Applied — run to update.` · `Stale — showing the last completed result.` |
| Table null/empty | `NULL` (mono, **secondary** + minus icon) · `""` (mono secondary) |
| Table truncation | `Long values are truncated; open a cell to read it in full.` (P4 detail view; not in slice) |

### 5.7 Diagnostics

| Konteks | Copy |
|---|---|
| Empty | `No issues for this step.` |
| Severity | `Info` · `Warning` · `Error` |
| Aggregate codes | `aggregate.nullGroupKeys` · `aggregate.nullMeasure` · `aggregate.emptyInput` · `aggregate.overflow` · missing column → `operation.columnNotFound` · invalid config → `operation.invalidConfiguration` |
| Unpivot codes (P5-002) | `unpivot.mixedTypes` · `unpivot.emptyInput` · missing column → `operation.columnNotFound` · invalid config → `operation.invalidConfiguration` |
| Overflow detail | `Sum of total in group (store, paid) overflowed the integer range. The step failed; no partial result was kept.` |

### 5.8 Footer / learning chrome

| Konteks | Copy |
|---|---|
| Buttons | `Revert` · `Preview changes` · `Apply` |
| Dirty banner | `Unapplied changes` + `Preview them on the input, or Apply to update the flow. Nothing has run.` |
| Hint actions | `Show details` · `Dismiss` |
| Reopen hint | `Hints (1)` |
| Concept dismiss | `Dismiss` (card footer) |
| Reopen card | `Learn` (header) / `Show learning` (menu) |
| Learner off | `Learning aids are off. Turn on Learner Mode in the toolbar to show concept cards and hints.` |

### 5.9 A11y labels (contoh; lengkap di `a11y-keyboard.md`)

| Elemen | Label/value |
|---|---|
| Learn button | `Learn about Aggregate, opens concept card` |
| Group by row | `Group by channel, position 1 of 2. Command Up or Down to reorder.` |
| Measure row | `Measure 2 of 3: Sum of total. Output column sum_total, decimal.` |
| Unpivot column row | `Column discount, decimal, 23 percent NULL, not selected` |
| Type conflict | `Warning: mixed types integer and decimal. Value column will be stored as string.` |
| Preview summary | `Preview ready. 7,992 rows in, 9 rows out. 12 columns in, 5 columns out.` |
| Running | `Running preview on the input.` (polite, once) |
| Dismissed hint | `Quality hint dismissed. 1 hint available in the inspector header.` |
