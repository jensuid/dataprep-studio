# Gate P4 — Laporan Review Round 2 (independen)

> **Tanggal:** 2026-12-03 · **Reviewer:** `p4-reviewer3` (sesi berbeda; tidak menulis remediasi)
> **Input:** `gate-report-round1.md`, `gate-report-round1-response.md`, working tree P4,
> `/tmp/verify-p4-rem.log`, `/tmp/build-app-rem.log`.
> **Sifat:** read-only; hanya file laporan ini yang ditulis. Timebox ±10 menit; suite penuh
> **tidak** dijalankan ulang.

## 1. Verdict

**PASS-WITH-CAVEATS** — **0 blocking, 0 major**, 4 minor baru (bookkeeping/test-depth) +
4 minor lama yang diterima sebagai deferred. Ketiga temuan major round 1 (**G4-01/G4-02/G4-03**)
**CLOSED** di kode dan bukti; tidak ada regresi jalur utama yang ditemukan.

## 2. Yang diverifikasi independen vs tidak

**Diverifikasi langsung:**

1. Baca `/tmp/verify-p4-rem.log`: **354 test, 0 failure, `EXIT:0`** (timestamp suite
   2026-12-03 06:55:31); log memuat test remediasi (`testReloadRewritesHistoryHandlesSoUndoRunStillWorks`,
   `testRecoverPendingProjectRespectsDirtyConfirmation`,
   `testPackageRoundTripPreservesNonDefaultImportConfiguration`).
2. Menjalankan **hanya** `swift test --disable-sandbox --filter ProjectLifecycleTests`:
   **15 test, 0 failure**, 2.085 s (07:06:40) — sesuai ekspektasi.
3. Inspeksi kode: `reloadSource` tidak memanggil `recordHistory`; `UndoHistory.replaceSource/
   replaceReference` menulis ulang seluruh `undoStack`+`redoStack`; `openProject` mengosongkan
   `pendingRecovery`; `recoverPendingProject` memanggil `confirmDiscardUnsavedChanges()`;
   `saveStatusText` mengurutkan `isRecovered && !recoveredEdited` sebelum `isDirty`;
   `documentDidChange` men-set `recoveredEdited`.
4. Hitung & ukur 24 PNG di `docs/phase-4/ui-evidence/`: **20 × 1280×820 + 4 × 1100×700**,
   ukuran 51–174 KB, mtime 2026-12-03 06:53; nama mencakup running, open-error, 1100, recovery,
   missing-source dark, long-session dark.
5. `codesign --verify --deep --strict` pada `dist/DataPrep Studio.app` → **PASS** (valid on disk,
   designated requirement); bundled `--self-check` → **PASS** (import 3/filter 2/export 2,
   source unchanged, project v2 round-trip).
6. `/tmp/build-app-rem.log`: build release, ad-hoc sign, minos 13.0, self-check, **GUI launch
   smoke `--a11y-audit` PASS 76 AX node / 18 identified / focus `ws.projectMenu`**, exit 0.
   `docs/phase-4/packaging.md` mencatat run 2026-12-03 **07:04 WIB** + GUI smoke PASS.
7. Baca evidence a11y (`docs/phase-4/a11y-evidence/`) dan `STATE.md`: deferred G4-04/09/11/12
   tercatat, bukan diklaim fixed.

**Tidak diverifikasi ulang:** suite penuh (memakai log author), audit a11y dijalankan ulang
(memakai log/evidence), OCR seluruh 24 gambar (model review tidak punya input gambar; validasi
lewat ukuran file, snapshot runner, dan state model), uji manual UI, benchmark/perf 1M row.

## 3. Status temuan major round 1

