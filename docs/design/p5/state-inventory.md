# P5 — State Inventory

> **Card:** TASK-P5-DESIGN · Matriks state untuk Aggregate, Unpivot, dan learning layer.
> Setiap state wajib punya bukti sekarang: frame/crop di `wireframes.html`, crop di `state-crops.html`,
> atau layar di `prototype.html`. Peta lengkap ST-01…ST-44 ada di §8. Kolom **Source** = kontrak yang
> membuat state itu nyata — bukan state palsu.
> Status: REVISI 4 (review round 4 PASS-WITH-CAVEATS; 3 minor ditutup; menunggu owner sign-off), belum FROZEN.

---

## 1. Region & komponen

| Kode | Region | Komponen |
|---|---|---|
| T | Toolbar | Add Step, Run/Cancel, **Learner Mode toggle**, Learn menu |
| S | Sidebar | Data Sources, Flow Outline (FROZEN; tidak berubah) |
| C | Canvas | node Aggregate/Unpivot + status badge + counts (FROZEN card anatomy) |
| IA | Inspector Aggregate | header + Learn, hint slot, tabs, concept card, Group by, Measures, Output columns, Null semantics, validation, last run, footer |
| IU | Inspector Unpivot | header + Learn, hint slot, tabs, concept card, Columns to rows, Kept columns, Name/Value, Value type, output count, validation, footer |
| IL | Learning layer | concept card (collapsed/expanded/dismissed), quality hint (visible/dismissed/reopened), Learn sheet |
| P | Preview tab | before/after summary, sample table, warnings, lineage label |
| D | Diagnostics tab | severity + code + message + evidence basis |

---

## 2. Matriks state Aggregate (ST-01…ST-19)

| ID | Region | State | Trigger nyata | Yang tampil | Aksi tersedia | Source |
|---|---|---|---|---|---|---|
| ST-01 | IA | Empty config | node baru, belum ada Group by/measure | `Group by` kosong (`Choose at least one column to group by.`); `Measures` kosong; Apply disabled; hint info awal | pilih kolom, tambah measure | draft aggregate kosong |
| ST-02 | IA | No input | node belum terhubung | banner warning `This step needs an input`; form tetap dapat diisi; Apply disabled | connect | input count 0 |
| ST-03 | IA/P | Preview loading | `Preview changes` | spinner pada tombol + `Running preview on input…`; body tidak berubah; tidak ada modal | Esc/Cancel preview | previewTask |
| ST-04 | P | Preview clean | preview selesai, tanpa warning | `7,992 rows → 9 rows`, `12 → 5 columns`, sample 9 grup, label `Preview only · nothing has run.` | Apply/Revert | OperationSummary |
| ST-05 | C/IA | Applied → stale | Apply sukses | node + downstream `stale`; banner `Applied — run to update.`; preview lama dipertahankan dengan label stale | Run | dirty set |
| ST-06 | C/T | Running | Run | node `running`/`queued`; strip `Running 2 of 4 · Aggregate`; toolbar Cancel; **draft tetap editable, Apply/Preview disabled sampai run selesai/cancel** (owner decision 2026-12-03); crop `CROP-06` | Cancel | run progress |
| ST-07 | C | Succeeded | run selesai tanpa warning | badge `succeeded`; counts `9 × 5`; hint hilang | configure/run | status |
| ST-08 | C/IA | Succeeded with warnings — NULL group keys | group key NULL di input | badge `succeededWithWarnings`; hint `3 rows have a NULL key…`; tab Preview menandai baris NULL dengan ikon+teks | Show details / Dismiss | `aggregate.nullGroupKeys` |
| ST-09 | IA | All-NULL measure | measure tidak punya nilai non-NULL di semua grup | info per measure `Measure 'avg_total' is NULL for every group (no non-NULL value).`; bukan error; Apply tetap enabled | ubah measure | `aggregate.nullMeasure` |
| ST-10 | IA | Failed — overflow | integer sum melewati batas | node `failed`; banner error + `aggregate.overflow`; tidak ada partial result; hasil lama dipertahankan | ubah tipe/measure, Run | `ExecutionError.aggregateOverflow` |
| ST-11 | C | Cancelled | Cancel saat run | badge `cancelled`; copy `Cancelled. Completed results were kept.` | Run | outcome.cancelled |
| ST-12 | IA | Missing Group by column | upstream schema berubah / kolom dihapus | validation error `Column "status" is not in the input schema.`; field ditandai; Apply disabled; hint error | pilih kolom lain | `validateDraft` |
| ST-13 | IA | Empty group list | semua kolom Group by dihapus | error `Group by needs at least one column.`; daftar kosong; Apply disabled | tambah kolom | draft validation |
| ST-14 | IA | Unsupported measure type | `sum(status)` / `min(active)` | error `sum needs a numeric column; "status" is string.`; Apply disabled | pilih kolom lain | tipe schema |
| ST-15 | P | Empty input | input 0 baris | `0 rows in · 0 rows out`; info `aggregate.emptyInput`; tidak ada baris global sintetis | Run/undo | engine |
| ST-16 | C/IA | Disabled (bypass) | toggle disable | kartu dim `disabled · bypass`; inspector read-only + `Enable`; output = input; counts tidak berubah | Enable | W8 |
| ST-17 | IA | Output name collision | Group by punya kolom `sum_total` + measure sum(total) | preview nama `sum_total → saved as sum_total_2`; info, bukan error | rename/terima | P5-001 naming |
| ST-18 | P | Many groups (long preview) | Group by high-cardinality (mis. 1.240 grup) | `1,240 groups`; tabel bounded 100 baris + `Showing 100 of 1,240 groups`; bukan sample statistik | scroll/next | preview limit |
| ST-19 | IA | Incomplete measure row | measure ditambah, kolom belum dipilih | baris measure dengan picker `Choose a column` + validation `Pick a column for this measure.`; Apply disabled | pilih kolom/hapus | draft validation |

