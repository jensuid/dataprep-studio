# P5-003 — Learning domain + quality hints · evidence

> **Card:** `TASK-P5-003` (`docs/implementation/TASKS.md`) · **Baseline:** `0db84e5`
> (P5-001 + P5-002 DONE, schema v4, verify 407/407; `TASK-P5-DESIGN` spike exists but
> is **NOT FROZEN**) · **Tanggal:** 2026-12-03 · **Mode:** coding, model/domain only.
> **Spek:** §7.1 (quality diagnostics), §7.2 (statistical basis), §7.3 (Learner Mode),
> §3.4 (inspector), §3.8 (reopenable diagnostics), §4.7 (Aggregate/Unpivot).
> **Design reference:** `docs/design/p5/README.md` Q6/Q7/Q8, `flow.md` §4–§5,
> `state-inventory.md` ST-34…ST-41. Design files were read, not modified.
> **Non-goals:** UI (P5-004/005), guided challenges (P5-006), persistence of learning
> progress, AI/network, Pivot, auto-apply.

## 1. Scope yang dieksekusi

- Target baru `Sources/Learning/` (produksi) + `Tests/LearningTests/` + entri `Package.swift`.
  Target produksi **hanya bergantung pada `Domain`**; tidak mengimpor SwiftUI/DataEngine/Execution.
  Test target boleh memakai `Execution`/`DataEngine`/`Persistence` untuk memvalidasi konten/hint
  terhadap engine nyata.
- **Content model** `ConceptCard`: id stabil, `kind`, title, ringkasan 1 baris, what, why,
  before→after + caption, caution, learn-more (`title`, `reference`, `body`), perkiraan waktu baca,
  flag generic fallback. Konten khusus untuk `NodeKind.aggregate` + `.unpivot`; fallback generik
  per-kind untuk kind lain.
- **Quality hint** `QualityHint` + `QualityDiagnostic` (snapshot code/severity/message/column/
  node/basis) + `QualityHintMapper` untuk enam kode engine P5 + fallback eksplisit untuk kode tak
  dikenal. `basis` = `exact | sampled | heuristic` dengan label teks eksplisit.
- **LearningState** session-only (Q7): learner mode ON/OFF (default OFF, Q6), dismissed concept
  card IDs, dismissed hint IDs, reopen card/hint. Dismiss/reopen idempotent dan deterministik.
- **Tidak** ada perubahan `Operation`, graph, engine, `ProjectSnapshot`, `ProjectManifest`, atau
  `ProjectSchema` — schema tetap **4**.
- **Tidak** ada perubahan `docs/design/`, token, UI, snapshot, atau app target.

## 2. Kontrak content (`Sources/Learning/ConceptCard.swift`)

| Field | Kontrak |
|---|---|
| `id` | Stabil per kind: `concept.aggregate`, `concept.unpivot`, `concept.generic.<kind>`. Dipakai `LearningState`. |
| `kind` | Kind yang dijelaskan; lookup per-kind bersifat total. |
| `summary` | Satu baris untuk card collapsed. |
| `what` / `why` | Penjelasan singkat (English, konsisten copy deck); what+why ≤ 90 kata (design D3). |
| `beforeAfter` | Ilustrasi statis dari fixture Phase 0 (bukan hasil run engine), + caption yang menyebut contoh. |
| `caution` | Aturan final engine: NULL/tipe/overflow/provenance seperti di bawah. |
| `learnMore` | Judul + anchor dokumen lokal + body. **Tidak ada network call.** |
| `estimatedReadSeconds` | Perkiraan waktu baca; label `"40 sec"` (aggregate/unpivot), `"20 sec"` (generic). |

**Aggregate** memakai kontrak final `docs/phase-5/p5-001-aggregate.md` §2: `count(*)` menghitung
semua baris; `count(column)` hanya non-NULL dan `""` dihitung; `count distinct` mengabaikan NULL;
`sum/avg/min/max` mengabaikan NULL dan **NULL, bukan 0**, bila tidak ada nilai; NULL adalah group
key tersendiri; integer overflow gagal, tidak wraparound.
**Unpivot** memakai kontrak final `docs/phase-5/p5-002-unpivot.md` §2: satu baris output per
(input-row × selected-column); kolom tidak terpilih dipertahankan sebagai identifier; tipe bentrok
→ seluruh `value` menjadi `string` + warning (bukan cast lossy); `NULL` ≠ `""`; `name` = provenance
nama kolom asal dan tidak ada `_source` tambahan.

