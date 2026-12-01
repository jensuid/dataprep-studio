# Laporan Gate P2 (round 1) — Data Engine & Explore

- **Tanggal:** 2026-12-01 (Asia/Jakarta)
- **Reviewer:** sesi/agent independen `p2-gate-reviewer` — tidak menulis kode yang direview, tanpa konteks percakapan implementasi
- **Commit yang direview:** `1efa326` (HEAD, `main`); riwayat: `bb32045`, `1efa326`, `41fcc6c`, `0256c9f`, `b84ba94`
- **Keadaan tree sebelum review:** bersih (`git status --short` kosong)
- **Sifat review:** read-only. Satu-satunya file yang ditulis reviewer adalah laporan ini. Probe dijalankan di `/tmp` (dibersihkan setelah review).
- **Keputusan akhir:** rekomendasi reviewer di bawah; **PASS/FAIL tetap diratifikasi owner**.

---

## VERDICT: **FAIL**

Alasan ringkas (rincian di tabel temuan):

1. **Import dapat mematikan proses** pada header yang memicu tabrakan nama turunan (`a,a,a_2`) — crash `SIGILL` di `DataFrame.append` (B-01).
2. **Exit criterion “sampled-vs-exact labeling benar” tidak terpenuhi**: min/max pada profile sampled tetap berlabel `.exact*` (`isExact == true`), padahal Spek §4.3 melarang sample dilabeli exact (B-02).
3. **Crash pada `schemaOverride` saat task dibatalkan** karena force-unwrap `profiler.profile(...).first!` (B-03).
4. **Eviction + reload tidak mereproduksi state dataset** setelah `dropColumn`/`reorderColumns`/override dengan policy non-default: kolom yang di-drop muncul kembali, urutan hilang, nilai string berubah menjadi null (B-04).

Karena ada 4 temuan blocking (dua di antaranya crash proses dan satu melanggar MUST §4.3), verdict **FAIL**. Test suite yang benar-benar hijau (167/167) tidak menutupi temuan ini: assertion yang ada tidak menguji kasus-kasus tersebut (lihat §Kualitas Test).

---

## 1. Eksekusi verifikasi

### 1.1 `./scripts/verify.sh` (jalur resmi)

```
$ ./scripts/verify.sh
verify: swift build
error: 'swift-data-prep': Invalid manifest (compiled with: [...])
sandbox-exec: sandbox_apply: Operation not permitted
error: ExitCode(rawValue: 1)

$ echo $?
1
```

Kegagalan terjadi **sebelum satu baris kode proyek dikompilasi**, pada kompilasi manifest SwiftPM: proses `swiftc` mencoba memakai `sandbox-exec` dan ditolak oleh sandbox bertingkat harness review. Ini **bukan kegagalan kode/repo** dan bukan bukti test merah. Catatan: `swift build` juga gagal dengan cara yang sama, sehingga `scripts/verify.sh` tidak dapat dijalankan apa adanya di lingkungan review ini.

### 1.2 Jalur fallback yang diminta

```
$ swift build --disable-sandbox
Build complete! (2.29s)          # exit 0

$ swift test --disable-sandbox
Executed 167 tests, with 0 failures (0 unexpected) in 24.615 (24.649) seconds
```

Jumlah suite yang dilaporkan: **167 test, 0 failure, 0 skip**. Ini konsisten dengan klaim STATE/gate note `167/167`. Perbedaan satu-satunya dengan jalur resmi adalah flag `--disable-sandbox` (kebutuhan harness), bukan perubahan perilaku test.

### 1.3 Uji flakiness responsiveness (3×)

```
$ swift test --disable-sandbox --filter 'P2IntegrationTests/testImportProfileExportDoNotBlockMainActor'   (3×)
RUN 1: passed, 36.742 s
RUN 2: passed, 40.744 s
RUN 3: passed, 42.574 s
```

3/3 lulus; tidak ada flakiness yang teramati. Durasi tinggi pada ketiga run karena berjalan bersamaan dengan kompilasi probe di mesin yang sama; pada full suite test ini termasuk dalam 12.16 s untuk seluruh `P2IntegrationTests`.

### 1.4 Probe read-only

Probe dibuat sebagai package SPM sementara di `/tmp/p2probe` yang bergantung pada package lokal (path dependency), sehingga **tidak ada file repo yang diubah**. Perintah probe dan output relevan dikutip di tabel temuan. Setelah review, `/tmp/p2probe` dihapus.

---

## 2. Exit criteria P2 (TASKS.md) — penilaian

