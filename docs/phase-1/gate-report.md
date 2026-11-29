# Gate Report — Milestone P1 (TASK-P1-GATE)

| Field | Nilai |
|---|---|
| Proyek | DataPrep Studio (Swift Package `DataPrepStudio`) |
| Commit yang direview | `2b18ea8` — HEAD `main`; working tree bersih sebelum review |
| Reviewer | Sesi/agent independen (bukan penulis P1-001..P1-005), sesuai `docs/EXECUTION_PROTOCOL.md` §7 |
| Tanggal review | 2026-11-30 (timestamp output test/build) |
| Lingkup | Exit criteria + deliverable P1, test matrix plan §4, `scripts/verify.sh`, Design Foundation, protokol/ledger |
| Perubahan kode oleh reviewer | Tidak ada. Satu file baru: laporan ini (`docs/phase-1/gate-report.md`) |
| Metode | Baca Spek + plan + protokol + kode/test; `bash scripts/verify.sh`; render `shell.html` di browser (light + dark, 1280×800); pengukuran DOM/CSS |

> Catatan integritas: laporan ini ditulis tanpa mengubah Sources, Tests, Package.swift, docs/design, STATE.md, atau TASKS.md; tidak ada commit yang dibuat.

---

## 1. Ringkasan

**Verdict: `GATE FAIL`** — exit criteria P1 belum terpenuhi secara end-to-end. Bukti positif: `scripts/verify.sh` hijau **43/43** (23 DomainTests + 12 TestMatrixP1Tests + 8 ProjectStoreTests), dan pemisahan graph configuration dari runtime data terbukti di kode. Namun klaim inti P1 — *a project can be saved, closed, reopened, and validated* — belum benar: `ProjectStore.open()` tidak pernah memvalidasi graph, dan tidak ada test yang menutup kriteria itu. STATE.md sendiri mencatat celah ini (`STATE.md:35`), tetapi gate diajukan tanpa DEC-BRIEF owner yang meratifikasi penundaan kriteria exit.

| Klasifikasi | Jumlah | ID |
|---|---|---|---|
| BLOCKER | 1 | B-1 |
| MAJOR | 6 | M-1 .. M-6 |
| MINOR | 16 | m-1 .. m-16 |
| CATATAN | 7 | c-1 .. c-7 |

**Ringkas temuan material:**

1. **B-1** — Validasi graph tidak terpasang di `open()` maupun `save()`; `GraphValidator.validate()` hanya dipanggil dari test. Ini melanggar Spek §8.1 (*be validated on open*) dan §3.3 (*invalid connections must be rejected before saving*), sekaligus kriteria exit P1.
2. **M-1** — `FlowEdge` tidak menyimpan `sourcePortID`/`targetPortID` seperti model persisten Spek §5.3. Akibatnya input kiri/kanan `join` tidak dapat direpresentasikan/dipersistensi, dan aturan *port compatibility* §3.3 tidak dapat divalidasi. Jika dibiarkan, ini memaksa `schemaVersion` 2 + migrasi di milestone berikutnya.
3. **M-2** — Atomicity hanya per-file (`manifest.json`, `sources.json`, `workflow.json` ditulis terpisah), bukan per-package; crash di antara penulisan dapat meninggalkan paket campuran versi. Test matrix item 7 tidak menguji skenario ini.
4. **M-3..M-5** — Design Foundation belum lolos QA C6: shell tidak adaptif pada minimum 1100×700 (inspector.right 1270 pada app 1100; scrollWidth 1280; tanpa collapse/resize), klaim kontras AA tidak benar untuk beberapa token teks, dan tab inspector tidak dapat dijangkau keyboard.
5. **M-6** — Test matrix P1 tidak memiliki item *reopen → validate*, sehingga exit criterion utama tidak punya bukti otomatis.

---

## 2. Temuan per Bagian

### A. Exit criteria P1 (Spek baris 1212–1214)

Acuan: `DataPrep_Studio_Improved_Software_Specification_v2.md:1201-1214`.

#### A.1 *A project can be saved, closed, reopened, and validated*

| Aspek | Status | Bukti |
|---|---|---|
| Save | **TERPENUHI (dasar)** | `Sources/Persistence/ProjectStore.swift:82-92` menulis tiga file; test `testSaveOpenRoundTripPreservesManifestSourcesWorkflow` (`Tests/PersistenceTests/ProjectStoreTests.swift:83-103`) lulus |
| Close | **TIDAK ADA API** | Tidak ada operasi `close`; close = melepas snapshot dari memori. Layak untuk lapisan library, tetapi lifecycle/autosave adalah slice 1.2 (`docs/phase-1/plan.md:41-45`) |
| Reopen | **TERPENUHI (dasar)** | `ProjectStore.open` (`ProjectStore.swift:114-153`); round-trip test di atas |
| Validated on open | **TIDAK TERPENUHI** | `open()` hanya decode manifest/workflow/sources lalu `return ProjectSnapshot(...)` (`ProjectStore.swift:150-152`); tidak ada pemanggilan `GraphValidator.validate`, tidak ada `asGraph()` |
| Validated before save | **TIDAK TERPENUHI** | `save()` (`ProjectStore.swift:82-92`) langsung encode; tidak ada validasi graph/duplikat/edge |

**B-1 (BLOCKER) — Validasi graph tidak terpasang di jalur persistensi.**

Bukti:
- `Sources/Domain/GraphValidator.swift:7-53` menyediakan `validate(graph:)`; `Sources/Domain/GraphValidator.swift:55-70` menyediakan `hasCycle`. Satu-satunya pemanggil di kode produk adalah `FlowGraph.connect()` untuk cek siklus (`Sources/Domain/FlowGraph.swift:82`).
- `grep -rn 'asGraph|GraphValidator|validate(' Sources` → `asGraph()` hanya dideklarasikan (`Sources/Persistence/ProjectModels.swift:156-161`) dan **tidak pernah dipanggil**; `GraphValidator.validate` tidak dipanggil di `Sources` sama sekali.
- Tiga komentar kontrak tidak sesuai kode: `ProjectStore.swift:111` (`Reads and validates`), `ProjectModels.swift:153-155` (`validated before saving` + *re-checked by GraphValidator*), dan `FlowGraph.swift:41-43` (*caught by GraphValidator*). Tidak ada pemanggil di jalur runtime.
- Spek §8.1: *The project format MUST: ... Be validated on open* (`Spek:980-983`). Kriteria exit P1: *saved, closed, reopened, and validated* (`Spek:1213`).
- Risikonya bukan teoretis: `connect()` sengaja membiarkan graph under-capacity (mis. `join` baru 1 input) dan menyerahkan penolakan ke validasi penuh (`FlowGraph.swift:70-80`, test `testValidatorFlagsIncompleteJoin`). Karena validasi penuh tidak pernah dijalankan pada save/open, project dengan graph belum valid dapat disimpan dan dibuka kembali seolah valid. `WorkflowDocument.asGraph()` bahkan menambah edge dengan `addEdgeUnsafe` (`ProjectModels.swift:159`) yang melewati semua aturan `connect()`.
- `Package.swift` tidak memiliki target Application/lifecycle; jadi tidak ada lapisan lain yang bisa dianggap melakukan validasi.

