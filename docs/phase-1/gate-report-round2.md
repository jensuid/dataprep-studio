# Gate Report Round 2 — Milestone P1 (TASK-P1-GATE)

| Field | Nilai |
|---|---|
| Proyek | DataPrep Studio (Swift Package `DataPrepStudio`) |
| Commit direview | `091f814` — HEAD `main`; remediasi kode `1ea9e7b` (TASK-P1-REM-1) dan desain `50aff2c` (TASK-P1-005b) |
| Reviewer | Sesi/agent independen (DeepSeek V4.1 Flash), bukan penulis kode P1 — `docs/EXECUTION_PROTOCOL.md` §7 |
| Tanggal review | 2026-11-30 (timestamp output build/test) |
| Lingkup | Penutupan B-1, M-1..M-6, m-1..m-16, c-1..c-7; regresi; DEC-BRIEF-4/5/6; exit criteria P1; bagian E.3 round 1 |
| Perubahan oleh reviewer | Tidak ada perubahan kode. Satu file baru: laporan ini (`docs/phase-1/gate-report-round2.md`). Tidak ada commit |
| Metode | Baca Spek/plan/protokol/kode/test; `bash scripts/verify.sh`; compile-probe independen terhadap modul Domain+Persistence; render `docs/design/shell.html` di Chromium (1280x820 dan 1100x700 via iframe), ukur DOM + kontras WCAG + walkthrough keyboard |

> Catatan integritas: laporan ini ditulis tanpa mengubah `Sources`, `Tests`, `Package.swift`, `docs/design`, `STATE.md`, atau `TASKS.md`; working tree bersih sebelum dan sesudah review. Karena instruksi review melarang perubahan selain laporan, temuan di bawah belum ditulis ke `STATE.md`; handoff wajib menyalinnya setelah review.

---

## 1. Ringkasan

**Verdict: `GATE FAIL`.** Remediasi round 1 berhasil secara struktural (validasi benar-benar dipasang di `save`/`open`, port ID ditambahkan, atomicity package-level, test bertambah 43 -> 55 dan semuanya hijau), tetapi gate belum layak lulus karena **satu BLOCKER baru**: `WorkflowDocument.asGraph()` membuang `sourcePortID`/`targetPortID`, sehingga setiap graph valid dengan node ber-input >= 2 (join/union) **ditolak saat save dan open** sebagai `duplicateTargetPort`. Exit criterion inti P1 karena itu masih gagal untuk operasi MVP join/union.

Bukti positif:

- `bash scripts/verify.sh` hijau: **55/55 test**, 0 failure, exit 0 (DomainTests 23, GateRemediationDomainTests 7, TestMatrixP1Tests 12, ProjectStoreTests 8, GateRemediationPersistenceTests 5).
- `GraphValidator.validate` sekarang dipanggil di `ProjectStore.save` (`ProjectStore.swift:105-113`) dan `openWithDiagnostics` (`ProjectStore.swift:252-259`), dengan pemisahan `isBlocking` (`FlowGraph.swift:21-28`).
- Package-level atomicity staging + swap + `recoverIfNeeded` terbukti aman untuk skenario crash proses yang diuji (`ProjectStore.swift:105-194`).
- Pemisahan graph configuration dari runtime data tetap terjaga (tidak ada DataFrame/handle/status di model persisten).
- DEC-BRIEF-4/5/6 sudah diratifikasi owner (opsi A) di `docs/plan/decision-log.md:22-24`.

Bukti negatif / material:

1. **N-1 (BLOCKER)** — join valid 2 input dan union 2+ input tidak dapat disimpan/dibuka; probe independen menunjukkan `asGraph()` mengubah `["out->in-0","out->in-1"]` menjadi `["out->in-0","out->in-0"]` lalu validator menolak `duplicateTargetPort`. Test 55/55 tidak menangkapnya karena tidak ada test persistensi join 2 input yang lengkap.
2. **Sisa M-3** — pada 1100x700 `document.scrollWidth = 1209` (overflow 109 px) karena toolbar 1210 px; theme toggle terjepit menjadi 2 px. Inspector juga masih belum bisa resize/collapse. Klaim FROZEN `Diverifikasi 1280 & 1100` tidak terbukti.
3. **Sisa M-4** — rasio token baru yang diklaim benar (saya hitung ulang, cocok), tetapi shell masih memakai token mentah sebagai teks: `success` 2.22:1, putih di atas `accent` 4.02:1 (light) / 3.65:1 (dark), `text-tertiary` untuk teks bermakna 2.87/3.64:1.
4. **Sisa M-1** — port ID tersimpan di file, tetapi tidak dipulihkan ke graph; validasi hanya menangkap duplikat port, bukan kompatibilitas port; `connect()` dapat membuat port duplikat setelah disconnect+reconnect.

Status temuan round 1 (23 temuan): **6 TERTUTUP**, **6 SEBAGIAN**, **11 TIDAK**. Rincian di §2.

---

## 2. Status temuan round 1 (A)

### 2.1 Tabel status

