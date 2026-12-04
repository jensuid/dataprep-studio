# Gate P5 — Learning & Extended Transformations — laporan konsolidasi

> **Tanggal:** 2026-12-04 · **Baseline yang direview:** `5ba62bc` (P5-006/007).
> **Remediasi:** diterapkan setelah review (commit gate-remediation pada hari yang
> sama); laporan reviewer asli tetap apa adanya di dua lampiran.
> **Owner visual sign-off:** 12/12 frame PASS (2026-12-04,
> `docs/phase-5/gate-visual-signoff.md`), statis/PNG; runtime native deferred
> karena `HANG-1`.
> **Reviewer independen §7:** dua agent/sesi berbeda — contract/engine
> (`docs/phase-5/gate-report-p5-contract.md`) dan UI/visual/a11y
> (`docs/phase-5/gate-report-p5-visual.md`). Keduanya read-only, tidak
> mengubah kode/commit. Laporan ini dikonsolidasikan oleh lead setelah
> remediasi; temuan asli tidak dihapus.
>
> **Scope:** TASK-P5-001…P5-007 (aggregate, unpivot, learning domain/UI,
> reshape UI, guided challenges, right/full join) + schema v5 + source safety.
> **P5-008 (JSON) OUT OF SCOPE** — DEC-BRIEF-22 sudah diputuskan owner
> 2026-12-04 tetapi implementasinya sesi terpisah dan akan menaikkan schema ke
> v6.

## Verdict: **PASS-WITH-CAVEATS — CLOSED 2026-12-04, tag `p5-gate`**

- **0 blocking** dari kedua reviewer.
- **3 major contract + 4 major visual** semuanya **FIXED** dalam remediasi.
- **Minor** yang tidak menutup kontrak/keselamatan diterima sebagai caveat di
  §5; tidak ada major yang dibiarkan terbuka.
- **497/497** tes hijau (`bash scripts/verify.sh`, exit 0), a11y native
  **899 AX / 98 identified / PASS**, packaging **PASS**.
- **Owner meratifikasi PASS-WITH-CAVEATS dan tag `p5-gate` dibuat** (2026-12-04); P5 ditutup.

## 1. Metode & batas

| Reviewer | Fokus | Bukti |
|---|---|---|
| `gate-contract` | engine aggregate/unpivot/join, validator output-only, fixture, schema v5/migrasi, source safety, klaim card | `bash scripts/verify.sh` (493/493 pada HEAD awal), kode + tes + fixture dihitung ulang |
| `gate-visual` | tray/panel, join selector/copy/stats, state coverage, keyboard/AX, evidence | OCR Vision 14 frame + piksel border/luminance, `sips`, `ax-tree.json`, kode |

**Batas visual:** reviewer visual tidak punya image input; tidak ada PNG yang
"dilihat". Kontras estetika, focus ring runtime, audio VoiceOver, Tab alert
native, dan sel NULL di Preview tidak dapat diverifikasi visual. Temuan visual
berbasis OCR/piksel/AX/kode dan sudah dicocokkan ke string sumber.

## 2. Temuan contract → remediasi