---

## 3. Matriks state Unpivot (ST-20…ST-33)

| ID | Region | State | Trigger nyata | Yang tampil | Aksi tersedia | Source |
|---|---|---|---|---|---|---|
| ST-20 | IU | Empty selection | node baru / `Clear` | `No columns selected`; `Select at least one column to turn into rows.`; Apply disabled; output count `—` | pilih kolom | draft unpivot kosong |
| ST-21 | IU | No input | belum terhubung | banner `This step needs an input`; daftar kolom kosong; Apply disabled | connect | input count 0 |
| ST-22 | IU/P | Preview loading | `Preview changes` | spinner + `Running preview on input…`; tidak ada modal | Esc | previewTask |
| ST-23 | P | Preview clean | preview selesai | `9 rows → 18 rows`, `5 → 5 columns`; sample long table; `Preview only · nothing has run.` | Apply/Revert | OperationSummary |
| ST-24 | C/IU | Applied → stale | Apply | node + downstream `stale`; `Applied — run to update.` | Run | dirty set |
| ST-25 | C/T | Running | Run | status running/queued; Cancel; strip progress | Cancel | run progress |
| ST-26 | IU/D | Type conflict + fallback | kolom terpilih campuran integer + decimal | warning `Mixed types: integer + decimal. The value column will be stored as string…`; `Value type: string`; daftar tipe per kolom; Apply **enabled** | Show details / ubah pilihan | `unpivot.mixedTypes` (P5-002) |
| ST-27 | IU | Name collision | name/value sama dengan nama input | info `Output name "count" is taken; it will be saved as count_2.`; Apply **enabled** (auto-suffix seperti aggregate) | terima/rename | UnpivotPlan naming (P5-002) |
| ST-28 | IU | Missing selected column | upstream schema berubah | error `Column "sum_total" is not in the input schema.`; baris ditandai; Apply disabled | ganti pilihan | schema validation |
| ST-29 | IU | Long column list | input 12+ kolom | list scroll maks. 8 baris; search; `Select all`/`Clear`; ringkasan `2 of 12 selected`; kolom terpilih diringkas di atas | search/scroll | UI list |
| ST-30 | P | Empty input | 0 baris | `0 rows in · 0 rows out`; tidak ada baris sintetis | — | engine |
| ST-31 | C/IU | Disabled (bypass) | toggle disable | kartu dim; inspector read-only + Enable; output = input | Enable | W8 |
| ST-32 | C/IA | Failed — invalid config | apply config tak valid / engine error | node `failed`; banner error + kode; downstream blocked; hasil lama dipertahankan | fix/Run | outcome.issues |
| ST-33 | P | NULL vs empty string | nilai NULL dan `""` di kolom value | `NULL` = mono **secondary** + ikon minus; `""` = mono secondary; label tabel menjelaskan; tidak pernah disamakan | Show details | §3.5/§6.4 |

