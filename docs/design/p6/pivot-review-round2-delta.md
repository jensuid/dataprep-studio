# P6 Pivot UI — Delta Review Round 2

> **Delta review dari** `pivot-review-round1.md` · **Card:** `TASK-P6-009` · **Tanggal:** 2026-12-06
> **Reviewer:** agent terpisah `p6-pivot-reviewer` (bukan penulis artefak; review read-only).
> **Baseline:** `HEAD b65016c`. Artefak diremediasi 2026-12-06; saya hanya memeriksa delta dan
> regresi, bukan review dari nol. **Reviewer tidak mengubah artefak.**

## Verdict: **PASS-WITH-CAVEATS**

Tidak ada lagi blocking R1-B1…R1-B7: semuanya tertutup dengan bukti yang dapat dilacak.
Dua **major** masih terbuka (P6-005 contract dan state machine prototipe setelah Run), plus satu
minor target-size di wireframe. Tidak ada blocking baru.

## 1. Status R1-B1…R1-B7

| ID | Status | Bukti delta |
|---|---|---|
| R1-B1 Revert dirty | **Closed** | WF-03/04/06/07/08 `Revert` enabled (`wireframes.html:589,681,848,940,1032`); WF-02 clean disabled; prototype punya handler `revert()` (`prototype.html:880-890`) dan `revertBtn` disabled hanya `!isDirty || state.run` (`:714`). |
| R1-B2 status node | **Closed** | Tidak ada lagi badge `draft`/`preview`/`error`; state inventory memakai `idle/stale/ok/failed` (`state-inventory.md:23,59-62`); a11y `:118-119`; grep tidak menemukan badge lama. |
| R1-B3 ID/evidence | **Closed** | Semua `PV-*` yang dipakai terdefinisi (cek skrip: 0 undefined); WF-06→`PV-O5`, WF-07→`PV-L10`, WF-08→`PV-L9` (`wireframes:312-314,772,857,949`); CROP-PV1 7 state A–G (`:1041-1092`), CROP-PV2 6 panel (`:1097-1133`); PV-O10/PV-P7 ada. |
| R1-B4 copy vs engine | **Closed** | §7.4 presentation contract: strip `Invalid operation configuration: `, grouping angka, peta `Min`→`Minimum`, test raw→displayed (`pivot-copy.md:220-249`); Diagnostics `operation.invalidConfiguration` (`:201-203`). |
| R1-B5 `(empty)` | **Closed** | Copy §4.5 `(empty)`/`(empty)_2` (`pivot-copy.md:137`); CROP-PV1 G (`wireframes:1083-1088`); PV-P4 inventory. |
| R1-B6 count(*)/multi | **Closed** | `All rows` static menggantikan select (`prototype.html:429,650-663`); preview multi-key `12×5` (`:554-563,787`). |
| R1-B7 preview basi/wide | **Closed** | PV-O10 + `Preview out of date` (`state-inventory:87`; `wireframes:1126-1130`); wide `53 more (58 total)` (`:1074`); WF-06 summary `order_id → too many columns` (`:811`). |

## 2. Status R1-M1…R1-M10

| ID | Status | Catatan delta |
|---|---|---|
| R1-M1 reorder a11y | **Closed (minor residual)** | Move up/down + `⌘↑/⌘↓` + prototype target 24 (`a11y:61-63`; `prototype:618-637`). Residual: wireframe CSS `.chip .x` masih `font-size:11px` tanpa `min-width/height` (`wireframes:174-176`), padahal note dan a11y menjanjikan 24; prototype sudah 24. |
| R1-M2 Run gagal | **Closed** | PV-P7 + `runError` + CROP-PV2 `Run failed` (`state-inventory:106`; `wireframes:1120-1124`; `prototype:861-877`). |
| R1-M3 N-15 vs FROZEN | **Closed** | §2.1 merekonsiliasi 4,93 (surface) vs 3,86 (selected) dan menyebut koreksi prosa FROZEN (`token-recommendations:64-72,86-92`). |
| R1-M4 P6-005 | **OPEN (major)** | Lihat §3.1. |
| R1-M5 dua banner | **Closed** | WF-03 hanya `Unapplied changes` (`wireframes:575`); tidak ada `Ready` pada draft kotor. |
| R1-M6 state machine | **OPEN (major)** | Lihat §3.2. |
| R1-M7 caption crop | **Closed** | C=renamed, D=wide, E=error, F=cell, G=`(empty)` (`wireframes:1057-1092`); hidden 53 konsisten. |
| R1-M8 fixture mustahil | **Closed** | CROP-PV2 dipisah per run; WF-06 `order_id` (`wireframes:811,1097-1133`). |
| R1-M9 icon fallback | **Closed** | `tablecells` ditolak sebagai fallback; alternatif diajukan ke owner (`token-recommendations:22,39`; `pivot-copy:24`). |
| R1-M10 biaya preview | **Closed** | Q-P1 menambah ukur 1M + fallback scan API (`README:124`). |

## 3. Temuan yang masih terbuka

