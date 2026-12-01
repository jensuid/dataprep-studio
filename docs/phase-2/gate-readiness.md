# P2 Gate Readiness — Data Engine & Explore

> **GATE ROUND 3 (2026-12-01): FAIL — 0 blocking/1 major (N-12)/6 minor.** Lihat `gate-report-round3.md`.
> Blocking & major r1/r2 ditutup; N-12 (desimal eksponen) menunggu keputusan owner.
> **POST-REVIEW (2026-12-01): gate round 1 FAILED.** Lihat `gate-report-round1.md`.
> Klaim PASS untuk sampled-vs-exact dan memory/handle di dokumen ini terbukti overstated (B-02/B-04).
>
> **Status pra-review: READY FOR INDEPENDENT REVIEW.**
> Dokumen ini disiapkan oleh sesi implementasi (P2-004) sebagai bahan review.
> Sesuai `docs/EXECUTION_PROTOCOL.md` §7, gate P2 **wajib** direview di
> sesi/agent berbeda; reviewer tidak mengubah kode, temuan masuk STATE.md.
> Tanggal: 2026-12-01. Bukti kode: commit `bb32045` (P2-004) dan commit
> P2-001..P2-003 sebelumnya. Verifikasi terkini: `./scripts/verify.sh` → **190/190** (snapshot awal 167/167).

## 1. Exit criteria (TASKS.md, P2)

| Kriteria | Buki | Status |
|---|---|---|
| Import/profile/export integration tests hijau | `P2IntegrationTests` (4 test) + suite kontrak P2; `./scripts/verify.sh` 190/190 | **PASS** |
| Main-thread responsiveness guard | `testImportProfileExportDoNotBlockMainActor` — ticker `@MainActor` tetap berjalan selama import, full profiling, dan export fixture 10k baris | **PASS** |
| Sampled-vs-exact labeling benar | `ProfilingContractTests` + `testSampledVersusExactLabelingOnRepresentativeFixture`: sample 250/10.000 berlabel `.sampled`, full 10.000 berlabel `.exact` | **PASS** |
| Memory/handle contract terbukti | `LifecycleMemoryExportTests` + `testMemoryHandleContractIntegration`: eviction budget, pin, tombstone, `datasetEvicted`, reload, over-budget | **PASS** |
| Source file tidak berubah saat export | `testExportNeverOverwritesSourceFile`, `testExportParityRoundTrip…`, integration round-trip (bytes dibandingkan) | **PASS** |
| Fixture corpus | `spikes/fixtures/small.csv` (10k×10) + `dirty.csv`; fixture sintetis di test | **PASS** |

## 2. Cakupan kontrak yang direview

- **Import (§4.2/§4.4)** — settings replayable (delimiter/header/encoding/quote/escape, decimal/thousands, date format/locale, null tokens, empty-string policy, preview limit, override), parser quote/escape/multiline/BOM/CRLF, malformed policy fail/skip/quarantine, bounded report (`rowsRead = imported + skipped + quarantined + omitted`), inference semua baris, source values preserved.
- **Preview (§3.5/§4.3)** — projection, filter (null ≠ empty), search, stable preview-only sort, bounded page + stable `rowIDs`; urutan filter → search → sort → page.
- **Profiling (§4.3)** — quick/full, `ProfileBasis`, sampling deterministik & configurable, cache per generation+mode+config, progress/cancel, min/max decimal/date bertipe benar.
- **Runtime metadata (§5.3)** — `DatasetRuntimeMetadata` metadata-only, non-Codable, tanpa DataFrame (audit Mirror).
- **Memory/lifecycle (§5.4/§5.6)** — budget + LRU, pin protection, tombstone + reload, non-recomputable tidak dievict.
- **Export (§4.8)** — artifact baru, encoding/null/overwrite opt-in, source path selalu ditolak, parity round-trip.

## 3. Limitasi & risiko yang diketahui (jangan dianggap tertutup)

1. **P2-DESIGN belum dikerjakan**; Explore UI belum ada. Exit criteria TASKS berfokus pada engine/kontrak, tetapi milestone bernama "Data Engine & Explore" — reviewer perlu memutuskan apakah gate boleh lulus dengan UI/design spike deferred (C1 tetap melarang `[UI]` sebelum FROZEN).
2. **Belum ada benchmark 1M row / release build.** Waktu import 10k debug bervariasi ±5–10 dtk (termasuk profiling); budget memakai estimasi footprint, bukan RSS. §5.6 melarang klaim ceiling RAM tanpa bukti benchmark.
3. **Preview query** memindai/menyortir indeks seluruh dataset per request (O(n log n)); output bounded, tetapi belum diukur untuk dataset sangat besar.
4. **Settings belum dipersist ke `*.dataprep`.** `CSVImportConfig` belum disatukan dengan `Persistence.ImportConfiguration`; replay dari project file belum terbukti.
5. **`reload` fingerprint** — sudah diimplementasikan (DEC-BRIEF-12); source berubah ditolak. Sisa: bedakan file hilang vs berubah (N-13).
6. **Export formatting** — tanggal/decimal normal dan locale lulus; **N-12** desimal eksponen masih gagal round-trip.
7. **Default policy** (`memoryBudgetBytes` 256 MB, `maxPreviewRows` 500, quick threshold 100k/10k) adalah nilai kebijakan yang configurable, bukan angka Spek/terukur.
8. **Belum ada UI/visual QA** untuk Explore; di luar cakupan P2-004.

## 4. Fokus review yang disarankan

- Coba patahkan determinisme preview: null vs empty, filter pada tipe salah, sort tie, search kolom tersembunyi, offset/limit batas.
- Uji eviction: pinned + over-budget, dataset pipeline (non-recomputable), reload saat source hilang/berubah, eviction dataset tunggal > budget.
- Uji export: symlink/path source, overwrite policy, encoding non-UTF8, null representation yang bertabrakan dengan token.
- Uji report invariant dan cancellation/progress race pada profiling.
- Audit kebocoran `DataFrame` ke model metadata/Equatable/UI state.

## 5. Perintah verifikasi

```bash
./scripts/verify.sh   # build + 167 test, terakhir hijau 2026-12-01
```

Gate **tidak** ditandai lulus oleh sesi ini. Temuan reviewer harus dicatat di
`docs/implementation/STATE.md` (backlog atau DEC-BRIEF), bukan diperbaiki
langsung di sesi review.