**Anti-drift:** `ConceptCardCatalog.conceptCard(for: Operation)` memakai switch **exhaustive** atas
seluruh case `Operation` di `ConceptCardCatalog.kind(for:)`. Menambah case `Operation` baru akan
menggagalkan build `Learning` sampai mapping/kontennya ditinjau — konten tidak bisa diam-diam
ketinggalan. Test juga memetakan setiap case `Operation` ke kind/card yang sama.

## 3. Kontrak quality hint (`Sources/Learning/QualityHint.swift`)

`QualityDiagnostic` adalah snapshot read-only di boundary UI (ExecutionDiagnostic/GraphIssue tidak
diimpor target produksi). Field: `diagnosticID?`, `code`, `severity`, `message`, `column?`,
`nodeID?`, `basis`, `basisDetail?`.

| Kode engine (final) | Severity | Inti hint |
|---|---|---|
| `aggregate.emptyInput` | info | 0 baris input → 0 baris output; tidak ada baris global sintetis. |
| `aggregate.nullGroupKeys` | warning | NULL adalah group key tersendiri; baris tidak dibuang. |
| `aggregate.nullMeasure` | info | measure tanpa nilai non-NULL = NULL, bukan 0. |
| `aggregate.overflow` | error (GraphIssue) | integer sum melewati batas; step gagal, tidak wraparound; saran convert decimal. |
| `unpivot.mixedTypes` | warning | seluruh value column menjadi string; fallback eksplisit, bukan lossy. |
| `unpivot.emptyInput` | info | 0 baris input → 0 baris output; tidak ada baris sintetis. |

- **Unknown code**: `isFallback == true`, title `Issue in this step`; `code`, `severity`, `message`,
  `column`, `basis` dipertahankan apa adanya. Isu tidak pernah ditelan/dibuang.
- **Basis label** selalu teks (§7.2): `Basis: exact scan` · `Basis: sampled (2,000 rows)` ·
  `Basis: heuristic` (fallback `Basis: sampled scan` bila detail tidak ada).
- **Identity**: id = `hint/<source diagnostic id>` bila ada, selain itu `hint/<node>/<code>/<column>`.
  Dua diagnostic berbeda pada node yang sama (mis. dua measure `aggregate.nullMeasure`) tetap unik.
- **Read-only**: mapper tidak menerima `Operation`, tidak memanggil engine, tidak punya API mutasi.
  Test membandingkan nilai + JSON `Operation`/`WorkflowDocument` sebelum/sesudah mapping dan dismiss.

## 4. Kontrak state (`Sources/Learning/LearningState.swift`)

| Aksi | Kontrak |
|---|---|
| `init` | Learner Mode default **OFF** (Q6); set dismissal dinormalisasi (id kosong dibuang). |
| `setLearnerModeEnabled` | Mengembalikan `true` hanya bila berubah; tidak menghapus dismissal. |
| `dismissConceptCard(id:)` / `dismissHint(id:)` | Idempotent; `true` hanya saat id baru masuk; id kosong no-op. |
| `reopenConceptCard(id:)` / `reopenHint(id:)` | Idempotent; `true` hanya saat dismissal dihapus; tidak mengubah mode. |
| `isConceptCardVisible` / `isHintVisible` | Gate auto-presentasi: mode ON **dan** tidak dismissed. Jalur eksplisit `Learn` (mode OFF) adalah keputusan view, bukan state domain. |
| Persistensi | **Tidak Codable**, tidak masuk `ProjectSnapshot`/manifest/recovery. Dismiss hilang saat relaunch (Q7). |
| Determinisme | Value type `Hashable/Sendable`, storage `Set`, tidak ada waktu/urutan eksternal. Dismiss/reopen berulang menghasilkan nilai yang sama. |

## 5. Bukti tes (`bash scripts/verify.sh`, 2026-12-03)