| ID | Temuan | Status | Bukti perbaikan |
|---|---|---|---|
| C-M1 | Cache-hit menghapus `NodeExecutionResult.joinKind` (`withCacheMarker`), sehingga Run right/full kedua jatuh ke grid inner 7 baris dan copy generik | **FIXED** | `withCacheMarker` menyalin `joinKind`; `JoinSliceTests.testFixtureJoinCounts…` menjalankan ulang dan mengassert `isCached`, `joinKind == .right`, 180/27 |
| C-M2 | C1: 976 duplikat malformed; import `.skip` membuat 19.024 baris dan dedupe no-op; hint “976 ids” salah (927 id berulang) | **FIXED (owner GATE-P5-C1)** | Loader menulis 976 baris malformed menjadi 5 kolom (nilai sama) → **20.000 baris valid**, import `.fail`, dedupe benar-benar menghapus 976; hint 2 “976 rows repeat…” diubah dengan persetujuan owner; tes baru `testRetailChallengeFailsWithoutDedupe` + 20.000/19.024 parity |
| C-M3 | Copy full join menampilkan persamaan salah pada many-to-many; tidak ada copy all-NULL untuk full | **FIXED** | `JoinKindCopy` diekstrak + diuji: full C2 tetap “153 matched + 247 left-only + 27 right-only = 427 rows”; many-to-many memakai fallback “Duplicate keys can expand…” tanpa angka salah; all-NULL ditambahkan untuk full |
| C-m1 | C3 12×14 vs prosa 3 identifier | **RATIFIED (owner GATE-P5-C3)** | 12×14 + `expense_id, team` otoritatif; 144×4 → 12×3; total 76.458,22 |
| C-m2 | `SchemaV4Tests` tidak lagi menguji package v4 | **FIXED** | Manifest `schemaVersion: 4` eksplisit; test migrasi v4→v5 + backup |
| C-m3 | Klaim backup “byte-identik” hanya workflow | **FIXED** | Assert `manifest.json` + `sources.json` + `workflow.json` backup identik |
| C-m4 | `allNullCounts` tidak membuktikan baris yang sama | **FIXED** | Assertion baru `rowsAllNull(columns: 7, expected: 247)` dipakai bersama per-column check |
| C-m5 | Komentar `dirtyConfig` salah | **FIXED** | Komentar repair + `.fail` |
| C-m6 | Order-independence tidak punya negative control | **FIXED** | `testRetailChallengeFailsWithoutDedupe` (20.000 baris gagal) |

## 3. Temuan visual/a11y → remediasi

| ID | Temuan | Status | Bukti perbaikan |
|---|---|---|---|
| V-M1 | Expanded tray 313 px = 44,7 % di 1100×700 (batas 40 %) | **FIXED** | `activeBodyHeight = 280 − 32 − 1 = 247`; total tray 280 px = 40,0 %; frame `12-passed-1100x700` diregenerasi |
| V-M2 | Empty picker menampilkan `Not checked`, `Hints (0 of 0)`, Change/Reset/Collapse | **FIXED** | Empty header hanya title + `3 curated challenges` + Close; status/hints/Change/Reset/Collapse hanya saat challenge aktif; frame `01/02/03` |
| V-M3 | Fokus tidak kembali ke flag entry / tidak pindah ke tray saat buka | **FIXED** | `challengeFocusRequest` + `@FocusState` flag; `challengeOpenFocusRequest` + fokus header (`hints`/`close`); `ChallengeSliceTests` mengassert token buka/tutup |
| V-M4 | Tidak ada frame Start-confirmation/Result-changed; copy recheck parafrase; AX audit hanya passed | **FIXED (alert AX = caveat)** | Frame `21-start-confirmation`, `13-result-changed`; copy menjadi `Result changed during the check. Check again.`; audit punya ready + passed pass (`Check result` dan `Next challenge`/`Check again`) |
| V-m1 | `⌘⇧G` hanya membuka | **FIXED** | Menu memanggil `toggleChallengePanel()` |
| V-m2 | Tooltip flag menyimpang | **FIXED** | `Practise on a curated dataset (⌘⇧G)` |
| V-m3 | AX value flag tidak `closed/open` | **FIXED** | Value memperhitungkan `isOpen` |
| V-m4 | Collapsed header memuat progress/Reset | **FIXED** | Progress/Reset hanya expanded |
| V-m5 | Help `Check result` hilang | **FIXED** | `.help` + `.accessibilityHint` copy FROZEN |
| V-m6 | Passed menampilkan tiga aksi | **FIXED** | Passed: primary Next/Finish + secondary Check again; `Check result` hanya state lain |
| V-m7 | AX join label “Join type, Join type” | **FIXED** | Picker label kosong + `.accessibilityLabel("Join type")`; AX desc “Join type” |
| V-m9 | Announcement load-failure tidak assertive | **FIXED** | `AccessibilityAnnouncer.announceAssertive` (`.high`) untuk load error |
| V-m10 | 1100 tetap 3 kolom | **FIXED** | `GeometryReader`: <1180 → 2 kolom + hints full-width |
| V-m12 | C1 tidak pernah aktif; “All hints shown” tidak ada frame | **FIXED** | Frame `22-ready-c1` (20.000 baris) + `07b-all-hints` |
| V-m14 | Angka AX README stale | **FIXED** | `ui-evidence/README.md` mencatat regenerasi 899/98 |
| V-m15 | p5-006 §5 hanya 18 dari 20 PNG | **FIXED** | §5 sekarang 24 PNG lengkap |
| V-m17 | Config right/full memakai kalimat NULL-key lama | **FIXED** | Config memakai versi sisi untuk right/full; Diagnostics tetap |
| V-m19 | Label header AX tidak sesuai plan | **FIXED (sebagian)** | Label header memuat challenge/progress/title; label agregat check list tetap minor |