| Exit criterion (TASKS P2) | Status reviewer | Bukti |
|---|---|---|
| Import/profile/export integration tests hijau | **PASS** | 167/167 via `swift test --disable-sandbox`; `P2IntegrationTests` 4 test lulus |
| Main-thread responsiveness guard lulus | **PASS (dengan catatan kualitas test)** | 3/3 run lulus; ticker MainActor tetap bertick. Assertion hanya `ticks > 0` (lihat §Kualitas Test) |
| Sampled-vs-exact labeling benar | **FAIL** | B-02: `min.isExact == true` dan `max.isExact == true` pada basis `.sampled` |
| Memory/handle contract terbukti | **FAIL (parsial)** | B-04: reload tidak mereproduksi drop/reorder/policy; M-08: “in-use” hanya manual pin |
| Source file tidak berubah saat export | **PASS** | Test + probe: source bytes sama; export via symlink ke source juga ditolak |
| Fixture corpus tersedia | **PASS** | `spikes/fixtures/small.csv` (10.000 baris data) + `dirty.csv` ada dan dipakai |

Catatan: dua exit criterion berstatus FAIL, sehingga gate tidak dapat PASS/PASS-WITH-CAVEATS meskipun integration suite hijau.

---

## 3. Tabel temuan

Severity: **blocking** = harus diperbaiki sebelum gate; **major** = gap/kontrak signifikan (sebagian sudah diakui sebagai residual); **minor** = edge/polish. Semua saran **tidak diterapkan** oleh reviewer.

