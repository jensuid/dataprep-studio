# P6 Pivot UI — State inventory

> **Card:** `TASK-P6-009` · **Status: FROZEN 2026-12-06** (owner visual sign-off; `FROZEN.md` §P6).
> Setiap state punya **trigger nyata**, **source kontrak**, dan **bukti**
> (frame/crop/prototype) atau **referensi eksplisit ke state FROZEN**.
> State FROZEN yang tidak berubah sengaja tidak digambar ulang agar diff terlihat.
>
> **Revisi r1 (2026-12-06):** skema ID kanonik (R1-B3), status node hanya
> `idle/stale/ok/failed` (R1-B2), state Run gagal (R1-M2), preview basi (R1-B7),
> fixture Diagnostics realistis (R1-M8), bukti `(empty)`/cell-limit (R1-B5/B3).
>
> Source kontrak: `Sources/Domain/PivotPlan.swift`, `Sources/Execution/PivotExecutor.swift`,
> `Sources/Execution/ExecutionModels.swift`, `Sources/WorkspaceUI/WorkspaceModel.swift`
> (`previewChanges`, `applyDraft`, `run`), `docs/phase-6/p6-002-pivot.md` §2,
> DEC-BRIEF-28 (D1–D10), FROZEN P5/Workspace.

---

## 1. Region & komponen baru

| Kode | Region | Komponen | Catatan |
|---|---|---|---|
| PV-N | Node | Pivot node card + outline row + Add Step item | Status hanya vocabulary FROZEN; label + ikon, bukan warna saja |
| PV-I | Inspector | Header/tabs FROZEN; body Pivot | 320 px (1280) / 280 px (1100) |
| PV-R | Config | **Rows** chips (1..n, reorderable) | Urutan = urutan konfigurasi; move up/down + ⌘↑/⌘↓ |
| PV-C | Config | **Columns from** single-select | Tipe kolom ditampilkan |
| PV-V | Config | **Values** measure + value column | Satu measure; `count(*)` = teks statis `All rows` |
| PV-O | Config | **Output columns** table / empty / stale / error | Data-dependent; muncul setelah preview |
| PV-P | Preview | KPI + matriks hasil / run gagal | NULL cell eksplisit |
| PV-D | Diagnostics | `pivot.*` + `operation.invalidConfiguration` | Pola FROZEN P5 |
| PV-X | Explore (P6-005) | `distinct ≥N` sampled | Copy-only, bukan layout baru |

```text
Toolbar  Add Step ▸ Reshape ▸ Pivot                     ← PV-01
Inspector
├─ header       Pivot · Reshape · pivot · selected step  ← PV-02
├─ tabs         Config | Preview | Diagnostics           ← FROZEN P5 tabs
├─ Config
│  ├─ banner    start / dirty / preview / applied / stale / run failed  ← PV-03/04/05/L3/P7/O10
│  ├─ card      What Pivot does (collapsed)              ← FROZEN P5-004
│  ├─ Rows      chips + add/remove/move                  ← PV-R
│  ├─ Columns   single select                            ← PV-C
│  ├─ Values    measure + value column / All rows        ← PV-V
│  ├─ Output    not previewed | table | stale | wide/error ← PV-O
│  ├─ details   How Pivot handles NULLs                  ← copy §4.6 (bukan state)
│  └─ validation banner                                  ← PV-03/04/O5
├─ Preview     KPI + matrix / run failed                 ← PV-P
└─ Diagnostics pivot.* / operation.invalidConfiguration  ← PV-D
Footer        Revert | Preview changes | Apply           ← FROZEN P5 footer
```

---

## 2. Entry & configuration states