## 4. Verifikasi akhir

| Bukti | Hasil |
|---|---|
| Owner visual sign-off | **12/12 PASS** (`gate-visual-signoff.md`); Frame 12 copy note = tidak diverifikasi independen |
| `bash scripts/verify.sh` | **497/497**, 0 failure, exit 0 |
| Tes baru | 38 (P5-006: 11 validator + 8 lifecycle; P5-007: 9 engine + 4 persistence + 4 UI; HANG-1: 2 regressions) |
| A11y native | **899 AX nodes / 98 identified / PASS** (Join, Aggregate, Unpivot, Learning, Challenge ready, Challenge passed, sheet) |
| Evidence | **24 PNG** challenges + **11 PNG** join + 18 learning + 25 reshape + a11y tree/report |
| Packaging | `bash scripts/build-app.sh --keep` **PASS**; self-check project v5; bundled a11y PASS |
| Source safety | Tidak ada perubahan/regresi; join tidak menulis source; export tetap file baru |
| Schema | v5; v4→v5 migrasi + backup sibling; v4 inner/left/aggregate/unpivot terbuka; v5 round-trip right/full |

## 5. Caveat yang diterima

1. **Visual reviewer model tanpa image input.** Reviewer model memakai OCR/
   piksel/AX/kode; owner kemudian melakukan sign-off statis pada 12 frame
   (**12/12 PASS**, `gate-visual-signoff.md`). Kontras estetika, focus ring,
   audio VoiceOver, dan Tab-trap alert native tetap tidak diverifikasi visual.
2. **Native alert Start/Reset** hanya diuji lewat replica evidence; Tab-trap dan
   focus-return alert native tetap wajib diuji manual/VoiceOver pada gate
   berikutnya atau release QA. (Replica tidak diklaim sebagai produk.)
3. **`_right` dan sel NULL right/full** tidak punya frame visual khusus; `_right`
   dibuktikan engine test, NULL dibuktikan `JoinDiagnostics`/validator. Tidak ada
   klaim visual berlebih.
4. **Inner/left `Matched left rows`** tetap label baseline (FROZEN “inner/left
   tidak berubah” menang atas prosa `Matched rows`).
5. **Radio child AX** tetap `Inner/Left/Right/Full` (native segmented Picker);
   accessible **value** grup sudah `Inner join/…/Full outer join`, dan label
   grup tidak lagi dobel.
6. **Addendum docs masih berbadge “DRAFT — BUKAN FROZEN”** meski `FROZEN.md`
   menyatakan terkunci; artefak FROZEN tidak diubah tanpa review owner.
7. **C1/C3** mengikuti keputusan owner GATE-P5-C1/C3; `FROZEN.md` tidak diedit.
8. **P5-008** out of scope; DEC-BRIEF-22 sudah diputuskan, implementasi dan
   schema v6 di sesi terpisah.
9. **Q1 node colour** tetap netral sementara (belum ada keputusan warna final).

## 6. Rekomendasi

**Owner visual sign-off statis: PASS (12/12).** **`HANG-1` CLOSED** setelah
owner memverifikasi `dist` tidak hang lagi; root cause dan regression test
tercatat di §3/§4. Gate kontrak/visual statis = PASS-WITH-CAVEATS.
**Rekomendasi: ratifikasi + tag `p5-gate`**, dengan caveat native alert dan
port-UX delta dicatat.

Urutan penutupan:
1. ~~diagnosa `HANG-1` + fix + regression test~~ — **DONE**: NodeCard/port/drag
   + panel GeometryReader; `HangRegressionTests`; owner verified `dist`.
2. uji native Start/Reset alert (Tab-trap, Esc, focus return) via XCUITest atau
   manual checklist — tetap deferred (bukan blocker P5).
3. ratifikasi + tag `p5-gate`.

P5-008 tetap sesi terpisah (DEC-BRIEF-22 sudah diputuskan).