### 3.1 R1-M4 — P6-005 masih kontradiktif antara meta, `distinctText`, dan hint

- `explore-distinct-addendum.md:33` menetapkan meta sampled `distinct ≥ 3,412` **tanpa**
  `· sampled`.
- `:53` menyuruh memakai `presentation.distinctText` untuk meta, tetapi `:55` mendefinisikan
  `distinctText = "≥ \(count) · sampled"`. Implementasi mengikuti §3 akan menghasilkan
  `distinct ≥ 3,412 · sampled`, berbeda dari §2/CROP-PV3 (`wireframes:1140-1143`) dan berisiko
  terpotong karena `metaLine` `lineLimit(1)` (`InspectorView.swift:301-305,335-337`).
- `:54` masih menulis "tambah hint caption", padahal `:31-32,45,68` menyatakan tooltip-only dan
  **tidak ada baris/caption baru**. Ini akan mengembalikan layout issue yang diklaim sudah fixed.

**Fix minimal:** pisahkan `metaDistinctText` (tanpa `· sampled`) dari `distinctText` detail, atau
strip suffix di meta; hapus frasa "tambah hint caption"; tambahkan test string meta 320 px.
Sampai itu, P6-005 belum memenuhi R1-M4.

### 3.2 R1-M6 — Prototipe tidak bisa diedit setelah Run selesai

`prototype.html:828-833`: `function edit(mutation) { if (state.run) return; ... }`. `state.run`
berarti "hasil run terakhir", bukan "sedang running"; setelah preset `result` atau menekan Run,
semua perubahan Rows/Columns/Values tidak berefek. Ini bertentangan dengan alur staged FROZEN
(hasil run tetap boleh diedit) dan membuat prototipe tidak interaktif pada state hasil.

**Fix minimal:** guard hanya saat eksekusi berlangsung (mis. `isRunning`, bukan `state.run`);
setelah selesai, edit harus membuat draft kotor. Sekaligus rapikan tiga `<option value="order_date">`
identik di `prototype.html:404-406`.

### 3.3 Minor — target 24 px belum tampak di wireframe

`wireframes.html:174-176` hanya `.chip .x{font-size:11px}`; note `:578` dan a11y `:61-63`
menyatakan target ≥24×24. Prototipe sudah 24 (`prototype:217`), jadi ini gap dokumentasi visual,
bukan blocking. Tambahkan `min-width/min-height:24px` pada chip action atau tandai wireframe
sebagai non-interaktif.

## 4. Konsistensi lintas artefak / regresi

- **Tidak ada ID yatim:** semua `PV-*` yang muncul di README/wireframes/a11y terdefinisi;
  CROP-PV4 memakai `Q-P2·Q-P3`, bukan ID state.
- **Hitungan konsisten:** CROP-PV1 7 state, CROP-PV2 6 panel, wide 53, WF-06 `order_id`.
- **Regresi baru:** hanya duplikasi opsi `order_date` (3×) dan dead-edit setelah Run di
  prototipe; keduanya tidak mengubah kontrak desain tetapi harus diperbaiki sebelum bukti
  P6-010.
- **Tidak ada perubahan** pada `tokens.md`/`FROZEN.md`/`Sources`/`Tests`; Q1/N-15 tetap proposal;
  N-15 4,93 vs 3,86 sudah direkonsiliasi.

## 5. Minor R1-m1…m8

| ID | Status |
|---|---|
| m1 10 px | Closed — font hanya 11/12/13/16/20 (`wireframes`/`prototype`) |
| m2 `--node-pivot` | Closed — alias dihapus |
| m3 urutan Measure | Closed — `Count rows` … `Maximum` (`pivot-copy:119`) |
| m4 `emptyInput` info | Closed — §7.3 terpisah (`pivot-copy:214-218`) |
| m5 AX guardrail | Closed — cell limit ikut (`a11y:129`) |
| m6 five vs four | Closed — 7 state |
| m7 N-15 crop | Closed — idle/ok/warn/error, label dark/light (`wireframes:1170-1171`) |
| m8 "per tipe" | Closed — `terurut berdasarkan nilai` (`README:50`) |

## 6. Kesimpulan

**PASS-WITH-CAVEATS.** R1-B1…B7 tertutup; tidak ada blocking. Dua major harus ditutup sebelum
owner sign-off final: (1) kontradiksi meta/`distinctText`/hint P6-005, (2) dead-edit setelah Run
di prototipe. Minor target 24 px di wireframe dapat menyusul. **Reviewer tidak mengubah artefak**;
hanya file laporan ini yang dibuat.

**Dibaca/dijalankan:** seluruh 9 artefak `docs/design/p6/pivot/` versi 2026-12-06; FROZEN/tokens;
`Sources/Domain/PivotPlan.swift`, `PivotExecutor.swift`, `ExecutionModels.swift`,
`WorkspaceModel.swift`, `WorkspaceInspectorView.swift`, `Formatting.swift`, `InspectorView.swift`;
skrip Python untuk closure ID; grep/font/hex check; `git status`/`rev-parse`. Tidak ada
`git add/commit`, formatter, atau code generator.