---

## 4. Matriks state Learning layer (ST-34…ST-41)

| ID | Region | State | Trigger | Yang tampil | Aksi | Source |
|---|---|---|---|---|---|---|
| ST-34 | IL | Concept card collapsed | Learner Mode ON, node dipilih | 1 baris `ⓘ What Aggregate does · 40 sec` + chevron; tidak mendorong form banyak (28 px) | Enter/klik buka | Learner Mode |
| ST-35 | IL | Concept card expanded | klik card | 5 bagian §7.3 (what/why/before-after/caution/Learn more); in-flow; max 40% tinggi + scroll internal; tidak overlay | Dismiss, Learn more, Esc | content model P5-003 |
| ST-36 | IL | Concept card dismissed | Dismiss/Esc | card hilang; tombol `Learn` header tetap; menu `Show learning for Aggregate` | reopen | dismissal state |
| ST-37 | T/IL | Learner Mode off | toggle toolbar | card + hint hilang; `Learn` header tetap; Diagnostics utuh; tooltip menjelaskan | toggle on | Q6 |
| ST-38 | IL | Quality hint warning | node warning / preview warning | 1 baris + ikon + `Basis: exact scan` + `Show details` + `Dismiss`; tidak memblokir CTA | Show details, Dismiss | diagnostic |
| ST-39 | IL | Hint dismissed → reopen | Dismiss | hint hilang; header `Hints (1)`; badge status tetap; tidak ada timer | reopen | dismissal state |
| ST-40 | IL | Stale hint | node stale | hint `This result is stale. Run to update it.`; bukan quality warning; detail di Preview | Run, Dismiss | status stale |
| ST-41 | IL | New warning replaces hint | warning baru (kode/node lain) | hint lama diganti (maks 1 per node), bukan ditumpuk; announcement sekali | Show details | diagnostic stream |

---

## 5. Matriks state layout & a11y (ST-42…ST-44)

| ID | Region | State | Trigger | Yang tampil | Aksi | Source |
|---|---|---|---|---|---|---|
| ST-42 | Layout | 1100×700 | window minimum | sidebar 200 px, inspector 280 px; toolbar utuh (Learner toggle + Run + Add Step terlihat); inspector scroll; tidak ada clipping; footer tetap terlihat | collapse panel | §3.1/D25 |
| ST-43 | Layout | Dark | appearance | semua token dark; hint/card/chip kontras AA; proposal node color dark pair | toggle | FROZEN #4 |
| ST-44 | A11y | Keyboard-only | Tab/arrow/Enter | focus order: header Learn → hint → tab → card → Group by → Measures → output → footer; focus ring 2px; tidak ada aksi tanpa jalur keyboard; announcement preview/run | semua aksi | §3.8/A1–A12 |

---

## 6. Transisi penting

```text
pilih node          → draft = saved; concept card collapsed; hint = diagnostic terakhir
edit Group by       → draft dirty; Apply aktif; TIDAK run; preview lama ditandai "may be out of date"
tambah measure      → baris measure baru (kolom kosong) → validasi
Preview changes     → eksekusi pada input handle; summary sebelum→sesudah; tidak commit
Apply               → Operation tersimpan; node + downstream stale; cache invalidated
Run                 → running → succeeded | succeededWithWarnings | failed | cancelled
Dismiss hint        → hint hilang; warning tetap; "Hints (1)" di header
Dismiss card        → card hilang; "Learn" tetap; setting sesi
Learner Mode off    → card + hint hilang; Diagnostics tetap; tidak mengubah config
Disable node        → bypass; output = input; node + downstream stale
```