| ID | Sev | Kriteria / Spek | Lokasi | Bukti (ringkas) | Expected vs Actual | Saran perbaikan |
|---|---|---|---|---|---|---|
| **B-01** | blocking | §4.2 import robustness; malformed rows tidak boleh silent/crash | `Sources/DataEngine/CSVImport.swift:445-453`, `:290-301` | Probe `/tmp`: header `a,a,a_2` + baris `1,2,3` → proses `SIGILL` exit 132; kontrol `a,a` OK, `a,a,,b` OK. `DataFrame.append` dengan nama duplikat juga `SIGILL` | Header harus menghasilkan nama unik / error terkendali; aktual: `columnNames` menghasilkan `["a","a_2","a_2"]`, lalu `append` fatal | Alokasikan nama terhadap himpunan **semua** nama yang sudah keluar (loop suffix `_2`, `_3`, …), jangan pernah `append` nama duplikat; tambah test `a,a,a_2`, `a,a_2,a`, header kosong/duplikat campuran |
| **B-02** | blocking | §4.3 “Never label a sample-derived statistic as exact”; exit criterion sampled-vs-exact | `Sources/DataEngine/DataProfiler.swift:150-151`, `:160-161`, `:213-214` (bandingkan `:73-75`) | Probe: `basis.isSampled=true`, `statLabel.isSampled=true`, tetapi `min.isExact=true`, `max.isExact=true`, `min=exact(0)` | Min/max sample harus berlabel sampled / `isExact == false`; aktual `.exact(Int)/.exactDouble/.exactDate` | Pisahkan **nilai** dari **basis** (mis. `ProfileValue { value; basis }`, atau `ProfileStatistic` dengan case `.sampled(...)` yang membawa nilai); perbarui test agar memeriksa `min/max` pada profile sampled, bukan hanya `statLabel` |
| **B-03** | blocking | §5.4/§4.3 cancellation & robustness API publik | `Sources/DataEngine/DataEngine.swift:471`, `:502` | Probe: task dibatalkan lalu memanggil `schemaOverride` → `DataEngine/DataEngine.swift:502: Fatal error: Unexpectedly found nil while unwrapping an Optional value`, exit 132 | `CancellationError` dipropagasi / operasi selesai aman; aktual force-unwrap `[]` | Ganti `profiler.profile(...).first!` dengan varian throwing (`try profiler.profile(...)`) dan propagasi `CancellationError`; guard eksplisit; tambah test cancellation untuk `schemaOverride` (termasuk jalur no-op `:471`) |
| **B-04** | blocking | §5.6 “Evicted results can be recomputed from source and configuration”; P2-003 memory/handle | `Sources/DataEngine/DataEngine.swift:640-688` (khusus `:665`), `:764-779`, `:488` | Probe: drop `b` → kolom `[a,c]`, count 2; evict+reload → `[a,b,c]`, count 3. Reorder `c,a,b` → reload `[a,b,c]`. Override `.keepOriginal` (nilai `abc` dipertahankan) → reload `abc` menjadi null | Reload mereproduksi drop/reorder/policy atau menolak eksplisit; aktual silent resurrection/perubahan nilai | Simpan **seluruh** state hasil (drop/reorder/policy per panggilan, bukan hanya `columnTypeOverrides`) di tombstone/config; atau tandai dataset non-recomputable dan tolak eviction; reload harus memakai `tombstone.columnOrder`/schema; tambah test drop/reorder/keepOriginal → evict → reload |
| **M-01** | major | §4.4 “Show successful and failed conversion counts”; §4.2 report | `Sources/DataEngine/ColumnConverter.swift:202-204`, `:355`, `:391` | Probe: 7 nilai invalid, `attempted=7`, `succeeded=0`, `failed=5`, `failedExamples.count=5` | `failed` harus 7; aktual dibatasi 5 karena memakai array contoh yang di-cap | Pisahkan `totalFailureCount` dari `failedExamples` (cap hanya contoh); perbaiki pesan `.conversionRejected`; tambah test ≥7 failure dan policy reject |
| **M-02** | major | §3.5 “Null, empty string, and invalid value MUST be visually distinguishable” | `Sources/DataEngine/DataEngineModels.swift:585-608` (`rows: [[String]]`); `Sources/DataEngine/PreviewPageGenerator.swift:65-95` (null → `""`) | Probe: baris dengan null dan empty string sama-sama menjadi `""`; filter `isNull`→`[0]`, `isEmpty`→`[1]`, tetapi `rows=[["1",""],["2",""]]` | Cell preview membawa status null/empty/invalid; aktual tiga status collapse menjadi string kosong | Tambah model cell (mis. `PreviewCell` enum / mask null-invalid) atau metadata per baris; test pada level tampilan (null ≠ empty ≠ invalid); sesuaikan parity test agar tidak membandingkan string tampilan saja |
| **M-03** | major | §4.4 distinguish null/empty; §4.8 null representation; §3.5 | `Sources/DataEngine/DataEngineModels.swift:377` (default `nullRepresentation=""`); `Sources/DataEngine/CSVExport.swift:51-53`, `:115-125`; `Sources/DataEngine/CSVImport.swift:422-433` | Probe: sebelum export `empty=1,null=0`; export `id,name\n1,\n2,Alice\n`; re-import default → `empty=0,null=1`. Probe lain: field `"NA"` (dikutip) tetap dianggap null | Round-trip mempertahankan null vs empty vs literal token; aktual silent semantic change | Bedakan empty string dengan quoting (`""`) dan null dengan field kosong (atau sebaliknya) dan validasi `nullRepresentation` terhadap `missingValueTokens`/`emptyStringPolicy`; tambah test parity null+empty+literal `"NA"`; jika ambigu, tolak/warn |
| **M-04** | major | §4.8 date/decimal formatting; §4.2 reproducible settings | `Sources/DataEngine/CSVExport.swift:84-95`, `:108-111`; config import `dateFormats` | Probe: date diekspor `2024-01-02T00:00:00Z`; re-import dengan config terekam `["yyyy-MM-dd"]` → schema berubah `.date` → `.string`. Decimal `8.0/9.0` diekspor `8/9`; re-import → `.decimal` → `.integer` | Artefak export dapat diimpor ulang ke schema/nilai yang sama dengan settings terekam; aktual type regression | Tambah opsi format tanggal/decimal di export (default mengikuti `CSVImportConfig`), atau ekspor format yang dijamin bisa diparse balik; test parity date + decimal integral; dokumentasikan kombinasi yang tidak mungkin |
| **M-05** | major (documented) | §4.1 source fingerprint/detect changed; §5.5 fingerprint invalidates; §4.2 reproducible reopen | `Sources/DataEngine/DataEngine.swift:640-688` (tidak ada cek fingerprint), `:25-26` | Probe: source 2 baris → diubah 4 baris → `reload` sukses, `generation` tetap 0, `status=succeeded`, tanpa diagnostic | Source berubah harus terdeteksi (stale/error/konfirmasi); aktual recompute silent di bawah generation lama | Simpan fingerprint (size/mtime/hash) saat import; bandingkan di reload; tandai `.stale` + diagnostic atau minta konfirmasi; test source berubah dan hilang |
| **M-06** | major (documented) | §4.2 “Large-file behavior MUST be measured”; §5.6 larangan klaim ceiling tanpa benchmark | `Sources/DataEngine/DataEngine.swift:161-195` (preflight heuristik); `Sources/DataEngine/MemoryPolicy.swift:8-43` (estimasi) | Gate note §3 butir 2 mengakui belum ada benchmark 1M/release; STATE backlog juga. Full suite 10k selesai 24.6 s, `P2IntegrationTests` 12.16 s; tidak ada angka 1M/RSS | Ada pengukuran atau limitasi eksplisit sebelum load penuh; aktual estimasi + deferral P6 | Jalankan benchmark release 1M (import/profile/export, waktu + RSS/handle) dan catat; atau DEC-BRIEF deferral yang diratifikasi owner dan pastikan UI memberi warning sebelum full load |
| **M-07** | major (documented) | §4.2 “Record import settings so reopening or refreshing is reproducible”; §4.1 project | In-memory `sourceConfig` (`Sources/DataEngine/DataEngine.swift:118`, `:508-515`); `Sources/Persistence/ProjectModels.swift` `ImportConfiguration` belum terhubung | STATE backlog “persist/replay settings”; test hanya `CSVImportConfig` Codable round-trip, bukan save/open project | Settings replay dari `*.dataprep` setelah reopen; aktual hanya di memori | Petakan `CSVImportConfig` ↔ `Persistence.ImportConfiguration`, simpan bersama `DatasetReference`, test save/open/replay; atau DEC-BRIEF |
| **M-08** | major | §5.6 “Never evict a result currently in use”; TASK-P2-003 DoD | `Sources/DataEngine/DataEngine.swift:748-762` (kandidat hanya exclude pinned/protected) | Code review + test: dataset yang tidak di-pin dapat dievict oleh import berikutnya; akses berikutnya melempar `datasetEvicted` (recoverable) | “In use” (preview/Explore aktif) terlindungi otomatis; aktual hanya manual `pin` | Tambah refcount/lease untuk handle yang sedang dipakai UI, atau nyatakan kontrak “in-use = pinned” di Spek/DEC-BRIEF; UI wajib pin dataset aktif; test eviction saat “in use” |
| **M-09** | major | §4.3 required profile fields (numeric distribution histogram; type suggestion with confidence) | `Sources/DataEngine/DataProfiler.swift:237-267` (hanya distinct/top-frequency, tanpa histogram bin); `Sources/DataEngine/ColumnConverter.swift:443-480` (inference tanpa confidence) | Code review; tidak ada model histogram/confidence; test tidak menutup | Histogram numeric + confidence suggestion; aktual tidak ada | Tambahkan struktur data histogram dan confidence (rendering UI tetap non-goal); atau DEC-BRIEF eksplisit bahwa field ini ditunda |
| **M-10** | major | §4.8 export dialog: estimated row/column count + warning unresolved errors; date/decimal formatting | `Sources/DataEngine/DataEngine.swift:565-602` (artifact hanya setelah write); `Sources/DataEngine/DataEngineModels.swift:365-386` (settings tanpa format) | Code review; `ExportArtifact` post-write; tidak ada API preflight/warning | Estimasi + warning sebelum export; aktual tidak ada | Tambah `preflightExport` (row/col count, warning diagnostics) dan opsi format; test warning saat dataset punya diagnostic |
| **m-01** | minor | §4.4 filter determinism / value editor sesuai tipe | `Sources/DataEngine/PreviewQuery.swift:258-278`, `:405-427` | Probe: `notEquals` nilai tak terparse pada kolom decimal → 2 baris (semua non-null); `equals` nilai sama → 0 | Nilai tidak valid harus error / tidak match; aktual `notEquals` match semua | Validasi/parse nilai filter lebih dulu; pilih error atau no-match yang konsisten; test nilai invalid |
| **m-02** | minor | §3.5 bounded preview; konfigurasi `maxPreviewRows` | `Sources/DataEngine/DataEngine.swift:133`, `:145-152` | Probe: `DataEngine(maxPreviewRows: 3)` import 20 baris → `previewPages[0].rows.count=20`, `limit=100` | Batas engine berlaku juga untuk preview hasil import; aktual hardcode 100 dan mengabaikan `maxPreviewRows` | Gunakan `min(maxPreviewRows, …)` + konstanta bernama; test import preview bound |
| **m-03** | minor | §4.4 conversion counts | `Sources/DataEngine/DataEngine.swift:458-473` | Probe: no-op override pada kolom yang sudah integer (1, null) melaporkan `attempted=2, succeeded=2, failed=0`, padahal frame `[1, nil]` | Hitung dari nilai yang benar-benar terkonversi; aktual menghitung nilai non-null mentah | Turunkan count dari frame/konversi aktual atau laporkan “no-op” |
| **m-04** | minor | §4.2 import empty/header-only behavior | `Sources/DataEngine/CSVImport.swift:244-252` | Probe: file `a,b\n` → `emptyFile` | Keputusan owner: dataset 0 baris valid atau error khusus; aktual error generik | Pisahkan error “header-only” dari “empty file”; atau dukung 0 baris; test |
| **m-05** | minor | §4.2 blank line handling konsisten | `Sources/DataEngine/CSVImport.swift:158-171` (kondisi `columns.count > 1`) | Probe: CSV 1 kolom `v\n1\n\n2\n` → 3 baris, `skipped=0`, baris kosong menjadi nilai kosong | Kebijakan blank line seragam; aktual hanya >1 kolom | Dokumentasikan/ratifikasi perilaku 1 kolom; atau terapkan aturan yang sama dengan test |
| **m-06** | minor | §5.4 DataFrame isolation boundary | `Sources/DataEngine/DataEngine.swift:231-237` (`public func dataset` mengembalikan `DataFrame` keluar actor) | Code review; dipakai test; tidak ada strict-concurrency/audit | DataFrame tetap dalam boundary/terdokumentasi; aktual API publik mengembalikan DataFrame | Jadikan internal/`@available` terbatas, atau dokumentasikan ownership + aktifkan strict concurrency check |
| **m-07** | minor | §4.8 overwrite safety | `Sources/DataEngine/DataEngine.swift:581-584`, `Sources/DataEngine/CSVExport.swift:63-68` | Code review: `fileExists` lalu `replaceItemAt` (TOCTOU) | Cegah overwrite walau file muncul di antara cek dan write | Buat destination secara eksklusif (`O_EXCL`) atau gunakan mekanisme atomic yang menghormati policy |
| **m-08** | minor | §4.8 delimiter validation | `Sources/DataEngine/CSVExport.swift:29-31` | Code review: hanya cek `count == 1`; delimiter newline/quote tidak ditolak | Validasi setara import (`CSVImport.validate`) | Validasi delimiter/quote/escape export |
| **m-09** | minor | §4.2 preserve original source values | `Sources/DataEngine/CSVImport.swift:116-120` | Code review: `\r\n` dinormalisasi juga di dalam quoted field | Nilai source di dalam quoted field tidak berubah line ending; aktual `\r\n` → `\n` | Normalisasi hanya batas record di luar quote, atau dokumentasikan normalisasi |
| **m-10** | minor | §4.3/§4.2 schema nullability | `Sources/DataEngine/CSVImport.swift:303-305` | Code review: `nullable: true` untuk semua kolom | Nullability sesuai data; aktual selalu true | Hitung dari ada/tidaknya null |
| **m-11** | minor | §5.6 performance | `Sources/DataEngine/PreviewPageGenerator.swift:86`; `Sources/DataEngine/PreviewQuery.swift:398`, `:433-448` | Code review: `ISO8601DateFormatter()` dibuat per cell/per comparison | Formatter di-cache per request/engine | Pakai formatter bersama (thread-safe/lokal actor) |
| **m-12** | minor | §4.2 diagnostic line contract | `Sources/DataEngine/CSVImport.swift:279-286` | Code review: `ImportIssue(line: 0)` untuk conversion failure, padahal doc `line` 1-based | Line valid/omitted; aktual 0 | Ganti dengan line record terkait atau field opsional |