**M-6 (MAJOR) — Test matrix tidak menguji kriteria exit ini.**

- 8 item PersistenceTests (`docs/phase-1/plan.md:76-84`) tidak ada satu pun yang menyatakan *reopened project divalidasi*; item 1 hanya membandingkan data, item 5/6 menguji error version/corrupt.
- Tidak ada test yang menyusun graph tidak valid, menyimpannya, membukanya, lalu menegaskan ada issue validasi. Karena `open()` tidak memvalidasi, test seperti itu memang akan gagal — itulah bukti gap-nya.

**Catatan desain untuk perbaikan:** memasang `GraphValidator.validate()` apa adanya di `open()` akan **menolak graph yang sah-sedang-dibangun**. `validate()` menganggap node under-capacity sebagai error (mis. filter tanpa input; `GraphValidator.swift:33-46`, test `DomainTests.swift:193-198`). Spek §3.3 mewajibkan graph *mengomunikasikan* missing input/disconnected node (`Spek:312`), bukan selalu menolak open. Perbaikan perlu model hasil validasi dengan tingkat **blocking vs warning**, mis. `ProjectValidation { errors, warnings }`, dipanggil saat open dan save.

#### A.2 *Graph configuration is independent from runtime data*

**TERPENUHI — tidak ada temuan.**

| Pemeriksaan | Hasil | Bukti |
|---|---|---|
| `FlowNode` bebas runtime state | Ya | Hanya `id/title/kind/position/operation/isEnabled` (`Sources/Domain/Models.swift:138-156`) |
| `FlowEdge` bebas runtime state | Ya | Hanya endpoint (`Models.swift:158-167`) |
| `NodeExecutionStatus` tidak Codable | Ya | `Models.swift:173-183` (tanpa `Codable`); ditegaskan test `DomainTests.swift:218-220` |
| `WorkflowDocument` hanya node+edge | Ya | `ProjectModels.swift:139-162` |
| `ProjectSnapshot` hanya manifest+sources+workflow | Ya | `ProjectModels.swift:170-182` |
| Tidak ada DataFrame/handle/cache di model | Ya | `grep -rn 'DataFrame|DataTable|NodeExecutionStatus|cache|handle' Sources` → hanya komentar + `FileHandle` baca untuk fingerprint (`ProjectStore.swift:185-193`), bukan state tersimpan |
| FlowGraph tidak Codable | Ya | `FlowGraph.swift:29`; serialisasi lewat `WorkflowDocument` |

Catatan (c-1): `NodeExecutionStatus` ada di modul Domain, bukan di Application/runtime; ini masih dapat diterima karena status bukan bagian kontrak persistensi, tetapi penempatannya sebaiknya di layer runtime saat slice 1.2/1.3 dibuat.

---

### B. Deliverables P1 vs Spek

Acuan deliverable: `Spek:1203-1210`.

| Deliverable Spek | Status | Bukti / catatan |
|---|---|---|
| Project format and migration version | **Sebagian** | `ProjectSchema.current = 1` (`ProjectModels.swift:18-21`); gate versi + stub migrasi (`ProjectStore.swift:163-170`). Tetapi belum ada backup pra-migrasi (baru relevan saat v2) dan atomicity package-level belum ada (M-2) |
| Project create/open/save | **Sebagian** | `save`/`open` ada; `create` = save pertama (`createDirectory` + tiga file, `ProjectStore.swift:82-91`); `close` tidak ada. Validasi hilang (B-1) |
| Source reference and relink | **Terpenuhi dengan batasan** | `SourceReference` + `SourceFingerprint` (`ProjectModels.swift:50-132`); `checkSources`/`relink` (`ProjectStore.swift:204-234`); test `ProjectStoreTests.swift:110-164`. Bookmark sengaja ditunda oleh keputusan owner (`docs/phase-1/plan.md:23`) |
| Domain models | **Sebagian** | Model ada (`Models.swift:12-183`), tetapi `FlowEdge` menyimpang dari Spek §5.3: tidak ada port ID (M-1) |
| Graph validation and cycle detection | **Sebagian** | Library validasi lengkap (`GraphValidator.swift:7-70`), siklus tertangkap (`FlowGraph.swift:82`); tetapi tidak terintegrasi ke save/open (B-1) |
| Basic application composition and navigation | **Belum ada** | Tidak ada target app/`Sources/App`; dijadwalkan slice 1.3 (`docs/phase-1/plan.md:47-52`). Sesuai instruksi review: bukan temuan, tetapi board tidak punya card untuk slice 1.2/1.3 (m-4) |
| Theme and reusable controls | **Belum ada implementasi** | Design tokens FROZEN (`docs/design/FROZEN.md`), tetapi belum ada kode tema/kontrol; slice 1.3 |

**M-1 (MAJOR) — Model `FlowEdge` menyimpang dari kontrak persisten Spek §5.3.**