| ID | Kelas | Status | Bukti ringkas |
|---|---|---|---|
| B-1 | BLOCKER | **TERTUTUP (wiring)** | Validator dipanggil di save (`ProjectStore.swift:109-113`) dan open (`:254-258`). Namun exit criterion tetap gagal karena N-1; severity split punya celah N-2. |
| M-1 | MAJOR | **SEBAGIAN** | `FlowEdge` punya `sourcePortID`/`targetPortID` + decoder toleran (`Models.swift:167-200`), tetapi `asGraph()` membuangnya (`ProjectModels.swift:159`), compat port tidak divalidasi (`GraphValidator.swift:22-27`), reconnect bisa duplikat (N-4). |
| M-2 | MAJOR | **TERTUTUP** | Staging + swap + recovery (`ProjectStore.swift:105-194`); test `testPackageLevelAtomicSaveLeavesNoStagingOrBackupDirs`, `testRecoveryRestoresPackageAfterInterruptedSwap`; probe crash. Catatan MINOR di N-8. |
| M-3 | MAJOR | **SEBAGIAN** | Grid utama adaptif dan sidebar collapse ada, tetapi toolbar overflow 109 px pada 1100x700; inspector tidak resize/collapse (N-5). |
| M-4 | MAJOR | **SEBAGIAN** | Token baru diukur benar, tetapi pemakaian token mentah sebagai teks masih ada (N-6). |
| M-5 | MAJOR | **SEBAGIAN** | Tab inspector = `button[role=tab]`, focus ring `:focus-visible` terbukti keyboard-reachable; flow outline/source rows tetap non-focusable (N-7). |
| M-6 | MAJOR | **TERTUTUP** | Test reopen->validate, save menolak cycle, warning non-blocking ada di `Tests/PersistenceTests/GateRemediationTests.swift`; hijau via verify.sh. Dokumen matriks plan belum diperbarui (m-3). |
| m-1 | MINOR | **TERTUTUP** | `STATE.md:33` sekarang menunjuk gate round 2 / remediasi, bukan P1-003. |
| m-2 | MINOR | **TIDAK** | `TASKS.md:16` (P1-003) masih `DONE` tanpa commit. |
| m-3 | MINOR | **TIDAK** | `docs/plan/01-implementation-plan.md:8` masih `Phase 0 — Technical validation (current)`; matriks `docs/phase-1/plan.md:60-84` masih 8 item tanpa reopen->validate. |
| m-4 | MINOR | **TIDAK** | Tidak ada card untuk slice 1.2/1.3 di `TASKS.md`; hanya P1-005b/REM-1 yang ditambahkan. |
| m-5 | MINOR | **TIDAK** | `--ds-chart-1..6` masih tidak ada (`tokens.md:124-137` vs `shell.html:348`); radius `pill` masih hard-code `999px` (`shell.html:337`); control height masih hard-code. |
| m-6 | MINOR | **TERTUTUP** | `tokens.md:36` sekarang satu nilai `#34C759` (tidak lagi `#28A745 -> #34C759`). |
| m-7 | MINOR | **TIDAK** | `shell.html:423-447` masih menampilkan 5 langkah tanpa `Load customers` dan menyertakan dedupe yang nonaktif/terputus; tidak konsisten dengan kanvas. |
| m-8 | MINOR | **TIDAK** | Toolbar belum punya `Cancel` (bandingkan `shell.html:358-398`); inspector belum punya tab Results; panel size belum dipersistensikan (`ProjectModels.swift:170-181`). |
| m-9 | MINOR | **TIDAK** | `applyMigrations` hanya menolak `> current` (`ProjectStore.swift:270-277`); `save` tidak memeriksa versi; probe: schema 0 dan -1 `SAVE OK, OPEN OK`. |
| m-10 | MINOR | **TIDAK** | `SourceStatus` hanya ok/changed/missing (`ProjectStore.swift:58-62`); probe chmod 000 -> `.changed`, bukan inaccessible; `relink` id tak dikenal kembali diam-diam (`:335-337`). |
| m-11 | MINOR | **TERTUTUP** | Test source-ghost (`testValidatorDetectsEdgeFromMissingSourceNode`) dan edgeChanged (`testDirtySetEdgeChangedIsConservativeAllNodes`) ada di `Tests/DomainTests/GateRemediationTests.swift:60-80`. |
| m-12 | MINOR | **SEBAGIAN** | Atomicity/recovery test ditambahkan; item 5 (unsupported version) belum menguji `no partial state` secara eksplisit. |
| m-13 | MINOR | **TIDAK** | `ProjectSnapshot` hanya manifest/sources/workflow (`ProjectModels.swift:170-181`); UI preferences, last execution metadata, learning progress belum ada. |
| m-14 | MINOR | **TIDAK** | Vocabulary operasi belum bertambah (frequencies, rename/reorder kolom) — `Models.swift:120-160`. |
| m-15 | MINOR | **SEBAGIAN** | Test save graph invalid sekarang ada; schema 0, sources.json korup, relink id tak dikenal, source unreadable masih tidak diuji. |
| m-16 | MINOR | **TIDAK** | `git tag -l` kosong; mekanisme tag `p1-gate` belum dieksekusi (wajar selama gate belum PASS, tetapi masih terbuka). |

Kesimpulan tabel: **6 TERTUTUP** (B-1 wiring, M-2, M-6, m-1, m-6, m-11), **6 SEBAGIAN** (M-1, M-3, M-4, M-5, m-12, m-15), **11 TIDAK** (m-2, m-3, m-4, m-5, m-7, m-8, m-9, m-10, m-13, m-14, m-16).

### 2.1b Catatan round 1 (c-1..c-7)

Ketujuh CATATAN round 1 masih berlaku; tidak ada yang menjadi blocker, tetapi c-3 kini berinteraksi langsung dengan N-1:

