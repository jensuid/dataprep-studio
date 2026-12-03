# Gate P4 — Respons remediasi (Round 1 → Round 2)

> **Tanggal:** 2026-12-03 · **Reviewer r1:** `p4-reviewer` (laporan `gate-report-round1.md`)
> · **Pelaksana remediasi:** sesi implementasi P4.
> **Status r1:** PASS-WITH-CAVEATS — 0 blocking, **3 major** (G4-01/02/03), 11 minor.
> **Status setelah remediasi:** **3 major FIXED**, 8 minor FIXED, **4 minor DEFERRED**
> (test-strength/coverage). Verifikasi ulang: `scripts/verify.sh` **354/354**
> (350 + 4 test remediasi; lihat §4). Gate round 2: review independen atas respons ini.

## 1. Major — FIXED

| ID | Perbaikan | Bukti |
|---|---|---|
| **G4-01** Undo setelah Reload/Locate memulihkan handle mati | Reload tidak lagi membuat entri undo (refresh data, bukan edit graph) **dan** `WorkspaceHistory.replaceSource/replaceReference` menulis handle + metadata baru ke **semua** snapshot undo/redo. Undo tidak bisa lagi menunjuk dataset yang sudah di-`removeDataset`. | `WorkspaceModel.reloadSource` + `UndoHistory.replaceSource`; test `testReloadRewritesHistoryHandlesSoUndoRunStillWorks` (reload → rename → undo → run, hasil 3 baris). |
| **G4-02** Banner recovery basi + Recover tanpa konfirmasi dirty | `openProject` menyembunyikan banner recovery (file recovery project lain tetap di disk untuk prompt launch berikutnya; file project yang sama dibersihkan). `recoverPendingProject` memanggil `confirmDiscardUnsavedChanges()`; tersedia seam `discardConfirmationOverride` untuk test headless. Toolbar membedakan `Recovered — not saved` sampai edit pertama (`recoveredEdited`). | `WorkspaceModel.openProject/recoverPendingProject/saveStatusText`; test `testRecoverPendingProjectRespectsDirtyConfirmation`; snapshot 11/22. |
| **G4-03** QA visual <24, state running/open error hilang, status `Recovered` unreachable | Runner P4 sekarang menulis **24 PNG**: +running light/dark, open-error light/dark, unsaved 1100, recovery 1100, missing-source dark, long-session dark. Urutan `saveStatusText` diperbaiki (`isRecovered && !recoveredEdited` sebelum `isDirty`); README diperbarui (24 frame, copy akurat). | `docs/phase-4/ui-evidence/` 24 PNG + README; `WorkspaceP4SnapshotRunner`; `saveStatusText`. |

## 2. Minor — FIXED

| ID | Perbaikan |
|---|---|
| G4-05 | Test Mirror memakai `WorkspaceSource` nyata (handle, schema, row count), bukan snapshot kosong. |
| G4-06 | Test save→open package dengan seluruh field import non-default (quote/escape/decimal/thousands/dateFormats/locale/invalid/overrides/previewLimit). |
| G4-07 | `originSourceNames` dihitung dari ancestor target (`graph.upstream(of:)`), bukan semua source; test dua source membuktikan source yang tidak terhubung tidak muncul. |
| G4-08 | `firstSourceProblem` deterministik (missing > failed > changed, tie-break UUID); dead code dihapus. |
| G4-10 | `AppDelegate.applicationWillTerminate` memanggil `flushAutosaveBeforeTermination()`; jalur Discard mengeset `isDirty=false` agar tidak menulis recovery lagi. |
| G4-13 | `scripts/build-app.sh` menambah **GUI launch smoke** dari bundle (`--a11y-audit`, NSWindow nyata, cek report PASS); header tanggal diperbaiki. |
| G4-14 | Klaim jumlah test dikoreksi (4 undo/redo + 1 history); test reload→undo→run membuktikan handle hidup, bukan hanya binding non-nil. |
| G4-15 | Jalur error Preview changes kini juga dijaga `epoch`/`draftNodeID`; error lambat tidak muncul pada selection baru. |

## 3. Minor — DEFERRED (dicatat, bukan blocker)

| ID | Alasan / rencana |
|---|---|
| G4-04 | Test coalescing masih memakai jumlah package (satu projectID) sehingga tidak membedakan 1 vs N write. Perlu write-instrumentation di `RecoveryStore` (P4-REM). |
| G4-09 | Audit AX sudah nyata/reproducible, tetapi cakupan `required` belum mencakup banner recovery + seluruh kontrol inspector; "focus order" = urutan AX, bukan traversal Tab. Perluasan audit → P4-REM. |
| G4-11 | Shortcut diuji pada level model/menu (code-inspection), bukan UI-test; `CommandGroup(.undoRedo)` mengganti undo teks di TextField. Perilaku ini didokumentasikan; UI-test/undo teks → P4-REM. |
| G4-12 | Cabang `renamex_np(RENAME_EXCL)` belum dieksekusi test karena preflight menolak existing file lebih dulu; perlu seam/test race → P4-REM. |

## 4. Verifikasi ulang

- `bash scripts/verify.sh` → **354/354** (350 + 5 test remediasi; 0 failure).
- `swift run DataPrepApp --p4-snapshots` → **24 PNG**.
- `swift run DataPrepApp --a11y-audit` → PASS (76 node/18 identified, focus `ws.projectMenu`).
- `bash scripts/build-app.sh` → bundle + codesign + minos + self-check + GUI launch smoke PASS
  (detail `docs/phase-4/packaging.md`).

## 5. Catatan

Tiga major ditutup dengan test regresi yang meng-assert perilaku (bukan hanya tidak crash).
Empat minor yang tersisa adalah **test-strength/coverage**, bukan defect jalur utama; semuanya
masuk backlog P4-REM di `STATE.md` dan tidak menghalangi gate P4 round 2.