| ID | Region | State | Trigger nyata | Yang tampil | Aksi | Source | Bukti |
|---|---|---|---|---|---|---|---|
| PV-01 | PV-N | Add Step menu dengan Pivot | klik `Add Step` | native Menu: Clean / Reshape (`Aggregate`, `Unpivot`, **`Pivot`**) / Combine / Output | pilih Pivot | `NodeStyles.addStepGroups` (+ Pivot), `NodeKind.pivot` | **WF-01** |
| PV-02 | PV-I | Pivot baru, belum dikonfigurasi | Pivot dipilih | inspector Pivot; Rows/Columns/Values kosong; Output "Not previewed"; Preview/Apply disabled; node `idle` | isi konfigurasi | `OperationDraft` structural validation | **WF-02** |
| PV-03 | PV-R/C/V | Konfigurasi valid, draft kotor, belum preview | Rows `region`+`channel`, Columns `status`, Values `Sum · total` | **satu** banner "Unapplied changes"; Output empty + hint; footer Preview/Apply enabled, **Revert enabled** | Preview / Apply / Revert | `PivotPlan.structuralError` = nil; `draftIsDirty` | **WF-03** |
| PV-04 | PV-O | Preview sukses, draft masih kotor | `Preview changes` sukses | tabel key+derived + tipe; `4 rows × 4 columns`; banner "Preview ready"; node `idle`; **Revert enabled** | Apply / Revert | `WorkspaceModel.previewChanges` + result schema | **WF-04**, CROP-PV1 (B) |
| PV-05 | PV-P | Hasil run | Apply → Run selesai | tab Preview: KPI `7,992 × 12 → 4 × 4`; matrix; NULL cell; banner "Run completed"; node `ok` | Run again / Export | `ExecutionEngine` result | **WF-05** |
| PV-R1 | PV-R | Satu row key | pilih `region` | chip tunggal; posisi 1 of 1; move up/down disabled | reorder/remove | `PivotPlan.keyColumns` | **WF-04** |
| PV-R2 | PV-R | Banyak row key (1..n) | `+ Add column` dua kali | chips berurutan `region`, `channel`; accessible position | reorder/hapus | `PivotPlan.keyColumns` 1..n | **WF-03** |
| PV-R3 | PV-R | Duplikat key | kolom yang sama ditambahkan lagi | UI **mencegah** (announcement `region is already a row key.`); planner tetap menolak `Key column 'region' is listed more than once.`; Apply disabled | hapus duplikat | `PivotPlanError.duplicateKeyColumn` | **prototype** (Add menolak) |
| PV-C1 | PV-C | Pivot column string | pilih `status` | `status · string`; help "NULL values are skipped" | ganti kolom | `PivotPlan` schema resolution | **WF-03/04** |
| PV-C2 | PV-C | Pivot column date | pilih `order_date` | `order_date · date`; help sorted chronologically; preview menemui limit >1.000 nilai unik | ganti kolom | `PivotPlan` typed sort D2 | **prototype** (`order_date`) |
| PV-V1 | PV-V | Measure numerik | pilih `Sum` | value column picker numeric; help missing = NULL | ganti measure | `AggregatePlan.resultType` | **WF-03/04** |
| PV-V2 | PV-V | `count(*)` | pilih `Count rows (count(*))` | picker value column **diganti teks statis `All rows`** (bukan disabled select) | ganti measure | D6 | **prototype** (`All rows`) |
| PV-V3 | PV-V | Measure tidak cocok tipe | `Sum`/`Average` + kolom `status` | error `Sum needs a number column; 'status' is string.` (presented); Preview/Apply disabled | pilih kolom lain | `PivotPlanError.unsupportedType` | **prototype** (value `status`) |

---

## 3. Output columns & guardrail states