**Jumlah temuan:** 4 blocking, 10 major, 12 minor (26 total).

---

## 4. Rincian bukti untuk temuan blocking

### B-01 — crash import pada tabrakan nama header

Reproduksi (package probe di `/tmp`, path dependency ke repo; tidak mengubah repo):

```
CASE control duplicate 'a' (existing test) header=a,a
  OK schema=["a", "a_2"]
CASE literal a_2 collides with generated suffix header=a,a,a_2
  <proses mati: Illegal instruction: 4, exit 132>
```

`columnNames` (`CSVImport.swift:445-453`) hanya memeriksa `seen` berdasarkan nama **base**, bukan nama yang sudah dihasilkan. Untuk `a,a,a_2`: `a`, `a_2`, lalu `a_2` lagi. `sourceFrame.append(column:)` (`:292`) memanggil `DataFrame.append` dengan nama duplikat; TabularData melakukan trap (dibuktikan terpisah: append dua `Column<String>` bernama `a` juga `SIGILL`). Dampak: file CSV yang tampak wajar (mis. `id,id,id_2`) mematikan aplikasi saat import. Test yang ada (`ImportContractTests.swift:353-359`) hanya memakai `a,a,,b` sehingga tidak menutup kasus ini.

### B-02 — sampled min/max berlabel exact

