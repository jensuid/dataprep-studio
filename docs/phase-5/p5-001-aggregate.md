# P5-001 — Aggregate engine (Group By) · evidence

> **Card:** `TASK-P5-001` (`docs/implementation/TASKS.md`) · **Baseline:** `06e8644`
> (`p4-gate`, P4 CLOSED) · **Tanggal:** 2026-12-03 · **Mode:** coding, engine only
> (UI P5-005 remains blocked by `TASK-P5-DESIGN` FROZEN, C1).
> **Spek:** §4.7 (Aggregate), §6.4 (type/null semantics), §5.5/§5.7 (determinism/cache),
> §8.1 (schema/migration).

## 1. Scope yang dieksekusi

- `Domain.Operation.aggregate(groupBy:measures:)` + `AggregateFunction` +
  `AggregateMeasure` + `AggregatePlan` (planner murni, tanpa DataFrame).
- `NodeKind.aggregate` (1 input), kind/config validation, executor deterministik,
  diagnostik, cache signature.
- `ProjectSchema.current = 3` + migrasi v2→v3 dengan backup recoverable.
- **Tidak** dikerjakan: Pivot, expression language, window function, aggregate
  bertingkat, UI/design/token aggregate, challenge/learning.

## 2. Kontrak perilaku (explisit)

| Area | Kontrak |
|---|---|
| Group By | 1..n kolom; minimal satu wajib. Duplikat/nama kosong = error konfigurasi. |
| Urutan grup | **First-appearance** pada urutan baris input (bukan hash, bukan sort). Deterministik. |
| NULL group key | NULL adalah nilai key per kolom; `(East, NULL)` ≠ `(NULL, paid)` ≠ `(NULL, NULL)`. Kelompok NULL dilaporkan sebagai warning `aggregate.nullGroupKeys`. |
| `count(*)` | Menghitung **semua** baris grup, termasuk baris yang kolom ukurnya NULL. |
| `count(col)` | Menghitung baris dengan `col` **non-NULL**. `""` dihitung; NULL tidak. |
| `count distinct(col)` | Nilai non-NULL unik secara typed equality; NULL diabaikan; `""` adalah nilai. |
| `sum(col)` | Jumlah nilai non-NULL. Integer → integer (checked overflow); decimal → decimal. Tanpa nilai non-NULL → **NULL** (bukan 0). |
| `average(col)` | `sum / jumlah non-NULL`, selalu decimal. Tanpa nilai → **NULL**. |
| `min/max(col)` | Nilai ekstrem non-NULL dengan ordering tipe input (angka, tanggal, string). Tanpa nilai → **NULL**. Boolean ditolak (tidak ada ordering yang dikarang). |
| Input 0 baris | Output 0 baris (bukan baris global sintetis) + info `aggregate.emptyInput`. |
| Measure all-NULL | Info `aggregate.nullMeasure` per output measure yang NULL di semua grup. |
| Integer overflow | `ExecutionError.aggregateOverflow` → node failed (`aggregate.overflow`), **tidak** wraparound. |
| Tipe tidak didukung | `sum/avg` non-numerik dan `min/max` boolean = `invalidConfiguration` dengan pesan eksplisit. |

### Nama & tipe output

Kolom output = Group By (urutan konfigurasi) lalu measure (urutan konfigurasi).
Nama dasar: `count(*)` → `count`; lainnya `<prefix>_<kolom>` (`count_total`,
`count_distinct_status`, `sum_total`, `avg_total`, `min_when`, `max_qty`).
Tabrakan dengan kolom Group By atau measure sebelumnya mendapat suffix `_2`, `_3`, …
(contoh: Group By bernama `sum_total` → measure menjadi `sum_total_2`).
Tipe: count/count distinct → integer; sum(integer) → integer; sum(decimal) → decimal;
average → decimal; min/max → tipe input. Group By mempertahankan nama/tipe input.

Catatan presisi: decimal memakai `Double` (representasi decimal engine saat ini);
akumulasi mengikuti urutan input sehingga deterministik, tetapi bukan arbitrary
precision. Benchmark/precision policy tetap backlog P6 (lihat STATE).

## 3. Schema v3

- `ProjectSchema.current = 3`; `ProjectStore.schemaVersion` mengikuti.
- Tambahan format satu-satunya = case `Operation.aggregate`. Workflow v2 tidak
  memuat case tersebut sehingga decode/re-encode tidak berubah.
- Migrasi v2→v3 memakai jalur `ProjectStore.migrate` P4: backup sibling
  `.Package.dataprep.pre-migration-v2-<uuid>` disalin sebelum menulis ulang.
- Package v3 yang memuat aggregate sengaja tidak dapat dibaca build v2 (gagal bersih
  pada case operation yang tidak dikenal) — alasan bump versi.

## 4. Bukti tes (`bash scripts/verify.sh`, 2026-12-03)

**Hijau: build + `384 tests, 0 failures`** (baseline 356 + 28 baru).

| Suite | Tes baru | Fokus |
|---|---|---|
| `DomainTests/AggregatePlanTests` | 7 | urutan/nama/tipe, suffix tabrakan, aturan struktur, error kolom/tipe, round-trip Codable + shape JSON v3 (`count(*)` tanpa `column`). |
| `ExecutionTests/AggregateOperationTests` | 17 | count(*) vs count(col) vs count distinct, empty≠NULL, sum/avg/min/max + NULL, integer vs decimal, min/max string/tanggal, overflow, grup multi-kolom & NULL key, input kosong, suffix nama, determinisme dua run, error/validasi, cache invalidation oleh konfigurasi aggregate, kind mismatch. |
| `PersistenceTests/SchemaV3Tests` | 4 | `current == 3`, v2→v3 + backup byte-identik dengan workflow asli, v3 aggregate round-trip, v1→v3 langsung tetap jalan. |
| `WorkspaceUITests/WorkspaceModelTests` | assertion diperluas | Add Step **tidak** menawarkan `aggregate` (engine-only sampai P5-005); alasan perluasan assertion dicatat di STATE (A4). |

Fixture oracle dihitung tangan: 5 baris → 3 grup (East/West/NULL), mis.
`East = 10.5 + 5.5 = 16.0`, `West = 20.0 + 4.0 = 24.0`, grup NULL `total` = NULL.

## 5. UI placeholder (bukan fitur)

Tanpa menambah desain/token (node color mapping FROZEN 11 NodeKind):

- `aggregate` tidak muncul di menu Add Step;
- inspector aggregate menampilkan notice read-only, `buildOperation` = nil sehingga
  Apply tidak pernah menimpa operasi tersimpan;
- `expectedSchema` memakai `AggregatePlan` yang sama dengan engine;
- node aggregate dari project v3 tetap dapat dibuka/dijalankan; style visual
  menunggu `TASK-P5-DESIGN`/`TASK-P5-005`.

## 6. Residual (di luar card)

- Inspector/Add Step aggregate + visual token → `TASK-P5-005` (butuh FROZEN).
  Engine `preview` (`executeOperation`) dan `run` (DAG) sudah diuji; **Apply**
  (staging inspector) adalah langkah UI dan tidak ada di card engine ini.
- Unpivot → `TASK-P5-002`; Pivot tetap non-goal.
- Benchmark/1M-row + kebijakan presisi decimal → P6.
- Aggregate global tanpa Group By tidak didukung (kartu menyebut 1..n kolom).