- Spek §5.3 mendefinisikan `FlowEdge` dengan `sourceNodeID`, `sourcePortID`, `targetNodeID`, `targetPortID` (`Spek:699-705`).
- Implementasi hanya `source`/`target` dan `id` turunan string (`Models.swift:158-167`).
- Konsekuensi konkret: seorang `join` punya dua input, dan Spek §4.5 membedakan *left input* dan *right input* (`Spek:532-534`). Tanpa `targetPortID`, `inputs(of:)` hanya mengembalikan edge dalam urutan array (`FlowGraph.swift:101-103`); format tidak menyimpan port mana pun (`WorkflowDocument` menyimpan `edges` apa adanya, `ProjectModels.swift:150`), sehingga konsumen harus menebak input kiri/kanan dari urutan dan tidak ada validasi yang mengikat urutan itu ke port.
- Aturan Spek §3.3 *Node port compatibility MUST be validated* (`Spek:308`) juga tidak dapat dipenuhi; validator hanya menghitung jumlah input (`GraphValidator.swift:33-47`).
- Karena schema v1 sudah menjadi kontrak format, perbaikan setelah P1 memaksa kenaikan versi + migrasi. Disarankan diselesaikan **sebelum** tag `p1-gate`; jika ditunda, wajib DEC-BRIEF owner + rencana schema v2.

**m-13 (MINOR) — `ProjectSnapshot` belum memuat seluruh isi project Spek §4.1.**

Spek §4.1 menyebut project menyimpan UI preferences, last known execution metadata, dan optional learning progress (`Spek:404-412`). Snapshot hanya manifest/sources/workflow (`ProjectModels.swift:170-182`). Untuk P1 ini bisa diterima sebagai penundaan eksplisit, tetapi belum tercatat sebagai keputusan; setidaknya UI prefs perlu payload saat slice 1.3.

**m-14 (MINOR) — Kelengkapan vocabulary operasi.**

- `NullPolicy` hanya `keep/replace(value)/removeRows` (`Models.swift:98-102`), sedangkan Spek §4.4 juga menyebut *replace numeric nulls with selected statistic* (`Spek:503`). Belum ada representasi config untuk itu.
- `splitColumn` belum punya setting *behavior for missing segments* yang diminta Spek §4.4 (`Spek:521-524`); hanya delimiter + outputNames (`Models.swift:129`).
- `selectColumns` hanya 'retain'; mode 'remove' tidak eksplisit (dapat disimulasikan dengan daftar retain, tetapi tidak terdokumentasi).

**m-4 (MINOR) — Board tidak melacak slice 1.2/1.3.**

`docs/phase-1/plan.md:41-52` mendefinisikan slice 1.2 (lifecycle/autosave/undo) dan 1.3 (app shell + theme), tetapi `docs/implementation/TASKS.md:12-19` hanya punya P1-001..005 + gate. Akibatnya gate P1 diajukan sementara dua deliverable Phase 1 (app composition/navigation, theme/controls) belum punya card. Ini bukan temuan implementasi (sesuai instruksi review), tetapi gap perencanaan yang harus ditutup sebelum P1 dinyatakan selesai.

**m-9 (MINOR) — Gate versi schema tidak simetris.**

- `open()` menolak `schemaVersion > current` (`ProjectStore.swift:165-167`), tetapi menerima `0`/negatif tanpa error karena tidak ada cabang `< 1` (`ProjectStore.swift:168-169`).
- `save()` tidak menegakkan `snapshot.manifest.schemaVersion == ProjectStore.schemaVersion`; caller dapat menulis versi 99 yang kemudian ditolak oleh build sendiri (`ProjectStore.swift:80-92`).

**m-10 (MINOR) — Sumber inaccessible dan relink id tak dikenal.**

- `checkSources` memakai `fileExists` lalu `fingerprint` (`ProjectStore.swift:204-214`); file yang ada tetapi tidak dapat dibaca akan jatuh ke `.changed`, bukan status *inaccessible* yang diminta Spek §4.1 (`Spek:419`). `SourceStatus` hanya ok/changed/missing (`ProjectStore.swift:40-44`).
- `relink` untuk `id` yang tidak ada mengembalikan snapshot apa adanya tanpa error (`ProjectStore.swift:228-230`) — kegagalan senyap.

**c-7 (CATATAN) — Bentuk model persisten tidak identik §5.3.** `FlowNode` memakai `operation: Operation?` (`Models.swift:143`) alih-alih `configuration: NodeConfiguration`, dan tipe sumber bernama `SourceReference` (`ProjectModels.swift:114-132`) alih-alih `DatasetReference`. Secara semantik cukup untuk P1, tetapi kontrak schema sebaiknya didokumentasikan sebelum tag agar tidak menjadi migrasi tak sengaja.

---

### C. Test matrix plan §4 — pemetaan dan kekuatan assertion

Acuan: `docs/phase-1/plan.md:60-84`. Jumlah test aktual terverifikasi dari `swift test`: 23 + 12 + 8 = 43.

#### C.1 DomainTests (12 item)

| # | Item plan | Test aktual | Status |
|---|---|---|---|
| 1 | Empty graph validates clean | `TestMatrixP1Tests.testMatrix1EmptyGraphValidatesClean` | Tercakup |
| 2 | Valid linear DAG clean | `TestMatrixP1Tests.testMatrix2LinearDAGValidatesClean` | Tercakup |
| 3 | Cycle A→B→C→A ditolak | `DomainTests.testConnectRejectsTransitiveCycle` (+ `testConnectRejectsDirectCycle`, `testValidatorDetectsCycleConstructedDirectly`, `testTopologicalOrderReturnsNilOnCycle`) | Tercakup |
| 4 | Output tidak boleh source | `DomainTests.testConnectRejectsOutputNodeAsSource`; `TestMatrixP1Tests.testMatrix4ValidatorRejectsOutputNodeAsSource` | Tercakup (connect + validator) |
| 5 | Input tidak boleh target | `DomainTests.testConnectRejectsInputNodeAsTarget`; `TestMatrixP1Tests.testMatrix5ValidatorRejectsInputNodeAsTarget` | Tercakup |
| 6 | Join tepat 2 input; input ke-3 ditolak | `DomainTests.testConnectAllowsJoinBuiltIncrementally`, `testConnectRejectsThirdInputToJoin`, `testValidatorFlagsIncompleteJoin`, `testValidatorAcceptsTwoInputJoin` | Tercakup |
| 7 | Union ≥2; 1 input gagal validasi | `TestMatrixP1Tests.testMatrix7UnionWithSingleInputFailsFullValidation`, `testMatrix7UnionAcceptsMoreThanTwoInputsAndValidatesClean` | Tercakup |
| 8 | Duplicate edge ditolak | `DomainTests.testConnectRejectsDuplicateEdge`; `TestMatrixP1Tests.testMatrix8ValidatorDetectsDuplicateEdge` | Tercakup |
| 9 | Edge ke node hilang ditolak | `TestMatrixP1Tests.testMatrix9ValidatorDetectsEdgeToMissingNode` | **Lemah** (hanya target ghost; source ghost tidak diuji) — m-11 |
| 10 | Topological order diamond DAG | `TestMatrixP1Tests.testMatrix10DiamondTopologicalOrderAncestorsBeforeTarget` | Tercakup (sink `join`; deviasi `output` didokumentasikan di `STATE.md:35`) |
| 11 | dirtySet: config/position/fingerprint/removal | `DomainTests.testDirtySetConfigurationChangedIncludesNodeAndDownstream`, `testDirtySetPositionChangedIsEmpty`, `testDirtySetNodeRemovedExcludesRemovedNode`; `TestMatrixP1Tests.testMatrix11DirtySetFingerprintChangeCoversSourceAndDownstream` | Tercakup untuk 4 sub-kasus; `.edgeChanged` tidak diuji (m-11) |
| 12 | Operation Codable round-trip semua case | `TestMatrixP1Tests.testMatrix12OperationRoundTripForEveryCase` (9/9 case), `testMatrix12NestedOperationVocabularyRoundTrips`; `DomainTests.testOperationCodableRoundTrip` | Tercakup |