**Catatan kejujuran angka:** semua count di node/preview adalah hasil **exact** setelah run;
preview inspector dibatasi (100 baris) dan selalu berlabel; tidak ada angka `sampled` yang
diklaim exact. P5-002 sudah landed (`3fa6c7e`, schema v4, verify 407/407) — seluruh state unpivot di artefak ini
memakai kontrak final (string fallback + `p5-002-unpivot.md`), bukan proposal engine.

---

## 7. State yang **tidak** diklaim

- Pivot (non-goal sampai Unpivot tervalidasi).
- Guided challenge UI, validator, progres kurikulum (P5-006/future).
- AI-generated hints, expression language, window function, aggregate bertingkat.
- Undo/redo, save/open, recovery — P4 (sudah ada); tidak diubah spike ini.
- Cell-level diff / row lineage.
- Node color/icon FROZEN untuk aggregate/unpivot: masih **proposal** (Q1).

---

## 8. Traceability ST → bukti (review round 1)

> 44 state, 44 bukti. `WF-xx` = frame penuh di `wireframes.html`; `CROP-xx` = crop ringkas di
> `state-crops.html`; `PROTOTYPE` = layar interaktif di `prototype.html`. Tag frame di
> `wireframes.html` sudah diselaraskan dengan tabel ini (review R-07).

| ST | Bukti | ST | Bukti |
|---|---|---|---|
| ST-01 empty config | WF-01 | ST-23 preview clean unpivot | PROTOTYPE |
| ST-02 no input | **CROP-02** | ST-24 applied → stale | WF-10 + PROTOTYPE |
| ST-03 preview loading | WF-04 | ST-25 running unpivot | **CROP-25** |
| ST-04 preview clean | PROTOTYPE | ST-26 type conflict | WF-11 |
| ST-05 applied → stale | PROTOTYPE | ST-27 name suffix info | WF-12 |
| ST-06 running | **CROP-06** | ST-28 missing selected column | WF-12 |
| ST-07 succeeded | PROTOTYPE (aggregate run) | ST-29 long column list | WF-09 |
| ST-08 NULL group keys | WF-05 | ST-30 empty input unpivot | **CROP-30** |
| ST-09 all-NULL measure | CROP-41 | ST-31 disabled unpivot | **CROP-31** |
| ST-10 overflow failure | **CROP-10** | ST-32 failed invalid config | WF-06 |
| ST-11 cancelled | **CROP-11** | ST-33 NULL vs "" | **CROP-33** |
| ST-12 missing group column | WF-06 | ST-34 card collapsed | WF-02 |
| ST-13 empty group list | **CROP-13** | ST-35 card expanded | WF-03 |
| ST-14 unsupported measure | **CROP-14** | ST-36 card dismissed | WF-13 |
| ST-15 empty input | WF-07 | ST-37 Learner Mode off | **CROP-37** |
| ST-16 disabled bypass | WF-08 | ST-38 quality hint warning | WF-03 |
| ST-17 output name collision | **CROP-17** | ST-39 hint dismissed | WF-13 |
| ST-18 many groups | **CROP-18** | ST-40 stale hint | PROTOTYPE |
| ST-19 incomplete measure | **CROP-19** | ST-41 new warning replaces hint | **CROP-41** |
| ST-20 empty selection | WF-09 | ST-42 1100×700 | WF-14 |
| ST-21 no input unpivot | **CROP-21** | ST-43 dark | WF-15 |
| ST-22 preview loading unpivot | **CROP-22** | ST-44 keyboard-only | **CROP-44** |

**Catatan bukti:** ST-07/23/40 memakai layar `prototype.html` (run aggregate, preview unpivot,
stale hint); ST-24 memakai WF-10 + prototype; ST-01 memakai WF-01, ST-34 memakai WF-02. Semua state lain punya frame
atau crop khusus. **Tidak ada state tanpa bukti.**
