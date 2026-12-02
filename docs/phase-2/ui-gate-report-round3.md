# Gate UI P2 (round 3) — keputusan konsolidasi

- **Tanggal:** 2026-12-02 (Asia/Jakarta)
- **Card:** TASK-P2-005 `[UI]` Explore · **Milestone:** P2 — Data Engine & Explore
- **Baseline:** `ffd7339` (REM-6; memuat REM-5 setelah history rewrite) + ledger `8984ff1` di atas `05a2dad`
- **Reviewer independen (§7, sesi berbeda, read-only):**
  - visual/UX/a11y: `gate-visual` → `ui-gate-report-round3-visual.md` — **PASS-WITH-CAVEATS**
  - contract/security: `gate-contract` → `ui-gate-report-round3-contract.md` — **PASS-WITH-CAVEATS**
- **Bukti verifikasi:** `./scripts/verify.sh` **exit 0, 245/245** (41 UI test); 33 PNG
  (`docs/phase-2/ui-evidence/`); `git diff a82a543..HEAD -- docs/design` kosong; tidak ada file
  build yang terlacak; 41 test UI (+254/-0 baris, tidak ada test lama yang dilemahkan).
- **Keputusan reviewer:** 0 blocking / 0 major. **Gate dapat ditutup PASS-WITH-CAVEATS setelah
  ratifikasi owner.**

## 1. Riwayat gate

| Round | Verdict | Blocking/major | Tindak lanjut |
|---|---|---|---|
| 1 | **FAIL** | visual 2B/6M, contract 0B/5M | TASK-P2-REM-5 |
| 2 | **FAIL** | visual 1B baru (folder destination data-loss), 2M; contract 2M (evicted reset, build tree) | TASK-P2-REM-6 |
| 3 | **PASS-WITH-CAVEATS** | 0/0 | Ratifikasi owner + close-out |

## 2. Exit criteria

| Kriteria | Status | Bukti |
|---|---|---|
| App target + shell; golden path import→preview→profile→export | PASS | `DataPrepApp`/`ExploreUI`; shell geometry 52/240/718/320 @1280, 52/240/538/320 @1100; screenshot 03–06 |
| P0/P1 state inventory terimplementasi | PASS | 01,03,11–15,18,20–30; quarantine 25, `""` 26, diagnostics empty 27, over-budget 28, reload running 29, write failure 30 |
| Tanpa DataFrame di view/state; pin/evict/reload | PASS | Mirror/handle tests; non-active reload isolation; auto-eviction visible; 33 tests contract probes |
| Null/empty/invalid; sampled≠exact; source safety | PASS | 03/07/26; 08/09; 22/23/24/30; source bytes unchanged |
| A11y A1–A12 | PASS dengan caveat P4 | `a11y-checklist.md`; live VoiceOver/key-window focus → P4 (F-21) |
| Export safety (folder/overwrite/source) | PASS | folder ditolak UI+engine (test), overwrite 2 langkah, source never written |
| `verify.sh` hijau; evidence; ledger; design untouched | PASS | 245/245; 33 PNG; design diff kosong; 0 build files |

## 3. Caveat yang perlu diratifikasi owner

| # | Caveat | Dampak | Rekomendasi |
|---|---|---|---|
| C-01 | **Delta engine post-`p2-engine-gate`**: `Sources/DataEngine/DataEngine.swift` +5 baris (menolak destination direktori sebelum overwrite). Test regresinya ada di `ExploreUITests`, bukan `Tests/DataEngineTests`. | Menutup data-loss export; tidak mengubah perilaku lain; suite engine tetap hijau. | Ratifikasi sebagai security fix engine; catat di decision log / engine backlog. |
| C-02 | `CSVExport.export` level rendah tetap tanpa guard direktori; TOCTOU check→`replaceItemAt` masih ada (engine-owned, pre-existing). | Hanya relevan bagi pemakai API internal langsung; UI+`DataEngine` aman. | Masuk engine backlog (P4/P6), bukan blocker UI. |
| C-03 | Minor UI/polish: invalid cell menampilkan original (bukan `⚠ n/a`), format desimal sel dari engine (`1999.85`/`0.1`), `page.limit` tidak dipakai, late import-preview token guard, sidebar Reload pada tombstone changed/missing, announcement evict/import belum lengkap, cancel focus target, reload `isActive` race, test M-04/error-focus belum ada. | Tidak memengaruhi kejujuran data/keamanan alur utama. | Backlog P4; jangan hard-code di view. |
| C-04 | F-21: live VoiceOver (3 sel, progress, banner actions) + screenshot focus key-window + Reduce Motion runtime belum direkam (headless). | Kontrak a11y struktural sudah ada + diuji. | P4 accessibility pass. |

## 4. Rekomendasi close-out

1. Owner meratifikasi C-01..C-04 (C-01 wajib tercatat).
2. Buat tag gate UI (usulan: `p2-ui-gate`).
3. Catat caveat di STATE/TASKS/decision log; buka backlog engine (C-02) dan P4 (C-03/C-04).
4. **P3 boleh dimulai** setelah ratifikasi; tidak ada blocker/major produk tersisa.

> **Status: PASS-WITH-CAVEATS — rekomendasi reviewer; menunggu ratifikasi owner.**