| ID | Isi | Status round 2 |
|---|---|---|
| c-1 | Bookmark/security-scoped sengaja ditunda (keputusan owner) | Tetap ditunda |
| c-2 | Backup pra-migrasi belum ada; baru wajib saat schema v2 | Tetap; belum ada migrasi |
| c-3 | `addEdgeUnsafe` publik + `asGraph()` memakainya; bypass aturan `connect()` | Masih, dan sekarang menjadi penyebab N-1 |
| c-4 | App target/Xcode/theme implementation belum ada (slice 1.3) | Masih |
| c-5 | Native UI/VoiceOver/long-session TIDAK TERVERIFIKASI | Masih; lihat §6 |
| c-6 | Tag `p1-gate` belum ada; dibuat setelah PASS | Masih (benar belum dibuat) |
| c-7 | `FlowNode.operation` vs `configuration: NodeConfiguration`; `SourceReference` vs `DatasetReference` | Masih; belum didokumentasikan |

### 2.2 B-1 — validasi graph di save/open

**Terpasang? Ya.**

- `save` memvalidasi `snapshot.workflow.asGraph()` lalu menyaring `isBlocking` sebelum menulis apa pun (`ProjectStore.swift:108-113`).
- `openWithDiagnostics` memvalidasi setelah decode dan sebelum return (`ProjectStore.swift:252-259`); `open` mendelegasikan ke sana (`:204-206`).
- Error blocking dilempar sebagai `ProjectStoreError.invalidGraph([...])` (`ProjectStore.swift:34-38`).
- Warning tersedia lewat `OpenDiagnostics.warnings` (`ProjectStore.swift:44-52`).

**Pemisahan blocking vs warning:** masuk akal untuk kasus under-construction (`incompatibleInputCount`), tetapi terlalu kasar: **semua** `incompatibleInputCount` dianggap warning (`FlowGraph.swift:21-28`), termasuk kelebihan input (join 3 input, filter 2 input). Probe domain:

```text
filter2 direct validation: [incompatibleInputCount(required: 1, found: 2)]
all blocking? [false]
join3 direct validation: [incompatibleInputCount(required: 2, found: 3)]
all blocking? [false]
```

Artinya file yang diedit manual dengan join 3 input akan **dibuka dengan warning saja**, melanggar Spek §3.3 (join requires two inputs; invalid connections rejected). Ini N-2.

**Cacat fungsional (N-1):** validator menerima graph yang sudah dirusak proyeksi `asGraph()`. `ProjectModels.swift:156-161` menambahkan edge lewat `addEdgeUnsafe(source:target:)`, yang selalu memberi `targetPortID = "in-0"` (`FlowGraph.swift:60-65`). Untuk join dengan dua input, dua edge menjadi port yang sama -> `duplicateTargetPort` blocking. Karena `save` memvalidasi proyeksi itu, join valid tidak bisa disimpan. Karena `open` juga memvalidasi proyeksi itu, package join yang ditulis manual tidak bisa dibuka.

### 2.3 M-1 — port ID FlowEdge

**Apa yang benar:**

- `FlowEdge` sekarang menyimpan `sourcePortID` dan `targetPortID` (`Models.swift:167-181`), dengan `defaultSourcePort = "out"` dan `defaultTargetPort = "in-0"` (lihat `Models.swift` bagian FlowEdge).
- Decoder memakai `decodeIfPresent` dan fallback ke default (`Models.swift:191-199`), sehingga file v1 lama tanpa port tetap terbaca. Test `testFlowEdgeCodableFallsBackToDefaultPortsForOldFiles` dan `testFlowEdgePortRoundTrip` lulus.
- `connect()` memberi `in-0`, `in-1`, ... berdasarkan jumlah edge masuk (`FlowGraph.swift:99-105`); test `testConnectAssignsSequentialTargetPortsOnJoin` lulus.
- `duplicateTargetPort` menolak dua edge ke port target yang sama (`GraphValidator.swift:22-27`).

**Celah:**

1. **Port tidak dipulihkan (BLOCKER N-1).** `WorkflowDocument.asGraph()` (`ProjectModels.swift:156-161`) membuang port; seharusnya `g.addEdgeUnsafe(edge)` (overload di `FlowGraph.swift:69-71`). Akibatnya representasi join kiri/kanan hanya benar di file, tidak di graph runtime. Data di snapshot hasil open tetap memiliki port (edge Codable), tetapi setiap pemakaian `asGraph()` (validasi, dan nanti eksekusi) kehilangan makna kiri/kanan.
2. **Kompatibilitas port tidak divalidasi (N-3).** Tidak ada skema port per `NodeKind`; `sourcePortID` tidak pernah diperiksa. Probe: edge dengan `sourcePortID = "bogus-source-port"` dan `targetPortID = "in-7"` menghasilkan `validation: []` dan `SAVE OK`. Spek §3.3: `Node port compatibility MUST be validated`.
3. **Reconnect menciptakan duplikat (N-4).** `connect()` memakai jumlah edge masuk, bukan port kosong pertama. Probe: join dengan `in-0`/`in-1`, disconnect `in-0`, connect node baru -> edge baru mendapat `in-1` (sudah dipakai) -> `duplicateTargetPort` blocking. Tidak ada API untuk memilih/menyusun ulang port atau mengambil input terurut kiri/kanan.

**Kesimpulan M-1:** representasi join kiri/kanan **belum memadai**; port tersimpan tetapi tidak fungsional. Status SEBAGIAN.

### 2.4 M-2 — package-level atomicity

Desain sekarang: validasi -> tulis tiga file ke `.nama.staging-UUID` -> `package -> .backup-UUID` -> `staging -> package` -> hapus backup (`ProjectStore.swift:105-153`); `open`/`save` memanggil `recoverIfNeeded` (`:160-194`, `:211`, `:106`).