#### C.2 PersistenceTests (8 item)

| # | Item plan | Test aktual | Status |
|---|---|---|---|
| 1 | Save → open round-trip manifest/sources/workflow | `ProjectStoreTests.testSaveOpenRoundTripPreservesManifestSourcesWorkflow` | Tercakup |
| 2 | Source unchanged → unchanged | `testUnchangedSourceDetectedAsUnchanged` | Tercakup |
| 3 | Source modified (size/mtime) → changed | `testModifiedSourceDetectedAsChanged` | Tercakup, tetapi mengubah size + mtime + content-hash sekaligus — tidak mengisolasi dimensi (m-12) |
| 4 | Missing source + relink update reference/fingerprint | `testMissingSourceDetectedAndRelinkUpdatesReferenceAndFingerprint` | Tercakup |
| 5 | Future schema → `unsupportedSchemaVersion` (no partial state) | `testUnknownFutureSchemaVersionRejected` | Tercakup untuk error; klaim *no partial state* tidak benar-benar di-assert (open throw, tidak ada pengamatan state) — m-12 |
| 6 | Corrupt workflow → `corruptProject` no crash | `testCorruptWorkflowFailsCleanly` | Tercakup |
| 7 | Atomic save: no `.tmp`, never tears previous project | `testAtomicSaveLeavesNoTmpLeftoversAndNeverTearsPreviousProject` | **Lemah** — dua save snapshot identik; tidak ada fault injection/crash; tidak membuktikan atomicity package-level (M-2/m-12) |
| 8 | Empty project round-trip | `testEmptyProjectRoundTrips` | Tercakup |

**M-6 (MAJOR)** sudah dijelaskan di A.1: tidak ada item matriks untuk *reopen lalu validasi*, padahal itu kriteria exit. Ini gap matriks, bukan sekadar gap kode.

**m-11 (MINOR) — Cakupan assertion Domain lemah di dua titik.**

- Item 9 hanya menguji edge ke target yang hilang (`TestMatrixP1Tests.swift:121-127`); `GraphValidator` juga memeriksa source (`GraphValidator.swift:11-14`) tetapi tidak ada test untuk source ghost.
- `GraphChange.edgeChanged` (`FlowGraph.swift:23`) mengembalikan **semua node** (`FlowGraph.swift:163-166`) dan tidak diuji; perilaku konservatif ini belum terdokumentasi sebagai keputusan.

**m-12 (MINOR) — Assertion Persistence item 5/7 lemah.**

- `testAtomicSaveLeavesNoTmpLeftoversAndNeverTearsPreviousProject` (`ProjectStoreTests.swift:199-211`) hanya memanggil `save` dua kali dengan snapshot yang sama lalu membuka ulang. Tidak ada simulasi kegagalan di tengah penulisan, tidak ada perbedaan isi antar-file, sehingga tidak dapat membuktikan klaim *never tears the previous project*.
- `testUnknownFutureSchemaVersionRejected` (`ProjectStoreTests.swift:171-177`) hanya menegaskan throw; tidak memeriksa bahwa tidak ada state/temp yang tertinggal.

**m-15 (MINOR) — Test yang absen di luar matriks (relevan untuk P1):** schemaVersion 0/negatif, `sources.json` hilang/rusak (hanya workflow yang diuji), relink id tak dikenal, source tidak dapat dibaca, dan pemanggilan `save` dengan graph tidak valid.

---

### D. `bash scripts/verify.sh`

Perintah dijalankan di root repo pada commit `2b18ea8`, output lengkap disimpan sementara di `/tmp/dps-verify.out` (tidak masuk repo); kutipan relevan:

```text
$ bash scripts/verify.sh
verify: swift build
[0/1] Planning build
Building for debugging...
Build complete! (13.13s)
verify: swift test
...
Test Suite 'DomainTests' passed
    Executed 23 tests, with 0 failures (0 unexpected) in 0.175 (0.203) seconds
Test Suite 'ProjectStoreTests' passed
    Executed 8 tests, with 0 failures (0 unexpected) in 1.628 (1.639) seconds
Test Suite 'TestMatrixP1Tests' passed
    Executed 12 tests, with 0 failures (0 unexpected) in 0.061 (0.065) seconds
Test Suite 'All tests' passed
    Executed 43 tests, with 0 failures (0 unexpected) in 1.864 (1.907) seconds
EXIT=0
```

**Hasil apa adanya: 43 test, 43 lulus, 0 gagal, exit code 0.** `swift build` sukses; tidak ada `error:`/`warning:` yang tertangkap filter output. Angka ini konsisten dengan klaim STATE.md (`STATE.md:26`) dan TASKS.md (`TASKS.md:17`).

Catatan: verifikasi hanya membuktikan test yang ada lulus; ia **tidak** membuktikan exit criterion *validated on open* karena tidak ada test untuk itu (M-6).

---

### E. QA visual Design Foundation (aturan C6)

Metode: `docs/design/shell.html` disajikan via HTTP lokal dan dirender di browser Chromium (viewport 1280×800), light + dark; nilai layout/warna diukur via `getComputedStyle`/`getBoundingClientRect`. Screenshot light/dark diperiksa visual. Rendering native SwiftUI belum ada (slice 1.3), jadi QA ini terbatas pada prototype + tokens.

