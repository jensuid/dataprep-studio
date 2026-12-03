# P4-REM — Remediasi minor gate P4 + polish C-03

> **Tanggal:** 2026-12-03 · **Dasar:** owner memilih “tahan gate, kerjakan 4 minor dulu”
> (G4-04/G4-09/G4-11/G4-12) + G4R2-04 + polish C-03 yang aman.
> **Hasil:** seluruh 5 item remediasi selesai; verify **356/356**.

| Item | Status | Bukti |
|---|---|---|
| **G4-04** counter coalescing | **FIXED** | `WorkspaceModel.autosaveWriteCount` + `resetAutosaveWriteCountForTesting`; test burst pertama = 1 write, burst kedua = 2 (negative control). Bukan lagi sekadar jumlah package. |
| **G4-09** cakupan audit AX | **FIXED** | Audit kini membuat recovery package nyata + banner; required mencakup `ws.recoveryBanner`, `ws.recoverAction`, `ws.discardRecoveryAction`. Hasil **82 AX node / 22 identified**, focus `ws.projectMenu`, PASS. Checklist mencatat fokus = elemen key-window, bukan klaim traversal Tab. |
| **G4-11** shortcut & undo teks | **FIXED (routing)** | `WorkspaceCommands` memeriksa first responder: jika `NSTextView`, ⌘Z/⇧⌘Z memakai `undo:`/`redo:` native; selain itu memakai graph history. Shortcut UI-test penuh tetap tidak direkam headless (dicatat). |
| **G4-12** cabang exclusive create | **FIXED** | `CSVExport.export(beforeCommit:)` test seam; test membuat destination tepat sebelum commit → `renamex_np(RENAME_EXCL)` menolak (`exportDestinationExists`), file race utuh. |
| **G4R2-04** recovery saat open proyek sama | **FIXED** | `openProject` memanggil `confirmDiscardRecoveryForOpen()` bila recovery projectID sama; default alert “Open Saved Version / Cancel”, seam override untuk test. Test: cancel → open false + recovery tetap; confirm → open true + recovery dibersihkan. |
| **C-03 reload `isActive` race** | **FIXED** | `ExploreModel.reload` menghitung ulang `isActive` setelah await; perpindahan dataset saat reload tidak lagi menerapkan state aktif lama. |
| C-03 `page.limit` | **REVIEWED — no UI defect** | `PreviewPage.limit` adalah bound API; footer memakai row range aktual. Tidak ada perubahan copy yang diperlukan. Sisa polish non-risiko tetap backlog. |

**Verifikasi akhir:** `bash scripts/verify.sh` → **356/356** (0 failure). Perubahan hanya test + routing/audit/UX;
bundle release di-rebuild setelah ini agar artefak tetap sinkron.