| Skenario crash | Hasil | Aman? |
|---|---|---|
| Crash saat menulis staging (sebelum swap) | Package lama utuh; staging yatim dihapus recovery | Ya |
| Crash setelah `package -> backup`, sebelum `staging -> package` | Package hilang sementara; recovery mengembalikan backup | Ya |
| Crash setelah `staging -> package`, sebelum backup dihapus | Package baru lengkap + backup lama; open memakai package baru; backup tertinggal sampai save berikutnya | Ya (data benar), artifact tertinggal (N-8) |
| Save pertama, crash sebelum rename staging | Tidak ada package; staging dihapus; open -> `notADataprepPackage` | Ya (tidak ada paket setengah) |
| Kehilangan daya / `fsync` | Tidak ada `fsync` eksplisit; durability rename+write tidak dijamin | TIDAK TERVERIFIKASI penuh; catatan N-8 |
| Dua save bersamaan | Keduanya bisa menghapus staging/backup satu sama lain; tidak ada lock | Catatan N-8 |

Probe recovery:

```text
before recover entries: [".P.dataprep.backup-crash", "P.dataprep"]
after recover entries:  [".P.dataprep.backup-crash", "P.dataprep"]   # backup yatim TIDAK dihapus saat package ada
open name: P
two-backup restore: satu backup dipulihkan, backup lain tetap tinggal
```

**Kesimpulan M-2:** memenuhi Spek §8.1 `recover safely from incomplete writes` untuk crash proses (tidak ada paket campuran versi). Status TERTUTUP, dengan MINOR N-8 (backup yatim, tanpa fsync, restore gagal tetap mengembalikan `true`, concurrency, `cache/` dibuang saat swap).

### 2.5 M-3 / M-4 / M-5 — Design Foundation

#### M-3 — layout adaptif

Pengukuran DOM (iframe 1280x820 dan 1100x700):

| Metrik | 1280x820 | 1100x700 |
|---|---|---|
| `document.scrollWidth` | 1280 | **1209** (overflow 109 px) |
| `.toolbar` client/scroll width | 1280 / 1280 | 1100 / **1210** |
| sidebar / canvas / inspector | 240 / 720 / 320 | 200 / 620 / 280 |
| theme toggle width | wajar | **2 px** (terjepit) |
| canvas scroll internal | 720/720 | 720/620 (scroll internal) |

Yang benar: grid `.main` memakai `minmax(0,1fr)` (`shell.html:102-125`) dan tidak lagi melampaui viewport; sidebar collapse bekerja (`.collapsed-sidebar` -> `display:none`, canvas melebar ke 820); canvas scroll internal. Yang belum: toolbar tidak responsif sehingga halaman tetap overflow di 1100; theme toggle hancur; inspector tidak punya kontrol resize/collapse (Spek §3.1: `Can be resized or collapsed`); tidak ada fallback tab untuk panel sekunder. Klaim `FROZEN.md:7` (`Diverifikasi 1280 & 1100`) tidak akurat. Ini N-5.

#### M-4 — kontras

Rasio dihitung ulang dengan rumus WCAG 2.1 (relative luminance) dan **cocok** dengan klaim `tokens.md:47-51`: `text-primary` 16.83/13.52; `text-secondary` 5.07/6.39; `accent-text` 5.80/5.35; `accent-control` + putih 5.59/5.13; `success-text` 5.40/9.58; `warning-text` 6.22/9.64; `error-text` 6.00/6.87. Jadi nilai token baru benar.

Yang tidak tertutup adalah **pemakaian** di shell:

| Lokasi | Pasangan | Rasio | AA normal |
|---|---|---|---|
| `shell.html:554` status `● berhasil` | `#34C759` di `#FFFFFF` | **2.22:1** | Gagal |
| `shell.html:164` theme toggle aktif | putih di `#007AFF` | **4.02:1** | Gagal |
| `shell.html:322` pager aktif | putih di `#007AFF` | **4.02:1** | Gagal |
| dark theme toggle/pager | putih di `#0A84FF` | **3.65:1** | Gagal |
| `shell.html:211` `.st-idle` (chip status) | `#98989D` di surface | **2.87:1** | Gagal; melanggar aturan sendiri `tokens.md:91` |
| `shell.html:184/238/350` hint, label sumbu, `st-idle` | `#98989D` | 2.87:1 (dark 3.64:1) | Gagal untuk teks bermakna |

`tokens.md:51` menyatakan `text-tertiary` hanya placeholder/disabled, tetapi shell memakainya untuk hint panel (`2 sumber`, `5 langkah`), label sumbu histogram, dan chip status idle. Klaim `FROZEN.md:8` (`placeholder/disabled saja`) tidak akurat. Ini N-6. Perbaikan nilai token sudah benar; perbaikan pemakaian belum.

#### M-5 — keyboard

Walkthrough keyboard nyata (Tab berulang pada halaman yang dirender): urutan fokus `btn-sidebar -> Add Data -> Add Step -> Run -> Export -> checkbox Learner Mode -> Light -> Dark -> zoom- -> zoom+ -> tab Configuration -> tab Preview -> tab Profile -> BODY -> ...`. Semua tab inspector dapat difokuskan, `tabIndex = 0`, `role = "tab"`, `aria-selected` diperbarui, dan focus ring `:focus-visible` 2px accent + offset 1px terlihat (`shell.html:294-298`, `543-546`, `641-649`).

Yang belum: `.flow-row` dan `.src-row` adalah `div` tanpa `tabindex`/`role` (`shell.html:405-447`; terukur `tabIndex = -1`), sehingga keyboard-only tidak bisa memilih node/source; tablist tidak punya `aria-controls`/`id` panel dan tidak mendukung panah kiri/kanan. C6 (keyboard-only walkthrough) belum lolos penuh. Ini N-7 (MINOR; perbaikan M-5 spesifik sudah benar).