**Hijau: build + `434 tests, 0 failures`** (baseline 407 + **27 baru**).

| Suite (baru) | Tes | Fokus |
|---|---|---|
| `LearningTests/ConceptCardTests` | 5 | total lookup semua `NodeKind` + id unik/kind-specific; aturan kunci aggregate (`count(*)`, `count(column)`, NULL, not 0, overflow); aturan unpivot (`string`, `NULL`≠`""`, provenance, kept identifiers); generic tidak mengklaim semantik aggregate/unpivot; semua case `Operation` memetakan ke card/kind benar. |
| `LearningTests/QualityHintTests` | 6 | tabel enam kode + title/kop; fallback unknown code tanpa menelan code/message/severity; label basis exact/sampled/heuristic; identity stabil & node-scoped; urutan hint; operation/workflow tidak berubah setelah mapping + dismiss. |
| `LearningTests/LearningStateTests` | 6 | default OFF + gate card/hint; dismiss/reopen card idempotent; dismiss/reopen hint idempotent; dismissal tetap saat mode toggle; independensi dismissal + equality deterministik; normalisasi id kosong. |
| `LearningTests/LearningSemanticsTests` | 6 | **engine nyata**: fixture aggregate menghasilkan `aggregate.nullGroupKeys` (warning) + `aggregate.nullMeasure` (info) → map hint (code/severity/basis `exact`); `aggregate.emptyInput`; overflow lewat GraphIssue `aggregate.overflow` (error); unpivot campuran tipe menghasilkan `unpivot.mixedTypes` + value `string`, NULL ≠ `""`; `unpivot.emptyInput`; error engine `operation.columnNotFound` jatuh ke fallback. |
| `LearningTests/LearningBoundaryTests` | 4 | `ProjectSchema.current == 4`; `ProjectSnapshot`/manifest/workflow shape tetap; JSON project tidak memuat kosakata learning; snapshot berisi aggregate+unpivot round-trip; tipe Learning **bukan** `Codable` (runtime check), tipe project tetap Codable; dismissal hilang saat relaunch (Q7). |

Fixture oracle dihitung tangan: aggregate 5 baris → 3 grup (East/West/NULL), `count` = `[2,2,1]`,
`count(total)` = `[2,2,0]`; unpivot 2 baris × 3 kolom terpilih → 6 baris, value
`["7","1.5","",nil,"2.5","x"]`.

## 6. Boundary & non-persistence

- `Package.swift`: `.target(name: "Learning", dependencies: ["Domain"])`;
  `.testTarget(name: "LearningTests", dependencies: ["Learning","Domain","Persistence","Execution","DataEngine"])`.
  Tidak ada produk/app dependency baru; target UI belum memakai Learning (P5-004).
- Schema **tetap 4**; tidak ada case `Operation`/field project baru; tidak ada migrasi baru.
- Tidak ada file `docs/design/`, `Sources/*UI*`, token, snapshot, atau app yang disentuh.
- Tidak ada `git add`/commit (sesuai instruksi root).

## 7. Residual (di luar card)

- **UI P5-004/005** belum dibuka (menunggu `TASK-P5-DESIGN` FROZEN, C1): belum ada panel/card/hint
  view, Add Step aggregate/unpivot, atau AX/visual evidence.
- Q6/Q7 (default learner OFF, dismissal session-only) dipakai sebagai default domain mengikuti
  spike P5-DESIGN; spike **belum FROZEN**, jadi ratifikasi owner masih berlaku. Q8 (card collapsed)
  adalah perilaku presentasi UI P5-004, bukan state domain; default hanya di `LearningState`/content.
- Hint untuk kode non-P5 (mis. `filter.nullKeys`, `join.manyToMany`, `typeConversion.failures`)
  sengaja memakai fallback generik; copy khusus dapat ditambah saat P5-004 atau card learning
  lanjutan tanpa mengubah kontrak mapper.
- `basis` `sampled`/`heuristic` belum dipakai engine P5 saat ini (diagnostik P5-001/002 adalah
  exact scan); enum tersedia untuk diagnostic masa depan dan diuji labelnya.
- Guided challenges (P5-006), progress/analytics, AI hints, dan Pivot tetap non-goal.
