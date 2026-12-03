# P5-002 — Unpivot engine · evidence

> **Card:** `TASK-P5-002` (`docs/implementation/TASKS.md`) · **Baseline:** `7bb0af9`
> (P5-001 DONE) · **Tanggal:** 2026-12-03 · **Mode:** coding, engine only
> (UI `TASK-P5-005` remains blocked by `TASK-P5-DESIGN` FROZEN, C1).
> **Spek:** §4.7 (Pivot/Unpivot), §6.4 (type/null semantics), §5.5/§5.7
> (determinism/cache), §8.1 (schema/migration).

## 1. Scope yang dieksekusi

- `Domain.Operation.unpivot(columns:nameColumn:valueColumn:)` + `NodeKind.unpivot`
  (1 input) + `UnpivotPlan` (planner murni, tanpa DataFrame).
- `Execution.UnpivotExecutor` deterministik + diagnostik + cache signature.
- `ProjectSchema.current = 4` + migrasi v3→v4 dengan backup recoverable.
- **Tidak** dikerjakan: Pivot, JSON, learning UI, P5-004/005, benchmark 1M.

## 2. Kontrak perilaku (eksplisit)

| Area | Kontrak |
|---|---|
| Baris output | Satu baris per (baris input × kolom terpilih). Urutan: urutan baris input, lalu urutan kolom pada konfigurasi. Deterministik. |
| Kolom output | Semua kolom input yang **tidak** terpilih (identifier) di urutan aslinya, lalu `nameColumn`, lalu `valueColumn`. |
| Provenance | `nameColumn` memuat **nama kolom asal** (provenance kolom). Tidak ada kolom `_source` duplikat: nama kolom sudah menjadi provenance. Keputusan ini dicatat di planner dan di sini; jika owner menghendaki provenance baris tambahan, itu card/decisions terpisah. |
| NULL / empty | `NULL` tetap `NULL`; `""` tetap `""`; keduanya tidak pernah disamakan. |
| Tipe value | Semua kolom terpilih bertipe sama → tipe itu dipertahankan (string/integer/decimal/boolean/date/datetime). Tipe bentrok → kolom value menjadi **string** + warning `unpivot.mixedTypes`; render deterministik via `ExecutionValueCodec.render` (tanggal ISO 8601 UTC, boolean `true`/`false`, desimal tanpa locale). Bukan konversi lossy diam. |
| Nama kolom | `nameColumn`/`valueColumn` unik terhadap seluruh kolom input dan satu sama lain; tabrakan mendapat suffix `_2`, `_3`, … (dokumentasi di planner). Nama kosong/identik/duplikat kolom = error konfigurasi. |
| Input kosong | 0 baris input → 0 baris output dengan schema lengkap + info `unpivot.emptyInput`. |
| Kolom hilang | Error `columnNotFound` (bukan baris kosong diam-diam). |
| Ringkasan | `inputRows`, `inputColumns`, `outputRows` (rows × selected), `rowsAdded` = output − input. |
| Cache | Signature dari canonical JSON operation; perubahan konfigurasi menginvalidasi node + downstream (tes). |

## 3. Schema v4

- `ProjectSchema.current = 4`; `ProjectStore.schemaVersion` mengikuti.
- Perubahan format = penambahan case `Operation.unpivot` (aditif). Workflow v3 —
  termasuk yang berisi `aggregate` — decode/re-encode tanpa perubahan.
- Migrasi v3→v4 memakai jalur P4: backup sibling
  `.Package.dataprep.pre-migration-v3-<uuid>` disalin sebelum menulis ulang.
- Package v4 yang memuat unpivot sengaja tidak dapat dibaca build v3 (gagal bersih
  pada case operation tak dikenal) — alasan bump versi.

## 4. Bukti tes (`bash scripts/verify.sh`, 2026-12-03)

**Hijau: build + `407 tests, 0 failures`** (baseline P5-001 384 + 23 baru).

| Suite | Tes baru | Fokus |
|---|---|---|
| `DomainTests/UnpivotPlanTests` | 9 | urutan identifier/name/value, suffix tabrakan, fallback string, aturan struktur, kolom hilang, round-trip Codable + shape JSON v4. |
| `ExecutionTests/UnpivotOperationTests` | 11 | urutan baris/kolom, NULL vs `""`, tipe seragam vs campuran, suffix nama, input kosong, summary, determinisme dua run, error/validasi, cache invalidation, kind mismatch. |
| `PersistenceTests/SchemaV4Tests` | 3 | `current == 4`, round-trip unpivot v4, aggregate+unpivot dalam satu package v4. |
| `PersistenceTests/SchemaV3Tests` (diperbarui) | 0 baru | Regresi v3: package v3 berisi aggregate tetap terbuka sebagai v4 + backup `pre-migration-v3` byte-identik; v1/v2→v4 tetap jalan. Perubahan ekspektasi versi adalah konsekuensi bump (A4 dicatat di file). |

Fixture oracle dihitung tangan: 2 baris × 2 kolom terpilih = 4 baris output;
nama kolom asal dan urutan baris diperiksa eksplisit.

## 5. UI placeholder (bukan fitur)

Tanpa menambah desain/token (node color mapping FROZEN 11 NodeKind):

- `unpivot` tidak muncul di menu Add Step;
- inspector unpivot menampilkan notice read-only; `buildOperation` = nil sehingga
  Apply tidak pernah menimpa operasi tersimpan;
- `expectedSchema` memakai `UnpivotPlan` yang sama dengan engine;
- node unpivot dari project v4 tetap dapat dibuka/dijalankan; style visual
  menunggu `TASK-P5-DESIGN`/`TASK-P5-005`.

## 6. Residual (di luar card)

- Inspector/Add Step unpivot + visual token → `TASK-P5-005` (butuh FROZEN).
  Engine `preview` (`executeOperation`) dan `run` (DAG) sudah diuji; **Apply**
  adalah langkah UI dan tidak ada di card engine ini.
- Provenance baris tambahan (jika dibutuhkan) = keputusan owner, bukan asumsi.
- Pivot tetap non-goal sampai Unpivot tervalidasi di gate P5.
- Benchmark/1M-row (rows × selected bisa membesar) → P6.