### 2.6 M-6 + m-11 + m-12

- **M-6 TERTUTUP:** test persistensi baru mencakup save menolak cycle (`testSaveRejectsGraphWithCycle`), reopen menolak graph korup (`testReopenRejectsCorruptedGraphIntegrity`), warning under-construction tidak memblokir (`testReopenReportsUnderConstructionWarningsWithoutBlocking`), atomicity/recovery. Semua lulus via `scripts/verify.sh`.
- **m-11 TERTUTUP:** source-ghost (`testValidatorDetectsEdgeFromMissingSourceNode`) dan edgeChanged (`testDirtySetEdgeChangedIsConservativeAllNodes`) ditambahkan.
- **m-12 SEBAGIAN:** atomicity dan recovery kini diuji dengan skenario swap terputus; item 5 belum menguji `no partial state` secara eksplisit (meskipun open bersifat read-only).

### 2.7 Komentar kontrak yang dulu tidak sesuai kode

| Lokasi | Komentar | Status |
|---|---|---|
| `ProjectStore.swift:198-203` | `Reads and validates` di open | **SESUAI** (validasi benar-benar dipanggil) |
| `ProjectStore.swift:96-104` | invalid connections ditolak sebelum menulis | **SESUAI untuk blocking**, tetapi akibat N-1 graph valid juga ditolak; outcome comment menyesatkan |
| `ProjectModels.swift:153-155` | `Rebuilds a FlowGraph ... re-checked by GraphValidator` | **TIDAK SESUAI** — port dibuang di `:159`; komentar tidak menyebut kehilangan port |
| `FlowGraph.swift:56-59` | `addEdgeUnsafe(source:target:)` untuk deserialisasi graph tersimpan | **TIDAK SESUAI** — varian default-port inilah yang merusak port saat `asGraph()`; ada overload eksplisit `:69-71` yang tidak dipakai |
| `ProjectStore.swift:155-158` + `:177-181` | backup lama/staging dibuang | **SEBAGIAN** — staging dibuang; backup yatim tidak dibuang saat package ada (probe) |
| `ProjectStore.swift:264-269` | versi lebih lama dari 1 `cannot exist` | **TIDAK SESUAI** — versi 0/-1 diterima (probe m-9) |
| `STATE.md:37` catatan teknis (2)(3) | atomic via `.uuid.tmp` + `replaceItemAt`; validasi open belum dipanggil | **STALE** — implementasi sekarang staging/swap dan open sudah memvalidasi |

---

## 3. Regresi (B)

`bash scripts/verify.sh` (output akhir):

```text
Test Suite DomainTests passed                 Executed 23 tests, 0 failures
Test Suite GateRemediationDomainTests passed  Executed  7 tests, 0 failures
Test Suite GateRemediationPersistenceTests passed Executed 5 tests, 0 failures
Test Suite ProjectStoreTests passed           Executed  8 tests, 0 failures
Test Suite TestMatrixP1Tests passed           Executed 12 tests, 0 failures
Test Suite All tests passed                   Executed 55 tests, 0 failures
EXIT=0
```

`swift build` sukses tanpa warning yang terlihat. Tidak ada test lama yang diubah assertion-nya; remediasi hanya menambahkan dua file test baru (`Tests/DomainTests/GateRemediationTests.swift`, `Tests/PersistenceTests/GateRemediationTests.swift`) selain perubahan `Sources` dan docs.

| Perilaku yang dulu benar | Verifikasi round 2 | Status |
|---|---|---|
| Save/open round-trip manifest+sources+workflow | `testSaveOpenRoundTripPreservesManifestSourcesWorkflow` lulus; `workflow.edges` termasuk port tetap sama di file | **LULUS untuk graph 1 input** |
| Round-trip join/union | Tidak ada test; probe save/open join 2 input | **GAGAL (N-1)** |
| `checkSources` ok/changed/missing | Test 2-4 lulus; probe chmod 000 -> `changed` | LULUS (inaccessible tetap m-10) |
| `relink` update reference+fingerprint | Test 4 lulus; relink id tak dikenal diam-diam | LULUS (m-10 tetap) |
| Schema version gate | Versi 99 ditolak; versi 0/-1 diterima | LULUS untuk future; m-9 tetap |
| `dirtySet` | Test matrix 11 + test edgeChanged lulus | LULUS |
| Cycle detection | Test matrix 3 + save/open cycle lulus | LULUS |
| Atomic save tidak meninggalkan staging/backup | Test atomicity lulus; probe recovery | LULUS (catatan N-8) |
| Port round-trip di file | `testFlowEdgePortRoundTrip` lulus | LULUS |
| Port round-trip ke graph runtime | Probe `asGraph()` | **GAGAL (N-1)** |

**Regresi yang diperkenalkan remediasi:** (a) join/union valid tidak bisa disimpan (N-1); (b) `connect()` setelah disconnect membuat port duplikat (N-4); (c) `cache/` di dalam package tidak disalin ke package baru saat swap (disposable, jadi CATATAN). Tidak ada regresi pada checkSources/relink/dirtySet/cycle.

---

## 4. Kepatuhan DEC-BRIEF (C)

Acuan: `docs/plan/decision-log.md:22-24` (semua opsi A, diratifikasi owner).

