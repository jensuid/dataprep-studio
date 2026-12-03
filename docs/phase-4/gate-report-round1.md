# Gate P4 — Laporan Review Independen (Round 1)

> **Card:** TASK-P4-GATE · **Tanggal:** 2026-12-03 · **Reviewer:** `p4-reviewer` (sesi/agent terpisah, read-only; §7 `docs/EXECUTION_PROTOCOL.md`).
> **Objek review:** working tree P4 di atas HEAD `1745bf5` (P4 belum di-commit; semua file P4 untracked/modified).
> **Sifat:** review read-only. Reviewer tidak mengubah `Sources/`, `Tests/`, `Package.swift`, `scripts/`, atau dokumen lain. Satu-satunya file yang ditulis reviewer adalah laporan ini. Bukti a11y direproduksi ke `/tmp` agar evidence resmi tidak tersentuh.

## 1. Ringkasan + verdict

**Verdict: PASS-WITH-CAVEATS — 0 blocking, 3 major, 11 minor.**

P4 secara umum terpenuhi: undo/redo graph tanpa DataFrame, project schema v2 + migrasi dengan backup, autosave/recovery, a11y native yang benar-benar dari AX tree, packaging `.app` yang valid, dan residual P3 (cancel deterministik, ABA, source-path hardening, atomic export, format desimal) terimplementasi. Verifikasi resmi **350/350 hijau** dan a11y **PASS 76 node/18 identified, focus `ws.projectMenu`** dapat direproduksi persis.

Namun gate **belum layak ditutup tanpa perbaikan** karena tiga major:

1. **G4-01** — Undo setelah *Reload*/*Locate* memulihkan graph yang menunjuk handle dataset yang sudah dihapus dari `DataEngine`; state terlihat sehat tetapi run gagal (`datasetNotFound`). Ini melanggar klaim "undo restore source binding correctly".
2. **G4-02** — Banner recovery dapat tetap tampil setelah project lain dibuka; tombol **Recover** mengganti dokumen aktif tanpa konfirmasi dirty → edit yang belum tersimpan bisa hilang (jalur data-loss, meski sebagian tertolong recovery project tersebut).
3. **G4-03** — QA visual P4 hanya **16 PNG** padahal acceptance card **≥24 PNG**, dan state **running** serta **open error** tidak ada. README juga mengklaim status `Recovered — not saved` yang secara kode tidak pernah tampil (yang tampil `Unsaved changes`).

Tidak ada temuan blocking pada jalur utama save/export/source-safety: source file tidak pernah ditimpa oleh export (direct maupun engine), migrasi v1→v2 tidak merusak data, dan bundle lolos `codesign`/`self-check`.

## 2. Metode + hasil `verify.sh` aktual

**Perintah resmi yang dijalankan (sekali, selesai normal):**

```bash
bash scripts/verify.sh
```

**Hasil aktual (2026-12-03 ±05:52 WIB):** exit **0**; suite `DataPrepStudioPackageTests.xctest` **Executed 350 tests, with 0 failures (0 unexpected) in 113.206 s**. Klaim baseline 350/350 **terkonfirmasi** (bukan 330/330 P3).

**Verifikasi lain yang dijalankan:**

| Pemeriksaan | Perintah | Hasil |
|---|---|---|
| A11y native (reproduksi) | `swift run --disable-sandbox DataPrepApp --a11y-audit --output /tmp/a11y-repro` | **PASS**, exit 0; 76 AX node, 18 identified, focus `ws.projectMenu` / `AXPopUpButton`, window benar — identik dengan evidence resmi (UUID node berbeda karena dibuat ulang) |
| Bundle ada | `ls -la "dist/DataPrep Studio.app/Contents"` | Ada; executable 11.540.816 byte, total bundle 11 MB |
| Info.plist | `plutil -p` | `LSMinimumSystemVersion 13.0`, `CFBundleIdentifier studio.dataprep.app`, document type `.dataprep` / `studio.dataprep.project` ada |
| Signature | `codesign --verify --deep --strict --verbose=2` | **PASS** — "valid on disk", "satisfies its Designated Requirement" (ad-hoc) |
| Mach-O/minos | `otool -l` + `file` | `LC_BUILD_VERSION minos 13.0`; `Mach-O 64-bit executable x86_64` (host arch, sesuai limitation) |
| Self-check bundle | `"dist/DataPrep Studio.app/Contents/MacOS/DataPrepStudio" --self-check` | **PASS**, exit 0 — import 3 → filter 2 → export 2 → source unchanged → project v2 round-trip |
| Bukti visual | `sips` semua PNG + OCR Vision (tool sementara di `/tmp`) | 14 PNG 1280×820, 2 PNG 1100×700; teks status/state sesuai klaim kecuali yang dicatat G4-03 |

**Yang tidak diverifikasi / tidak dijalankan:** launch smoke GUI penuh (hanya `--self-check` headless); rekaman audio VoiceOver (memang non-goal headless); benchmark performa/1M row (bukan scope P4); `build-app.sh` tidak dijalankan ulang (bundle yang ada diverifikasi langsung).

## 3. Tabel temuan

| ID | Severity | Lokasi | Bukti | Dampak | Rekomendasi |
|---|---|---|---|---|---|
| **G4-01** | **major** | `Sources/WorkspaceUI/WorkspaceModel.swift:1042` (recordHistory), `:1047-1050` (unpin/removeDataset handle lama), `:545` + `:552-553` (restore) | `reloadSource` merekam history sebelum import, lalu **menghapus** handle lama dari engine. `restoreHistorySnapshot` mengembalikan `bindings[nodeID]` ke handle lama itu dan menandai input `.succeeded`, tanpa re-import. Tidak ada test `reloadSource → undo`. | Undo setelah Reload/Locate memberi graph yang tampak valid tetapi tidak dapat dieksekusi; run berikutnya gagal `datasetNotFound` / "Could not read input data". Kebalikan dari klaim undo/redo P4-001 dan residual source relink P4-002. | Jangan masukkan reload ke history (reload = refresh data, bukan edit graph), atau saat restore re-import handle dari `sourceURL`+config; tambahkan regression test "Reload → Undo → Run". |
| **G4-02** | **major** | `Sources/WorkspaceUI/WorkspaceModel.swift:749-752` (hanya clear bila projectID sama), `:950-956` (`recoverPendingProject` tanpa guard dirty), `Sources/WorkspaceUI/WorkspaceRootView.swift:235-248` (banner tetap render) | Setelah crash, `pendingRecovery=A`; user membuka project B (banner A tetap karena ID beda), mengedit B, lalu menekan **Recover** → `applySnapshot(A)` mereset runtime/history dan mengganti dokumen B **tanpa** `confirmDiscardUnsavedChanges`; edit B < interval autosave hilang permanen, edit lain hanya tertolong recovery B yang tidak dipromosikan. | Jalur kehilangan edit yang belum tersimpan; state recovery A juga tetap muncul di atas project B sehingga membingungkan. | Sembunyikan/clear banner saat Open/New (atau minta Recover/Discard sebelum membuka), dan panggil `confirmDiscardUnsavedChanges()` di `recoverPendingProject` bila `isDirty`; test skenario "recovery pending → open other → Recover". |
| **G4-03** | **major** | `docs/implementation/TASKS.md:76`, `docs/phase-4/ui-evidence/README.md:24,34`, `Sources/WorkspaceUI/WorkspaceModel.swift:437-445` | Acceptance card: **≥24 PNG**; realisasi **16** (README sendiri menyebut 16). State **running** dan **open error** tidak ada. `saveStatusText` mengecek `isDirty` sebelum `isRecovered`; `recoverPendingProject` selalu set `isDirty=true`, jadi cabang `Recovered — not saved` (`:443`) **unreachable**; OCR `11-recovered-project-light.png` = "Unsaved changes", bukan `Recovered — not saved`. | Acceptance P4-006 tidak terpenuhi dan card tetap ditandai DONE; bukti QA visual tidak menutup state yang diwajibkan; README/claim status recovery tidak akurat (banner masih memberi tahu, tetapi toolbar menyesatkan). | Tambah minimal 8 frame (running, open error, dark parity state yang kurang, save state lain) atau re-scope eksplisit oleh owner; perbaiki urutan `isRecovered`/`isDirty` atau ubah copy; koreksi README. |
| G4-04 | minor | `Tests/WorkspaceUITests/ProjectLifecycleTests.swift:274-296` | Assertion coalescing memakai `recovery.pendingRecoveries().count == 1`. Semua write memakai `projectID` yang sama sehingga 3 write pun tetap menghasilkan **1 package**; test tidak bisa membedakan 1 write vs N write. | Test "banyak edit = satu write" tidak benar-benar menguji coalescing (A4); regresi coalescing bisa lolos. | Inject recovery store dengan counter write, atau assert jumlah write/metadata mtime berubah sekali; tambah negative control. |
| G4-05 | minor | `Tests/WorkspaceUITests/ProjectLifecycleTests.swift:193-213` | Snapshot uji memakai `sources: []` dan `WorkflowDocument()` kosong; `Mirror` tidak menelusuri `WorkspaceSource`/handle sama sekali. | Audit "tidak ada DataFrame di snapshot" vacuous; field DataFrame hipotetis di dalam source metadata tidak akan terdeteksi. | Buat snapshot dengan ≥1 `WorkspaceSource` (dan operation) lalu audit Mirror; atau assert tipe field secara struktural. |
| G4-06 | minor | `Tests/WorkspaceUITests/ProjectLifecycleTests.swift:81-106` vs `Tests/PersistenceTests/ProjectStoreTests.swift:36-56` | "Round-trip semua field" hanya menguji bridge `CSVImportConfig ↔ ImportConfiguration` di memori, bukan encode/decode JSON package. Fixture `ProjectStoreTests` memakai `ImportConfiguration` default. | Skema v2 bisa kehilangan field non-default saat save/open tanpa test yang menangkapnya. | Tambah test save→open package dengan config non-default penuh (`quote/escape/decimal/thousands/dateFormats/locale/invalid/overrides/previewLimit`) dan assert equality. |
| G4-07 | minor | `Sources/WorkspaceUI/WorkspaceModel.swift:1860` | `originSourceNames: sources.map(\.name)` mengirim **semua** source project, bukan ancestor pipeline node yang diekspor; copy `ExportDraft.swift:98-99` menjadi "Pipeline result from A, B" meski hanya A yang upstream. Tidak ada assertion test untuk isi `originSourceNames`. | Metadata provenance export tidak akurat (UI), meski data CSV dan proteksi source benar. | Hitung ancestor graph dari node target (`topologicalOrder(target:)`), lalu petakan ke source; tambah test dua source dengan satu pipeline parsial. |
| G4-08 | minor | `Sources/WorkspaceUI/WorkspaceModel.swift:458-473` | `firstSourceProblem` mengiterasi `sourceLoadStates` (Dictionary, urutan hash acak); `priority` dibuat lalu dibuang (`_ = priority`). | Banner mana yang muncul (missing vs changed vs failed) tidak deterministik; screenshot 13/12 bisa berbeda antar-run dan masalah "missing" bisa tertutup "changed". | Urutkan kandidat sesuai prioritas (missing > failed > changed) sebelum return; hapus dead code. |
| G4-09 | minor | `Sources/WorkspaceUI/WorkspaceAccessibilityAudit.swift:155-202`; `docs/phase-4/a11y-evidence/ax-tree.json` | Audit nyata (bukan fabrikasi) dan reproducible, tetapi hanya memeriksa 18 identifier yang di-require. 26 elemen interaktif di tree **tanpa identifier** (Config/Preview/Diagnostics, Apply/Revert/Preview changes, Step actions, zoom/fit, appearance) dan banner recovery beserta tombol Recover/Discard tidak ada di tree/required list. "Focus order" yang diklaim A9 sebenarnya urutan children AX, bukan urutan fokus keyboard; hanya satu elemen fokus terekam. | Klaim card/checklist "semua kontrol P4 punya identifier" dan "focus order" lebih luas daripada bukti; kontrol P4 terpenting (recovery actions) tidak tercakup audit. | Perluas `required` ke `WX.recoveryBanner` + tombol Recover/Discard (host model dengan `pendingRecovery`) dan minimal kontrol P4 baru; catat bahwa focus order = tree order, bukan bukti traversal Tab. |
| G4-10 | minor | `Sources/WorkspaceUI/WorkspaceModel.swift:485-492` | `flushAutosaveBeforeTermination` tidak dipanggil di mana pun (grep hanya definisi); komentar "also called by the close guard" tidak benar. | Klaim flush on termination tidak terbukti; edit dalam jendela coalescing 2 s tidak di-flush pada jalur terminasi non-alert (mis. SIGTERM) — bukan data-loss pada quit normal karena alert Save/Discard. | Panggil dari `applicationShouldTerminate` pada jalur yang sesuai, atau hapus klaim/komentar dan dokumentasikan residual. |
| G4-11 | minor | `Sources/DataPrepApp/main.swift:71-78`; `docs/phase-4/a11y-evidence/a11y-checklist.md:14` | Card P4-004 mensyaratkan "shortcut path diuji"; tidak ada test yang mengeksekusi `WorkspaceCommands`/keyboard shortcut — test memanggil API model. `CommandGroup(replacing: .undoRedo)` juga mengganti undo teks di `TextField` inspector dengan undo graph. | Verifikasi shortcut hanya code-inspection; potensi regresi UX undo teks. | Tambah UI test/menu action test; pertimbangkan undo teks tetap native saat fokus di TextField (atau dokumentasikan deviasi). |
| G4-12 | minor | `Tests/DataEngineTests/SourcePathSafetyTests.swift:74-111`; `Sources/DataEngine/CSVExport.swift:134-145` | Test "existing file" ditolak di preflight (`:50-53`) sehingga cabang `renamex_np(RENAME_EXCL)` tidak pernah dieksekusi; tidak ada simulasi file muncul di antara preflight dan rename. | Test "exclusive create" tidak menguji atomic exclusive-create yang diklaim; regresi pada cabang itu tidak tertangkap. | Tambah test yang membuat destination setelah preflight (mis. protected list kosong + file dibuat sebelum rename) atau test seam; minimal assert branch terpakai. |
| G4-13 | minor | `docs/implementation/TASKS.md:77`, `docs/phase-4/packaging.md:39-41` | Card mensyaratkan "app launch smoke"; `scripts/build-app.sh` hanya menjalankan plutil/codesign/otool/`--self-check`, tidak launch. Header hasil "Results (2026-12-02)" padahal Run "2026-12-03 05:43". | Klaim launch smoke tidak terbukti di laporan; tanggal laporan tidak konsisten. | Jalankan launch smoke singkat (buka lalu terminate) dan catat; perbaiki header tanggal. |
| G4-14 | minor | `Tests/WorkspaceUITests/ProjectLifecycleTests.swift:215-270`; `TASKS.md:71` | Hanya **4** test undo (`testUndoRedo…`, `testUndoDelete…`, `testWholeDrag…`, `testHistory…`), bukan 5 seperti klaim. `testUndoDelete` hanya memeriksa binding non-nil, tidak bahwa handle masih valid. | Klaim jumlah test di card/STATE tidak akurat; kebenaran handle hasil undo tidak diuji. | Koreksi angka; tambah assertion eksekusi setelah undo (run filter) untuk membuktikan binding hidup. |
| G4-15 | minor | `Sources/WorkspaceUI/WorkspaceModel.swift:1645-1650` | Catch `previewChanges` tidak memeriksa `epoch`/`draftNodeID` sebelum menulis `previewError`; hanya jalur sukses yang dijaga `commitPreviewOutcome`. | Error dari preview lama dapat muncul pada selection baru — sisa kelas race ABA (P4-008) pada jalur gagal. | Guard epoch juga di catch (abaikan error bila epoch berubah); tambah test kegagalan lambat + select-away. |

**Severity:** blocking = data loss/corruption/kegagalan jalur utama; major = klaim card tidak terpenuhi atau defect fungsional nyata; minor = test-strength, dokumen, atau defect terbatas.

## 4. Verifikasi klaim per card (P4-001..P4-010)

| Card | Status di TASKS/STATE | Verifikasi independen | Kesimpulan |
|---|---|---|---|
| **P4-001** Undo/redo graph | DONE, 5 test, verify 350 | `UndoHistory` benar menyimpan `WorkflowDocument` + `WorkspaceSource` metadata + selection; tidak ada DataFrame (secara struktur). Undo/redo operation, delete→restore binding/source, drag satu langkah, limit 100 semuanya ada. **Tapi**: undo setelah Reload/Locate rusak (G4-01); test Mirror vacuous (G4-05); jumlah test 4 bukan 5 (G4-14); shortcut tidak diuji (G4-11). | **DONE dengan caveat major** |
| **P4-002** Persistence v2 | DONE, 5 test | `ProjectSchema.current=2`; `ImportConfiguration` memuat seluruh field engine (quote/escape/decimal/thousands/dateFormats/locale/invalid/overrides/preview limit/empty policy); decoder memakai `decodeIfPresent` (toleran v1). Migrasi dipanggil setelah validasi graph dan **membuat backup** `.pre-migration-v1-*` (diverifikasi test & kode `ProjectStore.swift:350-372`); backup tidak dihapus oleh cleanup. Save/open/new/missing/changed/relink ada. **Tapi** round-trip package penuh non-default tidak diuji (G4-06). | **DONE dengan caveat minor** |
| **P4-003** Autosave + recovery | DONE, 3 test | `RecoveryStore` menulis package + metadata di Application Support; Recover/Discard; save sukses membersihkan recovery; crash recovery test lulus. **Tapi** test coalescing tidak membuktikan satu write (G4-04); status `Recovered` unreachable (G4-03); flush termination tak terpakai (G4-10). | **DONE dengan caveat major (status) + minor** |
| **P4-004** Shell/menu/shortcut | DONE, 16 snapshot | Toolbar project menu, save status, banner recovery/source/autosave, Undo/Redo aktif, menu ⌘N/⌘O/⌘S/⇧⌘S/⌘Z/⇧⌘Z ter-wire; close guard ada. **Tapi** shortcut path tidak diuji (G4-11); status `Recovered` tidak tampil (G4-03); banner recovery stale (G4-02). | **DONE (kode) dengan caveat major UX** |
| **P4-005** A11y native | DONE, PASS 76/18 | Evidence **nyata**: `AXUIElementCreateApplication(getpid())` pada `WorkspaceRootView` di NSWindow; direproduksi ke `/tmp` menghasilkan 76 node/18 identified/focus `ws.projectMenu` persis, verdict PASS, exit 0. Bukan fabrikasi. **Tapi** klaim cakupan "seluruh kontrol P4 + focus order" lebih luas dari bukti (G4-09); banner recovery tidak diaudit. | **PASS dengan caveat cakupan (bukan blocking)** |
| **P4-006** QA visual | DONE (16 PNG), acceptance ≥24 | 16 PNG ada, resolusi 1280×820 (14) dan 1100×700 (2) benar; OCR menunjukkan state empty/saved/unsaved/autosaved/undo/recovery/recovered/source changed/missing/min/long sesuai README. **Tapi** 16 < 24; **running** dan **open error** tidak ada; klaim `Recovered — not saved` salah (G4-03). | **PARTIAL — acceptance tidak terpenuhi** |
| **P4-007** Packaging | DONE | Bundle ada; plutil/Info.plist (13.0, `.dataprep`), codesign ad-hoc, minos 13.0, arch host, bundled `--self-check` PASS semuanya diverifikasi ulang. **Tapi** launch smoke tidak dijalankan/dibuktikan; tanggal laporan salah (G4-13). | **PASS dengan caveat minor** |
| **P4-008** Cancel + ABA | DONE | `setBeforeNodeHookForTesting` benar-benar cancel **di antara** node: test kedua node selesai `.succeeded`, node ketiga `.cancelled`, tidak ada partial result; test reset hook lulus. `previewEpoch` + `commitPreviewOutcome` menolak outcome epoch lama dan select-away-select-back; test ABA lulus. **Tapi** jalur error preview tidak di-guard (G4-15). | **DONE dengan caveat minor** |
| **P4-009** Source hardening | DONE, 4 test | `SourcePathSafety` canonical + case-insensitive + file identity; engine dan `CSVExport` direct menolak protected URL; hardlink & case-variant test lulus; direct writer menolak direktori, existing tanpa overwrite, lalu menulis atomik; `renamex_np(RENAME_EXCL)` dan `rename` ada; residual TOCTOU didokumentasikan. **Tapi** cabang exclusive-create tidak dieksekusi test (G4-12). | **DONE dengan caveat test-strength** |
| **P4-010** Metadata/polish/desimal | DONE (subset) | `PreviewPage.columnTypes` ada dan dipakai inspector workspace (`WorkspaceInspectorView.swift:608,641,660-662`) untuk format desimal tanpa mengubah engine; `ExportContext.originSourceNames` ada dan ditampilkan; announcement evict/import ada. **Tapi** provenance memakai semua source, bukan ancestor (G4-07); tidak ada test assertion untuk metadata/format. | **DONE subset dengan caveat minor** |

### Residual P3 yang diminta

| Residual | Bukti | Status |
|---|---|---|
| Cancel deterministik mid-run | `Tests/ExecutionTests/DeterministicCancellationTests.swift` + hook `ExecutionEngine.swift:177-179`; assert second `.succeeded`, third `.cancelled`, `results[third] == nil` | **PASS** (benar-benar cancel di antara node) |
| Preview ABA epoch | `previewEpoch` + `commitPreviewOutcome` (`WorkspaceModel.swift:1620-1666`); `PreviewAbaTests` select-away-select-back & draft edit | **PASS untuk success path; caveat error path G4-15** |
| Hardlink/case-variant export rejection | `SourcePathSafetyTests:34-71` (lulus); `SourcePathSafety.swift` identity + caseInsensitiveCompare | **PASS** |
| Direct `CSVExport` directory/existing/protected | `CSVExport.swift:41-53`; `SourcePathSafetyTests:74-110` | **PASS** (existing/protected/directory), exclusive-race tidak diuji (G4-12) |
| Atomic rename | `CSVExport.swift:127-152` (`renamex_np` + `rename`), temp file + defer cleanup | **PASS** (kode); race adversarial di luar scope C-2 dan didokumentasikan |
| Export origin metadata | `WorkspaceModel.swift:1860`; UI `ExportDraft.swift:98-99` | **PARTIAL** — ada, tetapi overbroad (G4-07) |
| Decimal formatting | `PreviewPage.columnTypes` + `WorkspaceInspectorView.displayText`/`Formatters.decimalNumber` | **PASS** untuk inspector workspace; tidak mengubah nilai engine |

## 5. Caveat/residual yang sah vs yang harus diperbaiki

**Sah (bukan blocking, sudah didokumentasikan):**
- C-2: bundle ad-hoc, tanpa Developer ID/notarization/sandbox; Gatekeeper di mesin lain adalah konsekuensi yang diterima.
- TOCTOU adversarial same-UID (swap destination antara preflight dan rename) dinyatakan out of scope untuk distribusi lokal; hardening menutup hardlink/case/directory/accidental overwrite.
- Binary host-arch (x86_64), bukan universal; release engineering masa depan.
- VoiceOver *audio* tidak direkam (headless); bukti native = AX tree, dan itu nyata serta reproducible.
- Fsync/power-loss durability tidak dijanjikan; process-crash durability diuji.
- Panel size/zoom/appearance session-only; unified Explore↔Prepare belum punya kontrak.
- Sisa polish C-03 (page.limit, late import guard, Reload tombstone, cancel focus, M-04/error-focus) tetap backlog.

**Harus diperbaiki sebelum gate ditutup/diratifikasi:**
1. **G4-01** undo setelah Reload/Locate — tambah regression test.
2. **G4-02** banner recovery stale + Recover tanpa konfirmasi dirty — tambah guard/test.
3. **G4-03** QA visual: tambah minimal 8 frame (running, open error, dark parity yang kurang) atau re-scope owner; perbaiki status `Recovered` dan README.
4. Setelah itu: G4-04..G4-15 (test-strength dan akurasi dokumen) masuk backlog/remediasi P4-REM.

**Catatan penting:** `verify.sh` 350/350 dan a11y PASS **tidak** membatalkan G4-01/G4-02 karena keduanya tidak tercakup test yang ada; kelulusan suite bukan bukti untuk jalur yang tidak diuji (A4).

## 6. Catatan independensi

- Reviewer tidak menulis kode yang direview dan tidak mengubah `Sources/`, `Tests/`, `Package.swift`, `scripts/`, atau dokumen lain. Satu-satunya tulisan reviewer adalah file laporan ini.
- `bash scripts/verify.sh` dijalankan apa adanya; hasil 350/350 dicatat dari output aktual.
- A11y direproduksi dengan `--output /tmp/a11y-repro` (bukan menimpa `docs/phase-4/a11y-evidence/`), lalu dibandingkan: jumlah node/identified/focus identik.
- Pemeriksaan visual memakai OCR Vision pada PNG asli (bukan hanya README); resolusi diverifikasi dengan `sips`.
- Review dilakukan pada working tree yang belum di-commit (`HEAD 1745bf5` + perubahan P4). Bila owner meng-commit perubahan setelah review ini, diff harus dicek ulang terhadap temuan G4-01/G4-02.
- Tidak ada akses ke riwayat sesi penulis; klaim diverifikasi dari kode, test, evidence, dan artefak bundle.