| ID | Region | State | Trigger nyata | Yang tampil | Aksi | Source | Bukti |
|---|---|---|---|---|---|---|---|
| PV-O1 | PV-O | Not previewed | draft valid, belum preview | emptybox `Not previewed` + hint; guardrail disclosure | Preview | desain (PV3) | **WF-03**, CROP-PV1 (A) |
| PV-O2 | PV-O | Previewed normal | preview sukses | tabel `Name/Type`; key + derived; `4 rows × 4 columns · sorted by value` | Apply | result schema D7 | **WF-04**, CROP-PV1 (B) |
| PV-O3 | PV-O | Renamed columns | nilai pivot bentrok dengan key/nama sebelumnya | baris `renamed` + note `1 value(s) already used a name…`; warning `pivot.renamedColumns` | Apply | D7/D8 | **CROP-PV1 (C)** |
| PV-O4 | PV-O | Wide output warning | pivot `coupon_code` (57 nilai) | banner kuning `The pivot produces 4 row(s) × 58 column(s). Preview before applying.`; tabel di-truncate; Apply enabled | Apply / ganti kolom | `pivot.wideOutput` D8 | **CROP-PV1 (D)**, prototype `wide` |
| PV-O5 | PV-O | Hard limit error | pivot `order_id` (7,992 nilai) | banner merah `The pivot column has 7,992 distinct values; at most 1,000 columns are supported…`; Apply disabled; tidak ada tabel | ganti kolom / filter upstream | `PivotPlanError.tooManyColumns` D8 | **WF-06**, CROP-PV1 (E) |
| PV-O6 | PV-O | Cell-count error | 1M row × 200 kolom | banner merah `The pivot would produce … at most 100,000,000 cells…`; Apply disabled | filter/aggregate | `tooManyCells` D8 | **CROP-PV1 (F)** |
| PV-O7 | PV-O | Output kosong (0 baris) | input 0 baris + Preview | info `Input has no rows; the pivot produced no rows.`; schema key-only | Apply/Run | `pivot.emptyInput` D9 | **CROP-PV2** |
| PV-O8 | PV-O | Semua pivot NULL | semua nilai pivot NULL | banner error `Every row has a NULL value in the pivot column 'status'; there is nothing to pivot (7,992 row(s) affected).`; Apply disabled | ganti kolom | `noPivotValues` D9 | **CROP-PV2** |
| PV-O9 | PV-O | Nama kolom panjang | nilai pivot panjang | header ellipsis + tooltip nama penuh; tidak dipotong di data | inspect | FROZEN ellipsis, D7 | **reference** FROZEN ellipsis + copy §4.5 (tidak ada fixture panjang) |
| PV-O10 | PV-O | **Preview basi setelah edit** | ubah pivot column/measure/value setelah preview sukses | banner `Preview out of date`; tabel output **disembunyikan**; Apply enabled bila struktur valid; node tetap `idle` | Preview lagi / Revert | `WorkspaceModel.updateDraft` + `previewOutcome` (P6-010 wajib invalidasi) | **CROP-PV2**, prototype `stale` |

**Catatan PV-O10:** implementasi sekarang (`previewChanges`) menyimpan `previewOutcome` tanpa
membandingkan draft; P6-010 wajib menyimpan signature draft (atau menghapus outcome di
`updateDraft`) dan menampilkan state ini. Tanpa itu, tabel lama bisa tampil untuk konfigurasi
baru — melanggar B6.

---

## 4. Preview / result / diagnostics

| ID | Region | State | Trigger nyata | Yang tampil | Aksi | Source | Bukti |
|---|---|---|---|---|---|---|---|
| PV-P1 | PV-P | Preview only | Preview sukses, belum Run | KPI; matrix; banner "Preview only — nothing has run"; node `idle` | Apply/Run | `previewChanges` | **WF-05** (varian preview) |
| PV-P2 | PV-P | Run completed | Run selesai | banner "Run completed" + durasi; node `ok`; downstream `ok`; matrix | Run again/Export | `ExecutionEngine` | **WF-05** |
| PV-P3 | PV-P | NULL cell | kombinasi tanpa baris | `⊘ NULL` mono; accessible "NULL"; bukan 0/`""` | — | D5 | **WF-05** |
| PV-P4 | PV-P | Empty string pivot value | nilai pivot `""` | header `(empty)`; `(empty)_2` bila bentrok; cell angka | — | D7 | **CROP-PV1 (G)** |
| PV-P5 | PV-P | Row order | data dengan key berulang | baris first-appearance; kolom sorted by value | — | D1/D2 | **WF-05** |
| PV-P6 | PV-D | Diagnostics kosong | run tanpa warning | empty state Diagnostics FROZEN | — | FROZEN P5 | **reference FROZEN** |
| PV-P7 | PV-P | **Run gagal** | Apply tanpa preview lalu Run menemui limit keras/`noPivotValues` | banner `Pivot can't run`; node `failed`; Diagnostics `operation.invalidConfiguration`; Apply/Preview kembali sesuai config | perbaiki config / Preview | `ExecutionEngine` code map | **CROP-PV2**, prototype `runError` |
| PV-D1 | PV-D | Null pivot values | 1–2 baris NULL di kolom pivot | warning `pivot.nullPivotValues` + count | buka Diagnostics | D3 | **CROP-PV2** |
| PV-D2 | PV-D | Null keys | key NULL | warning `pivot.nullKeys` + count | — | D4 | **CROP-PV2** |
| PV-D3 | PV-D | Renamed | bentrok nama | warning `pivot.renamedColumns` + count | — | D7 | **CROP-PV1 (C)**, CROP-PV2 |
| PV-D4 | PV-D | Wide | >50 kolom | warning `pivot.wideOutput` | — | D8 | **CROP-PV1 (D)**, CROP-PV2 |
| PV-D5 | PV-D | Empty input | 0 baris | info `pivot.emptyInput` (bukan warning; Apply enabled) | — | D9 | **CROP-PV2** |