| DEC | Keputusan owner | Implementasi | Status |
|---|---|---|---|
| DEC-BRIEF-4 | Validasi graph di open/save sekarang; blocking vs warning + test reopen->validate | Save/open memanggil validator; error blocking; warning diagnostics; test ada | **SEBAGIAN** — wiring sesuai, tetapi N-1 membuat graph valid multi-input ditolak; N-2 membuat over-capacity hanya warning |
| DEC-BRIEF-5 | Tambah sourcePortID/targetPortID; skema tetap v1; join kiri/kanan representable | Field + decoder toleran + skema tetap 1; test round-trip/fallback | **SEBAGIAN** — storage sesuai; runtime graph membuang port (N-1); compat port tidak divalidasi (N-3); reconnect rusak (N-4) |
| DEC-BRIEF-6 | Package-level atomicity diimplementasi di card remediasi | Staging + swap + recovery; test + probe crash | **SESUAI** (catatan MINOR N-8) |

Tidak ada penyimpangan diam-diam dari keputusan owner; masalahnya implementasi DEC-4/5 belum fungsional penuh, bukan keputusan yang dilanggar.

---

## 5. Exit criteria P1 (D)

Acuan Spek baris 1212-1214.

| Exit criterion | Status | Bukti |
|---|---|---|
| A project can be saved, closed, reopened, and validated | **GAGAL (umum)** | Graph 1 input: save->open->validate lulus (test + probe). Graph join/union valid: save dan open melempar `invalidGraph([duplicateTargetPort])` (N-1). `close` tetap tidak punya API eksplisit; snapshot dilepas dari memori (slice 1.2) — CATATAN. |
| Graph configuration is independent from runtime data | **TERPENUHI** | `ProjectSnapshot` hanya manifest/sources/workflow (`ProjectModels.swift:170-181`); `NodeExecutionStatus` tidak Codable (`Models.swift:202-216`); grep tidak menemukan DataFrame/handle/cache tersimpan; tidak ada runtime state di `FlowNode`/`FlowEdge`. |

Karena criterion pertama adalah inti P1 dan gagal untuk operasi MVP (join/union), gate tidak bisa PASS.

---

## 6. Verifikasi bagian E.3 round 1 (E)

| Item yang dulu TIDAK TERVERIFIKASI | Round 2 |
|---|---|
| Render native SwiftUI / app target | **TIDAK TERVERIFIKASI** — repo masih SPM library, belum ada app target (slice 1.3) |
| VoiceOver / rotor / announcement | **TIDAK TERVERIFIKASI** — tidak ada app native; prototype HTML tidak menguji VoiceOver |
| Dynamic type / system text size | **TIDAK TERVERIFIKASI** — font px tetap di prototype |
| Layout minimum 1100x700 | **TERVERIFIKASI: GAGAL** — scrollWidth 1209, toolbar 1210 |
| Layout 1280x820 | **TERVERIFIKASI: FIT** — scrollWidth 1280, scrollHeight 820; sidebar 240/canvas 720/inspector 320 |
| Sidebar collapse | **TERVERIFIKASI: ADA** — class `collapsed-sidebar` -> sidebar `display:none`, canvas 820 |
| Inspector resize/collapse | **TIDAK ADA** — tidak ada kontrol/resize handle; hanya menyempit 320->280 via media query |
| Keyboard-only walkthrough | **SEBAGIAN** — toolbar/tab/zoom/theme reachable + focus ring; node/source rows tidak |
| Sesi kerja panjang / kelelahan visual | **TIDAK TERVERIFIKASI** — perlu pengujian manusia |
| Panel size persist per project | **TIDAK ADA** — tidak ada field di snapshot |

---

## 7. Temuan baru

### N-1 (BLOCKER) — `asGraph()` membuang port; join/union valid tidak bisa disimpan/dibuka

**Bukti kode:** `Sources/Persistence/ProjectModels.swift:156-161` — `for edge in edges { g.addEdgeUnsafe(source: edge.source, target: edge.target) }`; overload `addEdgeUnsafe(_ edge:)` (`FlowGraph.swift:69-71`) tidak dipakai. `addEdgeUnsafe(source:target:)` selalu menulis `targetPortID = "in-0"` (`FlowGraph.swift:60-65`).

**Bukti probe (compile terpisah, modul .build):**

```text
original edge ports:   ["out->in-0", "out->in-1", "out->in-0"]
persisted doc ports:   ["out->in-0", "out->in-1", "out->in-0"]
rebuilt edge ports:    ["out->in-0", "out->in-0", "out->in-0"]
rebuilt validation:    [duplicateTargetPort(node: ..., portID: "in-0")]
SAVE/OPEN ERROR:       invalidGraph([duplicateTargetPort(...)])
```

Open package join yang ditulis manual (port in-0/in-1 di disk):

```text
workflow edge ports on disk: ["out->in-0", "out->in-1", "out->in-0"]
OPEN ERROR: invalidGraph([duplicateTargetPort(..., portID: "in-0")])
```

**Dampak:** exit criterion P1 gagal untuk join (Spek §4.5), union (Spek §4.6), dan validasi port (§3.3); DEC-BRIEF-5 tidak terwujud di runtime. Test suite tidak menangkap karena `makeFixture` hanya input->output dan test under-construction join hanya 1 edge.

**Perbaikan minimum:** ganti loop menjadi `g.addEdgeUnsafe(edge)`; tambah test persistensi join 2 input dan union 3 input (save -> open -> validasi kosong -> port utuh).

### N-2 (MAJOR) — Over-capacity input dianggap warning, bukan blocking

`GraphValidationError.isBlocking` mengembalikan `false` untuk semua `incompatibleInputCount` (`FlowGraph.swift:21-28`), termasuk `found > required`. `GraphValidator` memakai `found != required` untuk semua kind kecuali union (`GraphValidator.swift:40-54`). Probe: filter 2 input dan join 3 input -> hanya warning. File hasil edit manual akan dibuka/diizinkan save meski melanggar §3.3. Perbaikan: bedakan `found < required` (warning under-construction) dan `found > required` (blocking), atau blocking kecuali node ditandai eksplisit under-construction.