#### E.1 Yang terpenuhi

| Item Spek §3.1/§3.7 | Bukti |
|---|---|
| 4 region fungsional | Toolbar (`shell.html:320-358`), sidebar (`360-411`), canvas (`413-495`), inspector (`497-588`); grid 52px + 240/1fr/320 (`shell.html:88-100`) |
| Toolbar: project + save status, Add Data, Add Step, Run, Undo/Redo, Export, Learner Mode | `shell.html:322-357` (sesuai §3.1.1; Undo/Redo disabled state wajar untuk prototype) |
| Sidebar: Data Sources + Flow outline; sumber dengan status ok/warn | `shell.html:363-410`; `src-row`/`flow-row` |
| Canvas: node, edge, selection, zoom hint, status node | `shell.html:415-494`; node card 168px + garis kiri 3px + ikon 22px + badge status sudut (`210-241`) — sesuai revisi FROZEN (`FROZEN.md:4`) |
| Inspector: Config/Preview/Profile, pagination + row/col status, null dibedakan | `shell.html:500-587`; preview `1–8 dari 11,742 baris · 6 kolom` (`533`), `null` italic (`547`) |
| Light + dark | `.theme-dark` (`shell.html:49-75`); toggle berfungsi; screenshot dark diperiksa — tidak ada token yang jelas tidak ter-override |
| Palet node 11 NodeKind | `tokens.md:45-59` vs `Models.swift:26-37` — 11/11 cocok; `shell.html:28-38` & `63-73` cocok hex |
| State vocabulary 9 status | `tokens.md:63-73` vs `Models.swift:173-183` — 9/9 cocok |
| Monospaced digits untuk count/durasi | `.mono` (`shell.html:86`), angka baris/kolom memakai `mono` |

#### E.2 Temuan

**M-3 (MAJOR) — Shell tidak adaptif pada ukuran jendela minimum (§3.1).**

Spek §3.1: layout *MUST adapt to available window size rather than forcing every panel to remain visible at full width*; sidebar *can collapse*; inspector *can be resized or collapsed*; pada ukuran minimum *secondary panels may collapse into tabs* (`Spek:209,231,243,250`).

Bukti terukur:
- `shell.html:93` menetapkan `.app { min-width: 1100px; }`; `shell.html:96-97` mengunci tiga kolom 240px / 1fr / 320px tanpa kontrol collapse/resize dan tanpa breakpoint.
- Saat lebar app dipaksa 1100 px: `inspector.right = 1269.9` dan `document.scrollWidth = 1280` (overflow horizontal 180 px), `canvas.width = 709.9` (bukan 540) karena `flow-svg` berukuran tetap 720 px (`shell.html:206`) menjadi min-content grid. Node `Result` berakhir di x=954 sementara canvas berakhir di x=949.9 → terpotong.
- Tidak ada tombol collapse sidebar/inspector, tidak ada tab fallback; bertentangan dengan §3.1 dan target minimum 1100×700 (`tokens.md:99`).

**M-4 (MAJOR) — Klaim kontras AA di tokens.md tidak benar.**

`tokens.md:38`: *teks selalu diuji AA (≥4.5:1) di kedua tema*. Perhitungan WCAG pada pasangan token yang benar-benar dipakai sebagai teks:

| Pasangan | Rasio | AA 4.5:1 |
|---|---|---|
| `text-tertiary` #98989D on surface #FFFFFF (light) | **2.87:1** | Gagal |
| `accent` #007AFF sebagai teks on #FFFFFF (light) | **4.02:1** | Gagal |
| `success` #34C759 sebagai teks on #FFFFFF (light) | **2.22:1** | Gagal |
| `warning` #FF9500 sebagai teks on #FFFFFF (light) | **2.20:1** | Gagal |
| `error` #FF3B30 sebagai teks on #FFFFFF (light) | **3.55:1** | Gagal |
| `text-tertiary` #7C7C81 on surface #262626 (dark) | **3.64:1** | Gagal |
| putih #FFFFFF on `accent` #007AFF (tombol primer) | **4.02:1** | Gagal |
| putih #FFFFFF on `accent` #0A84FF (dark) | **3.65:1** | Gagal |
| `text-secondary` #6E6E73 on #FFFFFF | 5.07:1 | Lulus |
| `text-primary` #1D1D1F on #FFFFFF | 16.83:1 | Lulus |