```
PROBE2 sampled basis=true statLabel.isSampled=true min.isExact=true max.isExact=true min=exact(0)
```

`DataProfiler` membuat `statLabel` sampled (`:73-75`) tetapi `profileNumeric`/`profileDate` selalu membungkus min/max dengan `.exact*` (`:150-151`, `:160-161`, `:213-214`). `ProfileStatistic.isExact` karena itu mengembalikan `true` untuk statistik yang dihitung dari sample 3 dari 20 baris. Ini bertentangan langsung dengan §4.3 (“Never label a sample-derived statistic as exact”) dan dengan exit criterion “sampled-vs-exact labeling benar”. Test `testQuickProfileSamplesAboveThresholdAndNeverLabelsExact` (`ProfilingContractTests.swift:51-70`) dan `P2IntegrationTests.swift:145-147` hanya memeriksa `statLabel`, sehingga bug ini lolos.

### B-03 — crash `schemaOverride` saat cancellation

```
imported
task cancelled; calling schemaOverride
DataEngine/DataEngine.swift:502: Fatal error: Unexpectedly found nil while unwrapping an Optional value
exit 132
```

`DataEngine.schemaOverride` memanggil convenience `DataProfiler.profile(frame:schema:)` yang menelan error dengan `try?`; saat task sudah dibatalkan, `Task.checkCancellation()` melempar `CancellationError`, convenience mengembalikan `[]`, lalu `.first!` trap. Jalur no-op (`:471`) memiliki pola yang sama. Ini adalah crash proses pada API publik, bukan sekadar error yang bisa ditangani.