---

## 5. Lifecycle / global states (FROZEN, tidak digambar ulang)

| ID | State | Trigger | Yang tampil | Bukti |
|---|---|---|---|---|
| PV-L1 | Preview running | Preview ditekan | progress/indeterminate FROZEN; draft tetap editable; Apply/Preview disabled selama run (P5-D5) | **reference FROZEN** P5-D5 |
| PV-L2 | Cancel preview | Cancel | `Cancelled` copy FROZEN; tidak ada partial result; draft utuh | **reference FROZEN** P3 |
| PV-L3 | Applied / stale | Apply | node Pivot + downstream `stale`; banner applied; Revert enabled bila draft kotor; Run enabled | **CROP-PV2**, prototype `applied` |
| PV-L4 | Disabled node | node dimatikan | bypass FROZEN (D10 Workspace): output = input, status `disabled`, diagnostic `disabled.bypass` | **reference FROZEN** W8 |
| PV-L5 | Missing upstream | upstream belum run | `Run the upstream step first.` (previewError FROZEN) | **reference FROZEN** |
| PV-L6 | Upstream berubah | edit upstream | Pivot stale + expected schema hilang (output `[]` sampai run/preview) | **reference FROZEN** |
| PV-L7 | Undo/redo | ⌘Z / ⇧⌘Z | satu langkah (config Apply, Add Step); FROZEN P4 | **reference FROZEN** |
| PV-L8 | Save/open | ⌘S / open | schema **v8** (P6-011); Pivot operation round-trip | **reference** P6-002 + P6-011 |
| PV-L9 | Dark theme | appearance | token dark; tabel/matrix/kartu terbaca | **WF-08** |
| PV-L10 | 1100×700 | resize | inspector 280, sidebar 200, output table scroll; footer tetap | **WF-07** |
| PV-L11 | Keyboard/a11y | Tab | fokus urut header→tabs→Rows→Columns→Values→Output→footer; announcement §8 copy | **a11y-keyboard.md** |
| PV-L12 | Long session | banyak node | canvas/outline FROZEN; Pivot tidak menambah panel | **reference FROZEN** |

---

## 6. Explore — P6-005 distinct (copy-only)

| ID | Region | State | Trigger | Yang tampil | Source | Bukti |
|---|---|---|---|---|---|---|
| PV-X1 | Explore profile list | Sampled | quick profile | `distinct ≥ 3,412` (mono; baris sudah punya `(sample)`) | `ProfileLabel.isSampled` + `distinctCount` | **CROP-PV3** |
| PV-X2 | Explore profile detail | Sampled | kolom dipilih | `Distinct ≥ 5 · sampled` + tooltip `Lower bound…` (tanpa baris hint baru) | sama | **CROP-PV3** |
| PV-X3 | Explore profile | Full | full profile | `distinct 3,412` / `Distinct 3,412` (tidak berubah) | exact basis | **CROP-PV3** |
| PV-X4 | Explore profile | Sampled low-cardinality | status 5 nilai | tetap `≥ 5` (lower bound), bukan "exact 5" | R3 | **CROP-PV3** |

---

## 7. Proposal states (bukan produk)

| ID | State | Trigger | Bukti |
|---|---|---|---|
| Q-P2 | Q1 node palette proposal (slate/plum/sage + calc netral) | owner decision | **CROP-PV4** |
| Q-P3 | N-15 opaque status chips proposal | owner decision | **CROP-PV4** |

## 8. State yang **tidak** diklaim

- Multi-measure, sort manual kolom, top-N "Other", totals/subtotals, cross-tab grand total.
- Engine API scan nilai unik terpisah (Q-P1 memilih preview-based).
- Angka hasil engine nyata di frame; semua = fixture desain.
- Bukti native AX/keyboard/snapshot.
- Perubahan `Operation`, `PivotPlan`, schema, `tokens.md`, `FROZEN.md`.