### N-3 (MAJOR) — Kompatibilitas port tidak divalidasi

`GraphValidator` hanya memeriksa duplikat target port (`GraphValidator.swift:22-27`); tidak ada skema port per `NodeKind`, dan `sourcePortID` tidak diperiksa. Probe edge dengan source port `bogus-source-port`, target port `in-7` -> `validation: []`, `SAVE OK`. Spek §3.3 `Node port compatibility MUST be validated` belum terpenuhi; M-1 belum tertutup penuh.

### N-4 (MAJOR) — `connect()` setelah `disconnect()` membuat port duplikat

Port baru = jumlah edge masuk saat itu (`FlowGraph.swift:99-105`), bukan port kosong pertama. Probe: join `in-0`+`in-1`, disconnect `in-0`, connect node baru -> edge baru `in-1`; dua edge memakai `in-1`; `duplicateTargetPort` blocking -> graph tidak bisa disimpan. Juga tidak ada API input terurut (kiri/kanan) atau pemilihan port. Perbaikan: alokasikan port kosong terkecil, sediakan disconnect/reconnect per port dan query input terurut, tambah test.

### N-5 (MAJOR, sisa M-3) — Toolbar overflow di 1100x700; inspector tidak resize/collapse

Terukur: `document.scrollWidth = 1209` pada viewport 1100; `.toolbar` 1210 px; `Learner Mode` berakhir di x=1195.6 dan theme toggle 1207.6-1209.6 (2 px, terjepit). Sidebar collapse tidak memperbaiki toolbar (document tetap 1209). Tidak ada kontrol resize/collapse inspector. `FROZEN.md:7` mengklaim `Diverifikasi 1280 & 1100` — tidak akurat. Perbaikan: toolbar responsif (wrap/overflow menu, sembunyikan chip prototype di sempit), inspector collapse/resize, verifikasi `scrollWidth == viewport` di 1100x700.

### N-6 (MAJOR, sisa M-4) — Teks masih memakai token mentah / tertiary untuk konten bermakna

Rasio terukur: status `● berhasil` 2.22:1 (`shell.html:554`), putih di accent 4.02:1 light / 3.65:1 dark (`shell.html:164`, `:322`), `.st-idle` 2.87:1 light / 3.64:1 dark (`shell.html:211`), hint/label sumbu 2.87/3.64 (`shell.html:184,238,350`). Nilai token baru sendiri benar (dihitung ulang, cocok). Perbaikan: pakai `--ds-success-text`/`--ds-accent-control`/varian `*-text`; jangan pakai tertiary untuk label bermakna; tambah pengecekan kontras otomatis; koreksi klaim FROZEN/tokens.

### N-7 (MINOR, sisa M-5) — Node/source rows tidak keyboard-accessible

`flow-row`/`src-row` adalah `div` tanpa `tabindex`, `role`, atau handler keyboard (`shell.html:405-447`; terukur `tabIndex = -1`); tidak bisa dipilih keyboard-only. Tab inspector sudah benar (button, role=tab, focus ring), tetapi C6 penuh belum lolos. Perbaikan: jadikan row `button`/`role=option` dengan fokus, atau sediakan step-list keyboard; lengkapi `aria-controls`/`id` panel dan navigasi panah.

### N-8 (MINOR) — Catatan atomicity/recovery

- Backup yatim setelah crash pasca-swap tidak dibersihkan `recoverIfNeeded` saat package ada (probe), bertentangan dengan komentar `:177-181`; baru dibersihkan pada save berikutnya.
- Tidak ada `fsync`; durability terhadap power loss tidak dijamin (proses crash aman).
- `recoverIfNeeded` men-set `restored = true` meskipun `moveItem` restore gagal (memakai `try?`).
- Dua save bersamaan dapat menghapus staging/backup satu sama lain (tidak ada lock).
- `cache/` dibuang saat swap (disposable menurut Spek, tetapi perlu didokumentasikan).

### N-9 (MINOR) — Gap test yang meloloskan N-1

Tidak ada test yang menyimpan/membuka graph join 2 input lengkap atau union 3 input. `testReopenReportsUnderConstructionWarningsWithoutBlocking` justru menyimpan join dengan 1 edge, sehingga memberi kesan aman. Tidak ada test untuk over-capacity, compat port, atau reconnect. Tambah test sebelum gate berikutnya.

### N-10 (MINOR) — Komentar kontrak masih menyesatkan

`ProjectModels.swift:153-155` dan `FlowGraph.swift:56-59` menyiratkan deserialisasi memakai `addEdgeUnsafe` generik; kenyataannya varian itu membuang port. `ProjectStore.swift:177-181` menyatakan backup ekstra dibuang, padahal tidak saat package ada. `STATE.md:37` catatan (2)(3) sudah stale. Perbaiki komentar atau kode agar konsisten.

### N-11 (MINOR) — Ledger/board belum sinkron

`TASKS.md:16` P1-003 tanpa commit (m-2); `docs/plan/01-implementation-plan.md:8` masih Phase 0 current (m-3); tidak ada card slice 1.2/1.3 (m-4); `STATE.md:33` menyebut reviewer `Kimi K3`, padahal sesi ini DeepSeek V4.1 Flash; `STATE.md:39-52` masih berjudul `Keputusan Tertunda` dan menulis `Butuh keputusan owner` untuk DEC-BRIEF-4/5/6, meski `STATE.md:35` sudah menyatakan entri dipertahankan hanya untuk audit (protokol §8: yang diratifikasi dipindahkan ke decision-log/arsip).