### B-04 — eviction/reload tidak setia pada transform hasil

```
PROBEK dropSchema=["a","c"] countAfterDrop=2 tombstoneColumnCount=2
       before=["a","c"] afterReloadColumns=["a","b","c"] reloadedColumnCount=3
PROBEL orderAfterReload=["a","b","c"]            # reorder c,a,b hilang
PROBEM after override schema=["v:string"] applied=string policy=keepOriginal
       after reload rows=[["1"], [""]]            # "abc" berubah menjadi null
```

`reload` selalu mengimpor ulang dari `sourceURL` + `sourceConfig` dan menetapkan `columnOrder: imported.schema.map(\.name)` (`:665`). `dropColumn`, `reorderColumns`, dan policy per panggilan `schemaOverride` tidak direkam ke config (hanya tipe override di `:488`). Akibatnya, setelah eviction (yang dapat terjadi otomatis karena budget), dataset bisa mendapat kembali kolom yang sudah di-drop, kehilangan urutan, atau mengubah nilai string menjadi null — tanpa error. Tombstone bahkan menyimpan `columnCount=2` sementara hasil reload memiliki 3 kolom. Ini melanggar §5.6 dan membuat klaim “memory/handle contract terbukti” tidak sah untuk dataset yang pernah dimutasi setelah import.

---

## 5. Klaim yang berhasil diverifikasi independen

Berikut klaim gate note/STATE yang **terbukti** (bukan hanya diulang):

1. **Tree bersih & riwayat commit** — `git status --short` kosong; `git log --oneline -8`: `1efa326`, `bb32045`, `5a6cd81`, `41fcc6c`, `c821276`, `0256c9f`, `5f2e95c`, `b84ba94`. Commit per task menyebut `P2/TASK-*`; tidak ada commit review yang menyelinap.
2. **Test suite 167/167** — `swift test --disable-sandbox` melaporkan 167 test, 0 failure, 0 skip. Jumlah ini konsisten dengan penjumlahan test per file (21+27+14+4+16+11+4 = 97 test DataEngine + 70 baseline P1).
3. **Import report invariant** — probe gabungan malformed + blank + preview limit: `read=6 imported=2 skipped=2 quarantined=0 omitted=2 accounted=6 invariant=true`. Test bounded report (1100 issue → 1000 + `issuesTruncated`) juga lulus.
4. **Parser import** — quote/doubled quote/escape custom/multiline/BOM/CRLF/header duplikat (non-collision) lulus test; blank line dihitung; policy fail/skip/quarantine berperilaku dan menghitung; source value `0001` dipertahankan sampai override.
5. **Inferensi semua baris** — `testInferenceScansAllRowsNotJustTheFirstValue` lulus; decimal/thousands/date format eksplisit lulus; tanggal tanpa format tidak ditebak (didokumentasikan).
6. **Preview deterministik** — projection order, `rowIDs` = indeks source, filter null semantics (`equals/notEquals` tidak match null; `isNull` match), empty vs null via filter, sort stabil dan tidak mengubah frame, offset/limit dan `maxPreviewRows` pada `preview()` lulus test.
7. **Profiling (kecuali labeling min/max)** — sampling deterministik, threshold/sample size configurable, cache per generation+mode+config, progress per kolom, cancellation profiling, decimal/date min/max bertipe benar pada full scan — semua lulus test.
8. **Runtime metadata** — `DatasetRuntimeMetadata` metadata-only (Mirror audit), non-Codable, Equatable, tanpa DataFrame; diagnostics import/override benar.
9. **Memory/lifecycle (untuk dataset import-only)** — LRU budget (0 = unlimited), pin mencegah eviction, tombstone metadata, `datasetEvicted`, reload dari source (tanpa perubahan), pipeline non-recomputable tidak pernah dievict, `datasetPinned`/`datasetNotRecomputable` eksplisit, over-budget status — diuji dan/atau diprobe.
10. **Export source safety** — export ke source langsung ditolak; export ke **symlink** yang menunjuk source juga ditolak (`exportWouldOverwriteSource`), source bytes dan symlink tetap utuh; overwrite default `.failIfExists`; artifact `byteCount` sama dengan ukuran file sebenarnya (probe 16 == 16); kegagalan encoding tidak meninggalkan file temp.
11. **Responsiveness** — `testImportProfileExportDoNotBlockMainActor` lulus 3/3; ticker MainActor tetap berjalan selama import/profile/export (dengan catatan kualitas assertion di §6).
12. **Tidak ada test yang dihapus/dilemahkan** — satu-satunya test lama yang diganti adalah `testEvictionPolicy` → `testBudgetEvictionPolicy`; penggantinya **lebih kuat** (error spesifik, tombstone, memory status), bukan dilemahkan. Diff test P2 hanya menambah assertion.