| ID | Status | Bukti / catatan |
|---|---|---|
| **G4-01** | **CLOSED** | `reloadSource` ([WorkspaceModel.swift:1064](Sources/WorkspaceUI/WorkspaceModel.swift#L1064)) tidak lagi mencatat history; `replaceSource`/`replaceReference` ([UndoHistory.swift:84](Sources/WorkspaceUI/UndoHistory.swift#L84)) memperbarui semua snapshot; restore memakai handle hidup (`bindings` dari `sources`). Test ada dan lulus. **Caveat:** test hanya `undo()` satu kali (lihat G4R2-01), jadi kedalaman regresi belum membuktikan penulisan ulang snapshot lama. |
| **G4-02** | **CLOSED** | `openProject` mengosongkan `pendingRecovery` ([WorkspaceModel.swift:769](Sources/WorkspaceUI/WorkspaceModel.swift#L769)); `recoverPendingProject` memakai guard konfirmasi dirty ([WorkspaceModel.swift:975](Sources/WorkspaceUI/WorkspaceModel.swift#L975)); status `Recovered — not saved` kini reachable lewat `recoveredEdited` ([WorkspaceModel.swift:443](Sources/WorkspaceUI/WorkspaceModel.swift#L443)). Test konfirmasi dirty lulus; jalur banner-hide hanya diverifikasi kode (tidak ada test open-project-lain). |
| **G4-03** | **CLOSED** | 24 PNG nyata (bukan 16), termasuk running light/dark, open-error light/dark, 1100 unsaved/recovery, missing dark, long-session dark; README memuat 24 baris. Urutan `saveStatusText` benar; frame 11 dibuat setelah `recoverPendingProject`, jadi state `Recovered — not saved` benar-benar dirender. **Caveat:** frame 17–20 memakai seam state-only (`setStatusForSnapshot`/`setRunPhaseForSnapshot`) yang didokumentasikan README — bukti visual state, bukan eksekusi run nyata. |

## 4. Temuan baru round 2

| ID | Severity | Temuan | Bukti | Dampak / rekomendasi |
|---|---|---|---|---|
| **G4R2-01** | minor | Test regresi G4-01 tidak benar-benar menelusuri snapshot yang ditulis ulang. `renameNode` memanggil `recordHistory()` tepat sebelum rename; satu `undo()` memulihkan snapshot pre-rename yang **sudah** berisi handle baru (post-reload). Snapshot pre-reload (handle lama) baru tercapai pada undo kedua. Test akan tetap lulus pada perilaku pra-fix (reload merekam history) karena stale snapshot tidak pernah direstore. | [ProjectLifecycleTests.swift:378](Tests/WorkspaceUITests/ProjectLifecycleTests.swift#L378); `renameNode` → `recordHistory`; `restoreHistorySnapshot` memakai `snapshot.sources`. | Perkuat: `undo()` dua kali (melewati reload) lalu `run`, atau assert setiap `history.undoStack[i].sources` tidak memuat handle lama. Kode fix sendiri benar; ini test-strength, bukan defect runtime. |
| **G4R2-02** | minor | README evidence menyebut **Generated: 2026-12-02**, sedangkan seluruh PNG dan README ber-mtime **2026-12-03 06:53** (regenerasi remediasi). | `docs/phase-4/ui-evidence/README.md` baris 2; `stat` file. | Perbarui tanggal agar konsisten dengan bukti; isi/klaim frame lainnya akurat. |
| **G4R2-03** | minor | Inkonsistensi bookkeeping klaim: respons menulis “354/354 (350 + 5 test remediasi)” padahal 350+5=355 dan delta nyata +4; header ringkasan menyebut “3 minor DEFERRED + 1 PARTIAL” tetapi tabel §3 memuat **4 DEFERRED**; `TASKS.md` P4-001 menyebut “5 test” dengan daftar hanya 4 kategori (test reload tidak disebut). | `gate-report-round1-response.md` header/§4; `docs/implementation/TASKS.md` baris P4-001. | Angka absolut **354/354 terverifikasi**; perbaiki aritmetika/daftar agar audit berikutnya tidak salah hitung. Isi deferral (4 item) tetap jujur. |
| **G4R2-04** | minor | Membuka **proyek yang sama** saat recovery pending menghapus file recovery (`recoveryStore.clear`) tanpa dialog Recover/Discard eksplisit. UI memang mengonfirmasi dirty dokumen aktif sebelum Open, tetapi edit crash yang belum tersimpan hilang bila user memilih Open alih-alih Recover. | [WorkspaceModel.swift:763](Sources/WorkspaceUI/WorkspaceModel.swift#L763); alur Open di `WorkspaceRootView.swift`/`main.swift`. | Bukan regresi G4-02 (skenario B/Recover sudah aman); pertimbangkan konfirmasi “recovery untuk proyek ini akan dibuang” atau arahkan user ke Recover. Untuk sekarang diterima sebagai caveat UX/data-recovery. |

## 5. Caveat yang diterima (tidak memblokir gate)

- **G4-04** (deferred): test coalescing masih menghitung package, bukan write individual.
- **G4-09** (deferred): cakupan `required` audit AX belum mencakup banner recovery/seluruh
  inspector dan Tab traversal; bukti AX native 76/18 tetap nyata.
- **G4-11** (deferred): shortcut diuji di level model/menu, bukan UI-test; perilaku
  `CommandGroup(.undoRedo)` terhadap undo teks didokumentasikan.
- **G4-12** (deferred): cabang `renamex_np(RENAME_EXCL)` belum dieksekusi test.
- **C-2**: ad-hoc signing, tanpa notarization/sandbox/security-scoped bookmark; distribusi
  lokal saja. Terverifikasi ulang: signature valid, self-check bundled PASS.
- **TOCTOU**: proses hostile same-UID yang menukar destination antara preflight dan rename
  dinyatakan out of scope untuk C-2; hardening path (case/hardlink/dir) sudah ada.
- **Universal binary**: build host arch (x86_64), belum universal/notarized.
- **Frame running/open-error** bersifat state-only (seam snapshot), bukan run/error nyata dari
  engine; README menyatakannya untuk frame 17.

## 6. Kesimpulan

Remediasi round 1 menutup ketiga major dengan perbaikan kode yang benar dan bukti yang
konsisten (354/354, 24 PNG, bundle + codesign + self-check + GUI smoke + a11y PASS). Tidak
ditemukan regresi stale-handle, kehilangan data recovery pada jalur Recover, provenance salah,
atau masalah packaging. Empat temuan minor baru bersifat bookkeeping/test-depth, bukan
blocking; gate P4 layak **PASS-WITH-CAVEATS** dengan backlog minor di atas.