### N-12 (CATATAN) — Save mengizinkan warning under-construction

`save` hanya menolak blocking (`ProjectStore.swift:109-113`), sehingga join 1 input bisa disimpan (test menegaskan itu). Ini defensible untuk autosave pekerjaan setengah jadi, tetapi Spek §3.3 literal (`invalid connections MUST be rejected before saving`, `Join requires two input connections`) perlu ditafsirkan/diratifikasi owner. Catat keputusan ini eksplisit; jangan biarkan ambigu.

### N-13 (CATATAN) — Carry-over di luar remediasi

`close` belum ada API (slice 1.2); schema 0/-1 diterima (m-9); inaccessible source dilaporkan changed (m-10); relink id tak dikenal diam-diam; snapshot belum menyimpan UI prefs/last execution/learning progress (m-13); vocabulary operasi belum lengkap (m-14); tag `p1-gate` belum ada (m-16). Bukan penyebab verdict, tetapi harus tetap di backlog.

---

## 8. Verdict

**`GATE FAIL`.**

Alasan tunggal yang sudah cukup: **N-1** — proyek dengan join/union valid tidak dapat disimpan atau dibuka, sehingga exit criterion `A project can be saved, closed, reopened, and validated` tidak terpenuhi untuk operasi MVP. Test 55/55 hijau tidak membantah ini karena tidak ada test join 2 input end-to-end. Temuan desain M-3/M-4 juga belum tertutup dan klaim FROZEN-nya tidak akurat.

**Syarat minimum untuk round 3 (semua harus terpenuhi):**

1. **N-1:** `WorkflowDocument.asGraph()` memakai `addEdgeUnsafe(edge)`; tambah test save->open->validate untuk join 2 input dan union 3 input; buktikan `WorkflowDocument.edges` dan graph hasil rebuild mempertahankan port.
2. **N-2/N-3/N-4:** over-capacity = blocking; validasi skema port per `NodeKind` (source/target) atau DEC-BRIEF owner yang eksplisit; alokasi port kosong + API input terurut; test filter 2 input, join 3 input, port tak dikenal, dan disconnect+reconnect.
3. **N-5/N-6:** 1100x700 tanpa overflow (`document.scrollWidth == 1100`); inspector collapse/resize; ganti seluruh pemakaian token mentah/tertiary untuk teks; hitung ulang dan koreksi klaim FROZEN/tokens.
4. **N-7:** flow outline/source rows keyboard-accessible; walkthrough C6 penuh (tanpa mouse).
5. **N-9/N-10/N-11:** test gap ditutup; komentar kontrak diperbaiki; `plan.md`/`TASKS.md`/`STATE.md` disinkronkan (m-2/m-3/m-4, reviewer, DEC ratified).
6. Jalankan `bash scripts/verify.sh` dan lampirkan output nyata (bukan klaim) di sesi review; jangan membuat tag `p1-gate` sebelum semua di atas hijau.

**Tidak boleh** menandai gate PASS sebagian. Verdict tetap `GATE FAIL` sampai minimal N-1 + N-2 + N-3 + N-4 + N-5/N-6 terverifikasi.

---

## 9. Rekomendasi

Urutan kerja yang disarankan (satu card remediasi baru, tetap di sesi penulis kode):

1. Perbaiki `asGraph()` (satu baris) + test join/union persistensi; jalankan verify.sh. Ini membuka jalan untuk semua test berikutnya.
2. Rapikan severity (`isBlocking`) dan validasi port; tambah test negatif over-capacity/compat/reconnect.
3. Perbaiki toolbar responsif dan inspector collapse/resize; ukur ulang 1100x700 dan 1280x820; update FROZEN setelah review owner (C5).
4. Ganti sisa token kontras; tambah catatan pengukuran di tokens.md yang sesuai pemakaian nyata.
5. Jadikan flow outline/source rows fokusable; ulangi walkthrough keyboard-only.
6. Sinkronkan ledger/board (m-2/m-3/m-4, tag, reviewer, DEC ratified) dan perbaiki komentar kontrak.
7. Minta review round 3 di sesi independen; sertakan output verify.sh dan probe join/union.

Catatan proses: protokol §7 meminta temuan masuk `STATE.md`; review ini dilarang mengubah file selain laporan, jadi handoff wajib menyalin N-1..N-13 ke Backlog/STATE sebelum sesi ditutup.

---

### Lampiran — Perintah dan bukti yang dijalankan

```text
git log --oneline -15
git status --short                         # bersih
git tag -l                                # kosong
bash scripts/verify.sh                    # EXIT=0, 55/55 test
swift test | grep Executed                # 23 + 7 + 5 + 8 + 12 = 55
# compile-probe /tmp (modul .build): asGraph port loss, save/open join,
#   over-capacity severity, weird ports, disconnect+reconnect,
#   schema 0/-1/99, chmod 000 source, relink unknown id, recovery stale backup
# browser: http://127.0.0.1:8766/docs/design/shell.html
#   iframe 1280x820 dan 1100x700; DOM rect/scrollWidth; tabIndex/role;
#   WCAG contrast (rumus relative luminance); Tab walkthrough 17 langkah
```

Output probe lengkap dikutip di §2 dan §7; semua angka dapat direproduksi dari commit `091f814`. Tidak ada file repo yang diubah selain laporan ini, dan tidak ada commit yang dibuat.

**VERDICT: `GATE FAIL`** — syarat round 3: N-1, N-2, N-3, N-4, N-5/N-6, N-7, N-9/N-10/N-11, dengan `scripts/verify.sh` hijau dan test join/union end-to-end.