---

## 6. Kualitas test (kritik assertion, bukan hanya angka)

Test suite benar-benar 167/167, tetapi beberapa assertion tidak menguji kontrak yang diklaim:

| Test | Masalah | Dampak |
|---|---|---|
| `ProfilingContractTests.testQuickProfileSamplesAboveThresholdAndNeverLabelsExact` (`:51-70`) dan `P2IntegrationTests.testSampledVersusExactLabelingOnRepresentativeFixture` (`:145-147`) | Hanya memeriksa `statLabel`; tidak memeriksa `min.isExact`/`max.isExact`; nama test mengklaim “never labels exact” | Membiarkan B-02 lolos |
| `ImportContractTests.testDuplicateAndEmptyHeaderNamesAreMadeUnique` (`:353-359`) | Hanya `a,a,,b`; tidak ada kasus nama literal yang bertabrakan dengan suffix generated | Membiarkan B-01 (crash) lolos |
| `ImportContractTests.testImportOverrideFailuresAreReportedNotSilent` (`:394-408`) | Hanya 1 failure, ≤5 | Membiarkan M-01 (cap 5) lolos |
| `LifecycleMemoryExportTests.testExportParityRoundTrip...` (`:261-295`) dan `P2IntegrationTests...RoundTrip` (`:118-122`) | Membandingkan `PreviewPage.rows` (string tampilan), bukan tipe/null/empty; tidak ada date/decimal parity | Menyembunyikan M-02/M-03/M-04 |
| `P2IntegrationTests.testImportProfileExportDoNotBlockMainActor` (`:226`, `:237`, `:251`) | Assertion hanya `ticker.ticks > 0`; tidak mengukur lama blok atau gap | Guard responsivitas lemah (tetapi secara struktural masih membuktikan engine bukan MainActor) |
| `RuntimeMetadataTests.testRuntimeMetadataContainsNoDataFrame` (`:108`) | `XCTAssertEqual(metadata, metadata)` tautologis (audit Mirror sebelumnya nyata) | Noise, bukan bukti Equatable |
| Tidak ada test | cancellation `schemaOverride`; reload setelah drop/reorder/keepOriginal; reload source berubah/hilang; in-use eviction; header collision; conversion ≥6 failure | Semua temuan B-03/B-04/M-01/M-08 tidak tertangkap |

**Flakiness:** 3 run responsiveness lulus tanpa flake. Tidak ada indikasi test saling bergantung; suite berjalan 24.6 s. Kekhawatiran utama bukan flakiness, melainkan **cakupan assertion** di atas.

---

## 7. Kepatuhan protokol & scope

| Aspek | Penilaian |
|---|---|
| §2 loop (READ→PLAN→BUILD→VERIFY→EVIDENCE→HANDOFF) | Commit per task dengan pesan `P2/TASK-*`, verify diklaim dan dapat direproduksi (fallback). Tidak ada bukti sesi melompati verify; STATE mencatat angka per tahap (118/149/163/167). |
| §4 scope control | Tidak ada scope creep ke UI/P3/P4. P2-DESIGN dan P2-005 ([UI] Explore) tetap TODO/BLOCKED. Perubahan hanya DataEngine + test + docs. |
| §7 anti self-review | Review ini dilakukan di sesi/agent berbeda, tanpa konteks implementasi; reviewer tidak mengubah kode. |
| §8 DEC-BRIEF | STATE menyatakan “Tidak ada” keputusan tertunda; padahal ada beberapa keputusan yang secara implisit diambil (mis. `ProfileStatistic.exact` sebagai payload, pin = in-use, deferral benchmark). Lihat pertanyaan owner. |
| Kejujuran STATE/gate note | Residual gap dicatat terbuka (benchmark, settings, fingerprint, formatting) — positif. Namun gate note menyatakan “Sampled-vs-exact labeling **PASS**” dan “Memory/handle contract **PASS**”, yang menurut bukti di atas **overstated** (B-02, B-04). |
| Klaim benchmark | Tidak ada klaim 1M/release yang tidak dilakukan; gate note eksplisit menyebut belum ada. Tidak ada pelanggaran klaim benchmark. |
| Test dimanipulasi | Tidak ditemukan penghapusan/pelemahan assertion; satu test diganti dengan versi lebih kuat. |
| Sumber tidak berubah | Import read-only; export source protection diuji + diprobe (langsung & symlink). |
| Verify resmi | `./scripts/verify.sh` tidak dapat dijalankan di harness review (sandbox manifest), bukan kegagalan kode. Perlu keputusan owner apakah `swift test --disable-sandbox` diterima sebagai bukti setara. |

---

## 8. Limitasi & pertanyaan untuk owner