Contoh pemakaian nyata yang gagal: `.tab.active { color: var(--ds-accent) }` 13px (`shell.html:257`); status *● berhasil* memakai `color:var(--ds-success)` 13px (`shell.html:511`); hint 11px memakai `text-tertiary` (`shell.html:152,203,313`). Ini bukan sekadar angka di dokumen — prototype benar-benar menampilkannya. Perbaikan: token teks terpisah yang lebih gelap untuk accent/success/warning/error di light (mis. `#0057B8`, `#1F7A32`, `#9A5300`, `#B3261E`), text-tertiary lebih gelap (≥#76767B), atau turunkan klaim AA menjadi *AA untuk teks primer/sekunder; status memakai ikon+teks dan bukan teks berwarna*. Keputusan ini harus lewat review owner (C5).

**M-5 (MAJOR) — Aksesibilitas keyboard prototype belum memenuhi §3.8/C6.**

- Tab inspector adalah `<span class="tab" onclick=...>` tanpa `role`, tanpa `tabindex`, tanpa `aria-selected` (`shell.html:500-503`). Hasil pengukuran: ketiga tab `tabIndex = -1` → tidak dapat dicapai keyboard.
- `tokens.md:100` mendefinisikan `focus/ring` (outline 2px accent, offset 1px), tetapi `shell.html` tidak memiliki satu pun aturan `:focus-visible`/`:focus`; token focus tidak diterapkan.
- Spek §3.8: *Core actions must be available by keyboard; Selection and focus must be visually apparent* (`Spek:390-391`). C6 mewajibkan keyboard-only walkthrough.

**m-5 (MINOR) — Ketidaklengkapan kontrak token antara tokens.md dan shell.html.**

| Token di `tokens.md` | Di `shell.html` | Dampak |
|---|---|---|
| `chart/1..6` (`tokens.md:110-117`) | **Tidak ada** `--ds-chart-1..6`; hanya fallback `var(--ds-chart, var(--ds-accent))` (`shell.html:311`) | Semua bar histogram non-missing memakai accent yang sama — diukur `rgb(0,122,255)` (accent light) untuk 8 bar + 1 `missing-bar` transparan; palet chart tidak terbukti |
| `radius/pill = 999` (`tokens.md:90`) | Tidak ada `--ds-radius-pill`; hard-code `999px` (`shell.html:112,168,175,296`) | Token contract tidak lengkap |
| `control/height = 22/28` (`tokens.md:97`) | `--ds-control-h: 22px` didefinisikan (`shell.html:44`) tetapi **tidak dipakai**; tombol hard-code 28/22 | Token tidak menjadi sumber tunggal |
| Tipografi 16/13/13/11/12 (`tokens.md:79-83`) | Hard-code `12.5px` node title (`236`), `10px` tag/chip (`110,296`), `9px` bar label (`313`) | Ukuran di luar skala token |
| Spacing scale 4/8/12/16/24/32 | Banyak hard-code 6px/7px/5px/3px (`shell.html:158,259,288,310`) | Kontrak spacing tidak ketat |

**m-6 (MINOR) — `tokens.md` nilai success ambigu.**

`tokens.md:34` menulis light `#28A745→systemGreen #34C759` (dua nilai tanpa keputusan), sedangkan `shell.html:24` memakai `#34C759`. Pilih satu nilai/nama sistem dan catat di FROZEN.

**m-7 (MINOR) — Flow Outline tidak konsisten dengan topologi canvas.**

`Flow Outline` menyebut `5 langkah` dan menempatkan `4 · Remove duplicates` sebelum `5 · Result` (`shell.html:384-409`), padahal node dedupe berstatus `disabled` dan tidak tersambung (`shell.html:479-487`), sedangkan `Result` terhubung langsung dari `Join` (`shell.html:425,459-466`). `Load customers` (input kedua) tidak muncul di outline, sementara `Load orders` (sumber) dihitung sebagai langkah 1. Outline seharusnya mencerminkan graph (termasuk node nonaktif/terputus) atau menandai statusnya.

**m-8 (MINOR) — Toolbar/inspector belum lengkap terhadap §3.1.**

- Toolbar tidak menampilkan state `Cancel` (Spek: *Run / Cancel*, `Spek:221`); hanya `Run` (`shell.html:335-338`).
- Region inspector belum punya *Results / diagnostics* (`Spek:242`); hanya Config/Preview/Profile.
- *Panel sizes SHOULD persist per project or user preference* (`Spek:249`) tidak tercermin di prototype (wajar untuk prototype, tetapi belum dicatat sebagai backlog).

#### E.3 Yang TIDAK TERVERIFIKASI

- Render native SwiftUI/AppKit, screenshot app, VoiceOver, system text sizing, dan long-session: **TIDAK TERVERIFIKASI** — belum ada app target (slice 1.3).
- Perilaku panel resize/collapse: **TIDAK TERVERIFIKASI** — tidak diimplementasikan di prototype.
- Prototype 1280×820 penuh: browser diukur pada 1280×800 (tinggi viewport); perbedaan 20 px tidak material untuk temuan.

---

### F. Protokol dan ledger

#### F.1 Commit history vs card

| Card | Commit | Isi commit (stat) | Konsisten? |
|---|---|---|---|
| TASK-P1-001 | `bcc5044` (+ `94405c7` ledger P1-001/002) | baseline repo, `.gitignore`, `scripts/verify.sh`, docs/spikes | Ya |
| TASK-P1-002 | `91de1fb` | `Package.swift`, 3 file Domain, `DomainTests.swift` (23 test) | Ya |
| TASK-P1-003 | `2469903` (+ `09095ec` bukti commit) | `ProjectModels.swift`, `ProjectStore.swift`, `ProjectStoreTests.swift` (8 test), Package update | Ya |
| TASK-P1-004 | `f5a931a` | hanya menambah `TestMatrixP1Tests.swift` (200 baris) + ledger; tidak mengubah test lama | Ya (A4 terjaga) |
| TASK-P1-005 | `141000e` (draft) + `5150133` (status) + `2b18ea8` (revisi label + FROZEN) | `tokens.md`, `shell.html`, `FROZEN.md` | Ya |
| TASK-P1-GATE | belum ada | — | Wajar; gate belum lulus |

`git tag -l` kosong — tag `p1-gate` belum dibuat (memang seharusnya setelah gate lulus). `git status --porcelain` bersih sebelum review.

#### F.2 Konsistensi STATE.md / TASKS.md dengan bukti

**Yang konsisten dan terverifikasi:**
- `STATE.md:26` klaim 43/43 (35 Domain + 8 Persistence) → terverifikasi (`swift test` 23+12+8).
- `STATE.md:27` klaim revisi label node (168px, ikon 22px, badge sudut) → terverifikasi di `shell.html:210-241` dan screenshot.
- `STATE.md:35` mencatat jujur bahwa validasi graph saat open belum dipanggil → terverifikasi di kode; sayangnya ini justru bukti exit criterion belum terpenuhi.
- `STATE.md:35` klaim SHA-256 head/tail 4KB; `STATE.md:25` klaim `.uuid.tmp` + `replaceItemAt` → terverifikasi di `ProjectStore.swift:97-107,185-197`.

**m-1 (MINOR) — `Card Berikutnya` di STATE.md basi.**

`STATE.md:52` masih menyebut `TASK-P1-003` sebagai card berikutnya, padahal P1-003..005 selesai dan card berikutnya adalah `TASK-P1-GATE` (`TASKS.md:19`; `STATE.md:33`). Ini melanggar semangat protokol §5.3 (handoff harus menunjuk satu card yang benar) dan berisiko sesi berikutnya mengulang P1-003.

**m-2 (MINOR) — TASKS.md P1-003 tanpa referensi commit.**

`TASKS.md:16` berstatus `DONE` tanpa commit (`STATE.md:25` punya `2469903`), sedangkan P1-001/002/004/005 mencantumkan commit. Konsistensi bukti antar-baris kurang.

**m-3 (MINOR) — `docs/phase-1/plan.md` tidak diperbarui setelah eksekusi.**

Header masih `APPROVED, NOT YET EXECUTED` / *execution not started* (`plan.md:1-3`), padahal P1 sudah dieksekusi. Nama file test di matriks (`FlowGraphTests.swift`, `ProjectStoreTests.swift`, `plan.md:38-39`) tidak sama dengan aktual (`DomainTests.swift` + `TestMatrixP1Tests.swift`; `ProjectStoreTests.swift` benar).

**m-16 (MINOR) — `TASKS.md` gate card menyebut tag `p1-gate`** tetapi belum ada mekanisme/commit yang mendokumentasikan kapan tag dibuat; tambahkan langkah eksplisit setelah gate PASS.

#### F.3 Kepatuhan aturan keras

- **§7 anti self-review:** review dilakukan di sesi/agent berbeda; tidak ada bukti penulis P1 melakukan gate ini (`TASKS.md:19` masih TODO sebelum review; tidak ada laporan gate lama). **TERPENUHI**.
- **§7 baris 123 (temuan masuk STATE.md):** tidak dijalankan pada sesi ini karena aturan tugas review membatasi perubahan hanya pada laporan ini; temuan di laporan ini harus dipindahkan ke STATE.md/backlog oleh sesi perbaikan. **CATATAN KEPATUHAN**, bukan pelanggaran kode.
- **A4 (tidak menyetel test):** `git show f5a931a --stat` menunjukkan hanya penambahan `TestMatrixP1Tests.swift`; `DomainTests.swift` tidak berubah sejak `91de1fb`. **TERPENUHI**.
- **A6 (dependency baru = ADR):** `Package.swift:12-17` tidak punya dependency SPM; CryptoKit adalah framework sistem (dijelaskan `STATE.md:35`). **TIDAK ADA PELANGGARAN**.
- **B1 (scope):** perubahan hanya pada file yang relevan card; `docs/phase-1/draft` tidak dihapus (masih ada, tidak menjadi bagian build). CATATAN: draft `.DS_Store`/`Sources/.DS_Store` ada di filesystem tetapi di-ignore `.gitignore:2` — tidak masuk repo.

---

## 3. Register Temuan (konsolidasi)

| ID | Kelas | Temuan | Bukti utama |
|---|---|---|---|
| B-1 | **BLOCKER** | Validasi graph tidak dijalankan di `open()`/`save()`; `GraphValidator` hanya dipakai test; project invalid bisa disimpan & dibuka tanpa peringatan | `ProjectStore.swift:82-92,114-153`; `ProjectModels.swift:155-161`; grep `asGraph`/`validate` di Sources |
| M-1 | MAJOR | `FlowEdge` tanpa `sourcePortID`/`targetPortID`; join kiri/kanan & port compatibility tidak ter-representasi/tervalidasi; risiko schema v2 | `Models.swift:158-167` vs `Spek:699-705`; `GraphValidator.swift:33-47` |
| M-2 | MAJOR | Atomicity per-file, bukan per-package; crash antar-file bisa meninggalkan paket campuran versi; test 7 tidak membuktikannya | `ProjectStore.swift:85-91`; `ProjectStoreTests.swift:199-211` |
| M-3 | MAJOR | Shell tidak adaptif pada 1100×700; scrollWidth 1280 pada app 1100; tidak ada collapse/resize/tab fallback | `shell.html:93,96-97,206`; pengukuran DOM (inspector.right 1269.9) |
| M-4 | MAJOR | Klaim AA tokens.md tidak benar untuk tertiary/accent/success/warning/error sebagai teks; tombol primer putih-on-accent <4.5 | `tokens.md:38`; `shell.html:257,511`; perhitungan rasio |
| M-5 | MAJOR | Tab inspector `<span>` non-focusable; token focus ring tidak diterapkan; keyboard-only walkthrough gagal | `shell.html:500-503`; `tokens.md:100`; pengukuran `tabIndex=-1` |
| M-6 | MAJOR | Test matrix tidak memuat *reopen → validate*, padahal itu exit criterion; tidak ada bukti otomatis | `plan.md:76-84`; `ProjectStoreTests.swift` |
| m-1 | MINOR | STATE `Card Berikutnya` masih P1-003 | `STATE.md:52` |
| m-2 | MINOR | TASKS P1-003 tanpa commit | `TASKS.md:16` |
| m-3 | MINOR | `plan.md` stale (`NOT YET EXECUTED`, nama test lama) | `plan.md:1-3,38-39` |
| m-4 | MINOR | Board tidak punya card slice 1.2/1.3; dua deliverable Phase 1 belum terlacak | `TASKS.md:12-19`; `plan.md:41-52` |
| m-5 | MINOR | Token contract tidak lengkap: chart palette tidak ada di HTML, radius pill, control height, tipografi/spacing hard-code | `tokens.md:90-119`; `shell.html:44,110-113,206,236,296,311` |
| m-6 | MINOR | Nilai `success` light ambigu di tokens | `tokens.md:34`; `shell.html:24` |
| m-7 | MINOR | Flow Outline tidak konsisten dengan topologi canvas (urutan, sumber, node disabled) | `shell.html:384-409,425,459-487` |
| m-8 | MINOR | Toolbar tanpa state Cancel; inspector tanpa Results/diagnostics; panel size persistence belum ada | `shell.html:335-338,497-588` vs `Spek:221,242,249` |
| m-9 | MINOR | `open` menerima schemaVersion ≤0; `save` menerima versi masa depan | `ProjectStore.swift:80-92,165-169` |
| m-10 | MINOR | Source inaccessible tidak dibedakan; relink id tak dikenal silent | `ProjectStore.swift:40-44,204-214,228-230` |
| m-11 | MINOR | Domain item 9 hanya target ghost; `.edgeChanged` tak diuji | `TestMatrixP1Tests.swift:121-127`; `FlowGraph.swift:163-166` |
| m-12 | MINOR | Assertion Persistence 5/7 lemah (partial state, crash/fault injection) | `ProjectStoreTests.swift:171-177,199-211` |
| m-13 | MINOR | Snapshot belum memuat UI prefs/learning/last execution metadata §4.1 | `ProjectModels.swift:170-182`; `Spek:404-412` |
| m-14 | MINOR | Vocabulary operasi belum lengkap (null statistic, split missing-segment) | `Models.swift:98-102,129`; `Spek:503,521-524` |
| m-15 | MINOR | Test absen: schema 0, sources.json corrupt, relink unknown, source unreadable, save invalid graph | Test suite saat ini |
| m-16 | MINOR | Card gate menyebut tag `p1-gate` tanpa langkah/timestamp pembuatan tag yang eksplisit | `TASKS.md:19` |
| c-1 | CATATAN | Bookmark/security-scoped sengaja ditunda (keputusan owner) | `plan.md:23` |
| c-2 | CATATAN | Backup pra-migrasi belum ada; baru wajib saat schema v2 | `ProjectStore.swift:157-170` |
| c-3 | CATATAN | `addEdgeUnsafe` publik + `asGraph()` memakainya; bypass aturan `connect()` | `FlowGraph.swift:44-46`; `ProjectModels.swift:159` |
| c-4 | CATATAN | App target/Xcode/theme implementation belum ada (slice 1.3) | `plan.md:47-52` |
| c-5 | CATATAN | Native UI/VoiceOver/long-session TIDAK TERVERIFIKASI | Tidak ada app target |
| c-6 | CATATAN | Tag `p1-gate` belum ada; tepat dibuat setelah PASS | `git tag -l` kosong |
| c-7 | CATATAN | `FlowNode.operation` vs `configuration: NodeConfiguration`; `SourceReference` vs `DatasetReference` | `Models.swift:143`; `ProjectModels.swift:114-132` vs `Spek:690-713` |

---

## 4. Verdict

## **GATE FAIL**

Exit criteria P1 **belum terpenuhi**. Satu BLOCKER bersifat kontraktual dan tidak dapat dianggap sebagai backlog: Spek §8.1 mewajibkan project *divalidasi saat dibuka*, dan kriteria exit P1 menyebut *validated* secara eksplisit. Saat ini tidak ada jalur kode yang memvalidasi graph saat open/save; `GraphValidator` hanya hidup di test. Catatan STATE.md yang mengusulkan penundaan ke slice 1.2 belum diratifikasi owner melalui DEC-BRIEF, sehingga gate tidak boleh lulus atas dasar penundaan tersebut.

**Syarat minimum untuk `GATE PASS` (semua wajib):**

1. **Perbaiki B-1.** Panggil validasi graph pada `ProjectStore.open()` (atau use case lifecycle yang benar-benar dipanggil open) dan pada jalur save; hasilkan `ProjectValidation` dengan pemisahan **blocking error vs warning** agar graph yang sedang dibangun tidak ditolak. Sertakan test: (a) save graph valid → open → tidak ada issue; (b) save/open graph dengan siklus/edge duplikat → issue blocking dilaporkan (bukan crash, bukan silent); (c) graph dengan node belum tersambung → warning, bukan error open.
2. **Tutup M-6.** Tambahkan item test matrix eksplisit *reopen → validate* dan jalankan lewat `scripts/verify.sh`; jangan hanya menambah test unit validator.
3. **Putuskan M-1 sebelum tag `p1-gate`.** Tambahkan `sourcePortID`/`targetPortID` (atau representasi eksplisit input kiri/kanan) + serialisasi + validasi port; jika sengaja ditunda, catat DEC-BRIEF owner + rencana schema v2/migrasi. Rekomendasi kuat: selesaikan sekarang karena belum ada project pengguna nyata.
4. **Perbaiki atau ratifikasi M-2.** Terapkan atomicity package-level (tulis ke staging directory lalu swap) atau dokumentasikan batasan per-file + backup/recovery, dan perkuat test item 7 dengan fault injection.
5. **Perbaiki M-3/M-4/M-5 dan re-freeze desain.** Shell harus punya perilaku collapse/resize/tab fallback pada 1100×700; token kontras diperbaiki atau klaim AA dikoreksi; tab inspector dibuat keyboard-focusable dan focus ring diterapkan. Karena Design Foundation adalah kontrak visual (C5), perubahan ini butuh review owner dan entri baru di `FROZEN.md`.
6. **Perbarui ledger.** STATE.md (`Card Berikutnya` → `TASK-P1-GATE`/remediasi, catat temuan gate), TASKS.md (commit P1-003, tambah card slice 1.2/1.3), dan `docs/phase-1/plan.md` (status eksekusi + nama test aktual).

**Di luar syarat minimum gate:** m-5..m-16 dan c-1..c-7 — boleh tetap backlog. m-1..m-4 sudah tercakup oleh syarat 6 (ledger + card slice 1.2/1.3).

---

## 5. Rekomendasi Langkah Berikutnya

1. **Sesi perbaikan (bukan sesi reviewer ini)** membuat card remediasi `TASK-P1-FIX-01` untuk B-1 + M-6, dengan cakupan eksklusif `ProjectStore`/`ProjectValidation` + test; update STATE/TASKS; commit menyebut card.
2. **Sesi desain terpisah** menangani M-3/M-4/M-5 + m-5/m-6/m-7, lalu owner review dan update `FROZEN.md` (C5/C6). Jangan gabung dengan perbaikan domain (S6).
3. **Owner memutuskan** M-1 (port ID sekarang vs schema v2) dan M-2 (atomicity package-level vs documented limitation) melalui `docs/plan/decision-log.md`/DEC-BRIEF; tanpa keputusan, keduanya tetap BLOCKER-adjacent untuk gate berikutnya.
4. Setelah semua syarat beres: jalankan `bash scripts/verify.sh` (target 43+ test baru hijau), review ulang oleh sesi independen, baru buat tag `p1-gate` dan ubah `TASK-P1-GATE` → `DONE`.
5. **Jangan** menandai gate ini PASS sebagian; verdict tetap `GATE FAIL` sampai minimal B-1 + M-6 + keputusan M-1/M-2 + perbaikan desain terverifikasi.

---

### Lampiran — Perintah yang dijalankan reviewer

```text
git log --oneline                       # 9 commit, P1-001..P1-005 terpetakan
git status --short                      # bersih sebelum review
git tag -l                              # kosong
bash scripts/verify.sh                  # EXIT=0, 43/43 test
grep -rn 'asGraph|GraphValidator|validate(' Sources   # asGraph tak dipanggil; validate hanya di test
grep -rn 'DataFrame|DataTable|NodeExecutionStatus|cache|handle' Sources  # tidak ada runtime state di model
# browser: render http://127.0.0.1:8766/docs/design/shell.html
#   light + dark screenshot 1280x800; DOM measurement min-width 1100
```

Semua klaim di atas dapat direproduksi dari commit `2b18ea8`; tidak ada file repo yang diubah selain laporan ini.