1. **Scope gate:** Milestone bernama “Data Engine & Explore”, tetapi P2-DESIGN dan P2-005 ([UI] Explore) masih TODO/BLOCKED. Apakah gate P2 boleh lulus untuk **engine saja** sementara UI/design deferred (C1 tetap melarang `[UI]` sebelum FROZEN)? Rekomendasi reviewer: setelah blocking diperbaiki, ratifikasi **gate engine** secara eksplisit dan catat P2-Explore sebagai gate terpisah; jangan menyebut milestone selesai.
2. **`ProfileStatistic.exact*`:** Apakah `.exact` dimaksudkan sebagai *tipe payload* (bukan basis)? Jika ya, nama/`isExact` menyesatkan dan melanggar §4.3; perlu rename + basis terpisah. Jika tidak, B-02 harus diperbaiki dan test-nya diperkuat.
3. **Definisi “in use”:** Apakah `pin` manual adalah kontrak resmi pengganti “result currently in use” (§5.6)? Jika ya, perlu DEC-BRIEF yang menyatakannya; jika tidak, perlu refcount/lease.
4. **Reload vs transform:** Apakah `dropColumn`/`reorderColumns`/policy per panggilan termasuk state yang harus direkam, atau reload harus menolak dataset yang sudah dimutasi? Saat ini keduanya tidak: reload diam-diam mengubah data (B-04).
5. **Verify resmi:** Apakah owner menerima `swift test --disable-sandbox` sebagai bukti setara untuk review ini? `./scripts/verify.sh` gagal hanya karena `sandbox-exec` ditolak harness.
6. **Deferral yang perlu diratifikasi:** benchmark 1M/release (M-06), persistensi settings ke `*.dataprep` (M-07), histogram/confidence §4.3 (M-09), format export §4.8 (M-04/M-10), fingerprint reload (M-05). Sebagian sudah di backlog, tetapi §4.2 “settings reproducible” dan “large-file MUST be measured” adalah MUST — perlu DEC-BRIEF, bukan hanya catatan backlog.
7. **Perilaku header-only & blank line 1 kolom:** apakah dataset 0 baris valid, dan apakah blank line pada CSV 1 kolom adalah baris null (m-04/m-05)? Perlu keputusan, bukan improvisasi.
8. **Filter invalid:** apakah `notEquals` dengan nilai tak terparse seharusnya error, tidak match, atau match semua (m-01)? Saat ini perilakunya asimetris terhadap `equals`.
9. **`maxPreviewRows`:** apakah batas ini berlaku juga untuk `ImportResult.previewPages` (m-02), atau preview hasil import memang halaman terpisah berukuran 100?
10. **Test responsiveness:** cukupkah `ticks > 0`, atau perlu ambang minimum tick/gap agar benar-benar membuktikan tidak ada blok main actor jangka panjang?

---

## 9. Lampiran — perintah & output ringkas

```bash
# 1) jalur resmi (gagal karena sandbox harness, bukan kode)
./scripts/verify.sh
#   error: 'swift-data-prep': Invalid manifest ...
#   sandbox-exec: sandbox_apply: Operation not permitted
#   exit 1

# 2) fallback
swift build --disable-sandbox          # Build complete! exit 0
swift test --disable-sandbox           # 167 tests, 0 failures, 24.615 s

# 3) flakiness responsiveness (3x)
swift test --disable-sandbox \
  --filter 'P2IntegrationTests/testImportProfileExportDoNotBlockMainActor'
#   passed 36.742 s / 40.744 s / 42.574 s

# 4) probe kontrak (package /tmp, path dependency; bukan bagian repo)
#   B-01: header a,a,a_2 -> SIGILL exit 132
#   B-02: sampled min.isExact=true max.isExact=true
#   B-03: cancelled schemaOverride -> DataEngine.swift:502 fatal error
#   B-04: drop/reorder/keepOriginal -> reload berubah (lihat §4)
#   M-01: attempted=7 succeeded=0 failed=5
#   M-02/M-03: null vs empty -> string ""; export/reimport empty=1/null=0 -> empty=0/null=1
#   M-04: date .date -> .string; decimal 8.0/9.0 -> integer
#   M-05: source 2 baris -> 4 baris, reload generation tetap 0, status succeeded
#   m-02: maxPreviewRows=3, import preview 20 baris, limit 100
#   invariant: read=6 imported=2 skipped=2 quarantined=0 omitted=2
```

**Kebersihan:** tidak ada perubahan kode/test/STATE/TASKS; `git status --short` sebelum review kosong; satu-satunya file baru adalah laporan ini. `/tmp/p2probe` dihapus setelah review.

---

## 10. Rekomendasi akhir

**FAIL.** Perbaiki minimal B-01..B-04, lalu jalankan ulang gate (round 2) dengan test regresi untuk setiap temuan. Temuan major/minor boleh masuk backlog hanya jika owner meratifikasi deferral-nya melalui DEC-BRIEF; jangan menutup gate dengan alasan “suite sudah 167/167”.
