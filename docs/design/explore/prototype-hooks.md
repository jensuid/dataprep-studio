# Explore — Prototype Hooks (P2)

> **Status: REVISION 2 — r2 PASS-WITH-CAVEATS; FROZEN pending sign-off.** Dokumen ini adalah kontrak wiring untuk card `[UI]` TASK-P2-005.
> Semua nama API di bawah diverifikasi dari `Sources/DataEngine/*.swift` (P2 `p2-engine-gate`), bukan diasumsikan.
> Tidak ada kode yang diubah di `Sources/`; pseudocode hanya ilustrasi.

---

## 1. ID scheme

Format: `EX-<AREA>-<NN>`; stabil untuk annotation wireframe, accessibility identifier, dan UI test.
Area: `TOOL`, `SRC`, `IMP`, `PRE`, `PRV`, `PRF`, `DIA`, `EXP`, `DS`, `A11Y`.

Contoh: `EX-IMP-PREVIEW` = tombol preview import; `EX-PRV-CELL-42-total` = sel baris rowID 42 kolom total.

Aturan:
- ID **tidak** memakai teks tombol (copy bisa berubah tanpa memutus test).
- ID untuk item dinamis memakai nama kolom/rowID yang stabil, bukan indeks tampilan.
- Setiap ID yang punya label VoiceOver wajib punya pasangan `accessibilityLabel` di tabel §9.

---

## 2. Struktur yang diusulkan

```swift
@MainActor
final class ExploreModel: ObservableObject {
    private let engine: DataEngine                  // actor; never store DataFrame
    private let sourceURL: URL?                     // known for in-session import
    @Published var activeHandle: ResultHandle?
    @Published var datasetPhase: DatasetPhase = .empty
    @Published var importState: ImportState = .idle
    @Published var previewState: PreviewState = .idle
    @Published var profileState: ProfileState = .idle
    @Published var exportState: ExportState = .idle
    @Published var diagnostics: [RuntimeDiagnostic] = []
    private var profileTask: Task<Void, Never>?
    private var previewTask: Task<Void, Never>?
}

enum DatasetPhase {
    case empty
    case resident(handle: ResultHandle, metadata: DatasetRuntimeMetadata)
    case evicted(metadata: DatasetRuntimeMetadata)
    case reloading(metadata: DatasetRuntimeMetadata)
    case sourceChanged(metadata: DatasetRuntimeMetadata)
    case sourceMissing(metadata: DatasetRuntimeMetadata)
}
```

**Aturan isolasi:** `DataEngine` adalah `public actor`; semua panggilan `await`. UI hanya menyimpan
`ResultHandle`, `DatasetRuntimeMetadata`, `PreviewPage`, `ProfileResult`, `ExportArtifact`, dan config — tidak
pernah `DataFrame` (Spek §5.3/§5.4).

### 2.1 Peta anotasi wireframe → ID

| Wireframe | Anotasi / elemen | ID |
|---|---|---|
| W1 | 1 delimiter · 2 encoding · 3 decimal/thousands · 4 null tokens · scope | `EX-IMP-DELIM`, `EX-IMP-ENCODING`, `EX-IMP-DECIMAL`, `EX-IMP-THOUSANDS`, `EX-IMP-NULL-TOKENS`, `EX-IMP-SCOPE` |
| W1 | file, header, quote, escape, date, locale, malformed, empty-string policy | `EX-IMP-CHOOSE`, `EX-IMP-HEADER`, `EX-IMP-QUOTE`, `EX-IMP-ESCAPE`, `EX-IMP-DATE`, `EX-IMP-LOCALE`, `EX-IMP-MALFORMED`, `EX-IMP-EMPTY-POLICY` |
| W2 | 1 report · 2 types · 3 load full · 4 basis | `EX-IMP-REPORT`, `EX-IMP-TYPES`/`EX-IMP-TYPE-<col>`, `EX-IMP-LOAD-FULL`, `EX-IMP-PREVIEW` |
| W3 | fail/skip/quarantine · preflight · conversion rejected | `EX-IMP-MALFORMED`, `EX-IMP-SNIFF`, `EX-IMP-SCOPE`, `EX-IMP-INVALID-POLICY` |
| W4 | 1 pin · 2 page · 3 sort · 4 cells · 5 row ID · 6 selection · 7 profile · 8 columns | `EX-SRC-PIN`, `EX-PRV-PAGE`, `EX-PRV-SORT`, `EX-PRV-CELL-<id>-<col>`, `EX-PRV-ROW-<id>`, `EX-PRV-QUERY`, `EX-PRF-BASIS`, `EX-PRV-COLUMNS` |
| W5 | empty / no-match / loading / evicted / columns / filter / cell detail | `EX-PRV-EMPTY`, `EX-PRV-QUERY`, `EX-PRV-COLUMNS`, `EX-PRV-FILTER`, `EX-PRV-CELL-<id>-<col>`, `EX-DS-RELOAD` |
| W6 | quick / full / progress / cancel / diagnostics | `EX-PRF-MODE-QUICK`, `EX-PRF-MODE-FULL`, `EX-PRF-PROGRESS`, `EX-PRF-CANCEL`, `EX-DIA-ITEM-<n>` |
| W7 | destination · quote · null · encoding · overwrite · source protection | `EX-EXP-DEST`, `EX-EXP-VALIDATE`, `EX-EXP-NULL`, `EX-EXP-ENCODING`, `EX-EXP-OVERWRITE-CONFIRM`, `EX-EXP-PRIMARY` |
| W8 | partial · evicted · changed · missing · over budget · pinned | `EX-DS-BANNER`, `EX-DS-RELOAD`, `EX-DS-REIMPORT`, `EX-SRC-EVICT`, `EX-SRC-PIN` |
| W9 | success / failure | `EX-EXP-SHOW`, `EX-EXP-PRIMARY` |

Pohon view (indikatif):

```
ExploreRootView                         EX-ROOT
├─ ExploreToolbarView                   EX-TOOL
├─ SourceSidebarView                    EX-SRC
│   └─ SourceRowView(handle)            EX-SRC-ROW-<id>
├─ PreviewGridView                      EX-PRV
│   ├─ PreviewToolbarView               EX-PRV-TOOLBAR
│   ├─ CellStatusView                   EX-PRV-CELL-<rowID>-<col>
│   └─ PaginationView                   EX-PRV-PAGE
├─ InspectorView
│   ├─ ProfilePanelView                 EX-PRF
│   └─ DiagnosticsPanelView             EX-DIA
├─ ImportSheetView                      EX-IMP
└─ ExportSheetView                      EX-EXP
```

---

## 3. Aksi import

| ID | Kontrol | Engine call (aktual) | Prasyarat | Sukses | Error → state |
|---|---|---|---|---|---|
| `EX-IMP-CHOOSE` | Choose file… | — (`NSOpenPanel`) | — | URL terpilih | — |
| `EX-IMP-SNIFF` | otomatis setelah file | `await engine.preflightImport(url:config:)` | URL ada | `ImportPreflight` (size, estimated rows/cols, fits, recommendation) | `ImportError.fileNotFound/fileNotReadable` → inline file error |
| `EX-IMP-DELIM` | Delimiter | validasi lokal → config | 1 karakter; ≠ decimal/thousands; bukan newline/quote | config berubah | `invalidConfiguration` sebelum import |
| `EX-IMP-HEADER` | Header toggle | config.hasHeader | — | — | — |
| `EX-IMP-ENCODING` | Encoding | config.encoding | didukung | — | `unsupportedEncoding` |
| `EX-IMP-QUOTE` | Quote | config.quoteCharacter | 1 karakter | — | `invalidConfiguration` |
| `EX-IMP-ESCAPE` | Escape | config.escapeCharacter | 0/1 karakter | — | — |
| `EX-IMP-DECIMAL` | Decimal | config.decimalSeparator | ≠ thousands | — | — |
| `EX-IMP-THOUSANDS` | Thousands | config.thousandsSeparator | ≠ decimal | — | — |
| `EX-IMP-DATE` | Date format | config.dateFormats | format valid | — | — |
| `EX-IMP-LOCALE` | Locale | config.localeIdentifier | — | — | — |
| `EX-IMP-NULL-TOKENS` | Null tokens | config.missingValueTokens | array; kosong = tidak ada token null | — | — |
| `EX-IMP-EMPTY-POLICY` | Empty field | config.emptyStringPolicy | — | — | — |
| `EX-IMP-MALFORMED` | Malformed policy | config.malformedRowPolicy | — | — | `malformedRow` / `noValidRows` |
| `EX-IMP-INVALID-POLICY` | Invalid value policy | config.invalidValuePolicy | — | — | `conversionRejected` |
| `EX-IMP-SCOPE` | Preview vs full | config.previewRowLimit (`Int?`) | — | — | — |
| `EX-IMP-TYPE-<col>` | Type override | config.columnTypeOverrides[col] | tipe `ColumnType` | — | `conversionRejected` |
| `EX-IMP-PREVIEW` | Preview first N rows | `await engine.importCSV(url:config:)` | config valid | `(handle, ImportResult)`; pin draft; `isPartial` | lihat §10 |
| `EX-IMP-UPDATE` | Update preview | `importCSV` baru; buang draft lama **setelah** sukses | preview ada | draft baru | pertahankan draft lama bila gagal |
| `EX-IMP-LOAD-FULL` | Load full file | `await engine.importCSV(url:configWithLimitNil)` | preview sukses (opsional) | handle final; pin; tutup sheet | tetap di sheet |
| `EX-IMP-CANCEL` | Cancel | `await engine.removeDataset(draftHandle)` + `unpin` | — | tidak ada perubahan | — |
| `EX-IMP-REPORT` | View report | dari `ImportResult.report` | ada report | sheet/panel report | — |

### 3.1 Urutan yang mengikat

```swift
// Preview first
var config = editingConfig
config.previewRowLimit = 5_000
let (draftHandle, result) = try await engine.importCSV(url: url, config: config)
try await engine.pin(handle: draftHandle)         // draft is in use
importState = .previewReady(draftHandle, result)

// Load full
var full = result.settings                       // effective, replayable
full.previewRowLimit = nil
let (handle, imported) = try await engine.importCSV(url: url, config: full)
try await engine.pin(handle: handle)              // pin before showing
if let old = draftHandle {
    await engine.unpin(handle: old)
    await engine.removeDataset(handle: old)
}
activeHandle = handle
```

Catatan:
- **Jangan** menjalankan preview import pada setiap perubahan kontrol. Perubahan setting menandai preview
  “stale”; aksi `Preview`/`Update preview` eksplisit.
- **Jangan** membawa `previewRowLimit` ke full import.
- **Jangan** memakai `ImportResult.previewPages` sebagai grid utama setelah full import; panggil `preview(...)`.
- `ImportResult.settings` adalah config efektif (termasuk override/policy yang diterapkan). Simpan untuk
  re-import/reload; jangan menyusun ulang dari state UI.
- Jika full import gagal, draft preview tetap ada dan tetap pinned sampai sheet ditutup; jangan hapus lebih dulu.

---

## 4. Aksi preview

| ID | Kontrol | Engine call | Catatan |
|---|---|---|---|
| `EX-PRV-QUERY` | setiap perubahan search/filter/sort/page/columns | `await engine.preview(handle:query:)` | satu jalur query; debounce 200–300 ms untuk search |
| `EX-PRV-SEARCH` | Search | isi `PreviewSearch(query:columnNames:)` | `columnNames: nil` = semua kolom |
| `EX-PRV-FILTER` | Filter builder | tambah `PreviewFilter(column:op:value:)` | operator dari `FilterOperator` |
| `EX-PRV-SORT` | Sort | `PreviewSort(column:direction:)` | preview-only; frame tidak berubah |
| `EX-PRV-COLUMNS` | Visibility | `PreviewProjection(visibleColumns)` | tidak mengubah schema |
| `EX-PRV-PAGE` | Pagination | ubah `offset` (page × pageSize), `limit` | reset offset ke 0 saat filter/search/sort berubah |
| `EX-PRV-ROW-<id>` | Row select | — | key oleh `rowIDs[i]`, bukan indeks |
| `EX-PRV-CELL-<id>-<col>` | Cell focus | — | detail sel dari `cells[i][j]` |
| `EX-PRV-CLEAR` | Clear view | query default | offset 0; sort nil; filter/search nil |

### 4.1 Query builder

```swift
var query = PreviewQuery()
query.projection = visibleColumns.isEmpty ? nil : PreviewProjection(visibleColumns)
query.filters = filters
query.search = searchText.isEmpty ? nil : PreviewSearch(query: searchText, columnNames: searchScope)
query.sort = previewSort                       // nil = source order
query.offset = page * pageSize
query.limit = pageSize

let page = try await engine.preview(handle: handle, query: query)
```

- `limit` di-clamp engine ke `maxPreviewRows` (default 500). UI menampilkan `page.limit` dari hasil, bukan asumsinya.
- `page.totalRows` = jumlah setelah filter/search, sebelum pagination. Tampilkan sebagai “Rows x–y of totalRows”.
- Urutan evaluasi engine: **filter → search → sort → offset/limit**. Sort stabil; frame dan row order sumber
  tidak berubah (Spek §3.5).
- `rowIDs` adalah identitas baris stabil; jangan memakai `offset + i` untuk seleksi.
- Saat filter/search/sort berubah, offset **wajib** kembali ke 0; jika tidak, pengguna mendarat di halaman kosong.
- Batalkan request lama (`previewTask?.cancel()`) dan buang hasil yang datang setelah query berubah
  (request token).

### 4.2 Rendering sel — null / empty / invalid

Gunakan `PreviewPage.cells`, **bukan** `rows`/`displayString`, untuk tiga status ini:

```swift
switch page.cells[i][j] {
case .value(let text):
    Text(text)                                  // angka: monospacedDigit
case .emptyString:
    EmptyStringCell()                           // tampil: ""
case .null:
    NullCell()                                  // tampil: "NULL" + circle.slash
case let .invalid(original):
    InvalidCell(original: original)             // tampil: "⚠ " + (original.isEmpty ? "<invalid>" : original)
}
```

- `invalid(original: "")` harus tetap berbeda dari null/empty; tampilkan `<invalid>` (engine `displayString`
  melakukan ini, tetapi view wajib memakai case, bukan string kosong).
- Jangan pernah merender `.null` sebagai string kosong; itu inti gate M-02/N-14.
- Detail sel menampilkan `original` + tipe kolom + policy konversi; long value di-wrap/di-scroll di detail,
  bukan memperbesar row height grid.

### 4.3 Selection & keyboard

- Selection state: `Set<Int>` berisi rowID. Gunakan `aria-selected`/`.accessibilityAddTraits(.isSelected)` untuk baris; `aria-current` hanya untuk item aktif (source).
- Fokus sel: `(rowID, columnName)`; arrow keys memindahkan fokus; `Space` memilih baris; `Home/End` halaman.
- Kolom `#` menampilkan rowID + 1 untuk keterbacaan, tetapi **tooltip**: “Stable row ID, not the physical CSV line”.
- Grid tidak melakukan edit in-place (bukan bagian P2).

---

## 5. Aksi profile

| ID | Kontrol | Engine call | Catatan |
|---|---|---|---|
| `EX-PRF-MODE-QUICK` | Quick | `await engine.profileResult(handle:request: ProfileRequest(mode:.quick, configuration: config))` | biasanya dari cache (`fromCache`) |
| `EX-PRF-MODE-FULL` | Full | `await engine.profileResult(handle:request: ProfileRequest(mode:.full, configuration: config))` | progress + cancel |
| `EX-PRF-RUN` | Run full profile… | sama seperti di atas; simpan `profileTask` | UI menampilkan progress |
| `EX-PRF-CANCEL` | Cancel | `profileTask?.cancel()` | tidak ada API cancel khusus; cancellation Task |
| `EX-PRF-COL-<name>` | Pilih kolom | — | sinkron dengan header grid |
| `EX-PRF-REFRESH` | Refresh | panggil ulang mode aktif | cache mungkin `fromCache` |

```swift
profileTask = Task { [weak self] in
    guard let self else { return }
    do {
        let result = try await engine.profileResult(
            handle: handle,
            request: ProfileRequest(mode: .full, configuration: profileConfig),
            progress: { progress in
                Task { @MainActor in self.profileProgress = progress }
            }
        )
        await MainActor.run { self.profileState = .full(result) }
    } catch is CancellationError {
        await MainActor.run { self.profileState = .cancelled(previousQuick) }
    } catch {
        await MainActor.run { self.profileState = .failed(error) }
    }
}
```

Aturan label:
- `basis.isSampled == true` → header `sampled`, setiap `ProfileStatistic.isExact == false` → `~`.
- `statLabel` (`ProfileLabel`) dipakai untuk missing/distinct/top; `ProfileStatistic` membawa basis min/max.
- Jangan menyimpulkan `exact` dari `ProfileMode.full` saja; gunakan `isSampled`/`isExact`.
- Row count dataset dari `DatasetRuntimeMetadata.result.rowCount` (exact setelah full import) — jangan mengambil
  dari sample.
- `fromCache` ditampilkan sebagai teks sekunder (“cached · generation N”), bukan status sukses.
- Count sample tidak boleh melebihi 10.000: `missingCount`/`distinctCount` adalah count pada sample
  (contoh 500 dan 3.412), bukan populasi. `topDistribution` hanya dirender bila tidak `nil`; numeric dengan
  distinct > 20 (mis. `total`) tidak punya top values.
- Cancel: kembalikan hasil quick sebelumnya; jangan menyimpan hasil parsial (engine tidak mengembalikannya).

---

## 6. Diagnostics

| ID | Kontrol | Sumber | Catatan |
|---|---|---|---|
| `EX-DIA-TAB` | Tab Diagnostics | `await engine.runtimeMetadata(for:)` | `diagnostics` |
| `EX-DIA-ITEM-<n>` | Item | `RuntimeDiagnostic(severity, code, message, column)` | code = rule ID; tidak ada evidence/suggested action |
| `EX-DIA-REPORT` | Import report | `ImportResult.report` | counts + `issuesTruncated` |

`RuntimeDiagnostic` hanya menyediakan `severity`, `code`, `message`, `column?`. **Jangan** merender
“Suggested action”, “Evidence”, “Basis”, atau `missingValueRate` sebagai data engine; itu **[needs contract]**
(Spek §7.1/§7.2). Null-rate adalah statistik profile dan harus membawa label `sampled 10,000 / 248,310`.

**Agregasi badge (kontrak UI):** badge tab = jumlah **kode** diagnostic (`Set(diagnostics.map(\.code)).count`),
bukan jumlah item. `metadata.diagnostics` dibatasi engine ke 100 item; `ImportReport.issues` dibatasi 1.000
dengan `issuesTruncated`. Panel menampilkan ringkasan per kode + “first 100 retained” dan tidak mengklaim
daftar lengkap.

---

## 7. Aksi export

| ID | Kontrol | Engine call | Catatan |
|---|---|---|---|
| `EX-EXP-READ-CONFIG` | saat sheet dibuka | `await engine.importConfig(for: handle)` | untuk preselect delimiter/encoding/date/decimal/null/quote |
| `EX-EXP-DEST` | Choose destination | `NSSavePanel` | default nama baru (`<source>_clean.csv`) |
| `EX-EXP-DELIM` | Delimiter | `CSVExportSettings.delimiter` | `nil` = inherit; UI mengirim nilai eksplisit |
| `EX-EXP-ENCODING` | Encoding | `.encoding` | opsional; `nil` mewarisi config (N-22 fixed) |
| `EX-EXP-QUOTE` | Quote character | `.quoteCharacter` | opsional; `nil` mewarisi config; nilai efektif `"` untuk dataset ini (N-22 fixed) |
| `EX-EXP-HEADER` | Header | `.includeHeader` | — |
| `EX-EXP-NULL` | Null representation | `.nullRepresentation` | `""` = automatic; non-empty harus salah satu `missingValueTokens` |
| `EX-EXP-DATE` | Date formats | `.dateFormats`, `.localeIdentifier` | kosong = inherit |
| `EX-EXP-DECIMAL` | Decimal/thousands | `.decimalSeparator`, `.thousandsSeparator` | `nil` = inherit; validasi differ |
| `EX-EXP-VALIDATE` | sebelum tulis | validasi lokal + engine | delimiter 1 char; decimal ≠ thousands ≠ delimiter |
| `EX-EXP-PRIMARY` | Export CSV | `await engine.exportCSV(handle:to:settings:)` | `.failIfExists` default |
| `EX-EXP-OVERWRITE-CONFIRM` | Replace confirmation | `await engine.exportCSV(..., overwritePolicy: .overwrite)` setelah konfirmasi | hanya setelah `exportDestinationExists` |
| `EX-EXP-CANCEL` | Cancel | — | tidak menulis; settings dipertahankan |
| `EX-EXP-SHOW` | Show in Finder | — | dari `artifact.destination` |

```swift
var settings = CSVExportSettings(
    delimiter: config.delimiter,            // explicit inherit
    includeHeader: true,
    encoding: nil,                          // warisi config; override bila user memilih
    quoteCharacter: nil,                    // warisi config; override bila user memilih
    nullRepresentation: "",                 // automatic
    overwritePolicy: .failIfExists,
    dateFormats: config.dateFormats,
    localeIdentifier: config.localeIdentifier,
    decimalSeparator: config.decimalSeparator,
    thousandsSeparator: config.thousandsSeparator
)
do {
    let artifact = try await engine.exportCSV(handle: handle, to: url, settings: settings)
    exportState = .done(artifact)
} catch EngineError.exportDestinationExists {
    exportState = .awaitingOverwrite(settings)   // show step; do not retry automatically
} catch EngineError.exportWouldOverwriteSource {
    exportState = .blockedSource
}
```

Aturan:
- **Estimasi** baris/kolom dari `runtimeMetadata.result` (exact untuk resident). Tidak ada estimasi byte
  sebelum tulis; `ExportArtifact.byteCount` baru ada setelah artifact.
- **Unresolved warnings** dari `diagnostics`; export tidak diblokir engine. P2 engine tidak pernah menghasilkan
  `severity: .error`; D6 “Export anyway” adalah **conditional/future** dan hanya dirender sebagai mock berlabel
  contractual (lihat `wireframes.html` W7e). Jangan mengklaim state `.error` nyata.
- **Source protection**: engine membandingkan canonical URL. UI menyimpan URL source untuk precheck; bila UI
  tidak punya URL (mis. project reopen tanpa source record), jangan menampilkan klaim “blocked” lebih awal —
  tangani error setelah panggilan.
- **Quote**: `CSVExportSettings.quoteCharacter` opsional dan mewarisi config import (N-22 fixed). Tampilkan
  nilai efektif dataset; jangan menulis “fixed” atau `"` bila dataset memakai quote `'`. Override eksplisit
  hanya jika UI menyediakannya.
- **Overwrite**: dua langkah; jangan pernah mengirim `.overwrite` sebelum konfirmasi eksplisit. Jangan
  menawarkan overwrite untuk path source.
- **Cancel saat menulis**: engine menulis atomik; Task cancellation belum tentu menghentikan write. Sheet
  tidak menawarkan Cancel selama write (state indeterminate) sampai kontrak cancel tersedia. **[needs contract]**

---

## 8. Dataset lifecycle — pin / evict / reload

| ID | Kontrol | Engine call | Aturan |
|---|---|---|---|
| `EX-SRC-ROW-<id>` | pilih dataset | `await engine.runtimeMetadata(for:)` | pin dataset baru sebelum menampilkan |
| `EX-SRC-PIN` | Pin/Unpin | `await engine.pin(handle:)` / `await engine.unpin(handle:)` | pin = “currently in use”; `Unpin` disabled bila handle == activeHandle, alasan “switch first” |
| `EX-SRC-EVICT` | Evict | `evict(handle:)` | disabled bila `isPinned` atau tidak punya source; error `datasetPinned`/`datasetNotRecomputable` |
| `EX-DS-RELOAD` | Reload | `await engine.reload(handle:)` | state `.reloading`; error source changed/missing |
| `EX-DS-REIMPORT` | Re-import… | buka import sheet dengan `importConfig(for:)` | membuat handle baru; bukan relink |
| `EX-DS-REMOVE` | Remove | `await engine.removeDataset(handle:)` | unpin dulu; hapus metadata |
| `EX-DS-BANNER` | banner | `DatasetRuntimeMetadata.isResident/status` | `.stale` + `isResident == false` = evicted |

```swift
// switching datasets: pin new first, then unpin old
let metadata = try await engine.runtimeMetadata(for: newHandle)
try await engine.pin(handle: newHandle)
if let old = activeHandle, old != newHandle { await engine.unpin(handle: old) }
activeHandle = newHandle
datasetPhase = metadata.isResident
    ? .resident(handle: newHandle, metadata: metadata)
    : .evicted(metadata: metadata)
```

Aturan:
1. Dataset yang sedang ditampilkan **wajib** pinned. Aksi `Unpin` disabled selama `isActive`; hanya dataset
   non-aktif yang boleh di-unpin, setelah dataset baru berhasil ditampilkan. Jangan pin saat evicted (tidak
   ada frame); pin setelah reload.
2. `evict` hanya aksi eksplisit; tidak ada eviction dari UI. Auto-eviction dilakukan engine saat import.
3. Setelah evict: `datasetPhase = .evicted(metadata)`; buang `PreviewPage`/`ProfileResult` dari UI (jangan
   menampilkan data lama sebagai resident).
4. Reload sukses → `metadata` baru; generation sama; pin lagi; muat ulang preview page & quick profile.
5. Reload gagal:
   - `sourceMissingOnReload(path)` → `.sourceMissing(metadata)`; aksi Re-import.
   - `sourceChangedOnReload(path)` → `.sourceChanged(metadata)`; aksi Re-import.
   - Jangan menawarkan “Reload” berulang tanpa menjelaskan penyebab.
6. **Relink** (mengganti URL untuk handle yang sama) tidak ada di engine; jangan render tombol “Locate…”.
   `Persistence.ProjectStore.checkSources/relink` adalah lapisan project (P3), bukan API `DataEngine` P2.
7. `await engine.memoryStatus()` untuk footer; `isOverBudget` adalah estimasi. Jangan menawarkan “raise budget” karena
   `memoryBudgetBytes` hanya di-set saat init.

---

## 9. Accessibility identifiers & label

| ID | Role SwiftUI | Label / value |
|---|---|---|
| `EX-ROOT` | `.contain` | “Explore, orders.csv, 248,310 rows, 12 columns” |
| `EX-SRC-LIST` | `.list` | “Data sources, 3 items” |
| `EX-SRC-ROW-<id>` | `.button` | “orders.csv, 248,310 rows, 12 columns, pinned” |
| `EX-PRV-GRID` | `.table`/custom grid | “Preview grid, rows 1 to 100 of 248,310” |
| `EX-PRV-CELL-<id>-<col>` | `.cell` | “Row 4, total, 210.75, decimal”; null/empty/invalid sesuai §4.2 |
| `EX-PRV-ROW-<id>` | `.row` | “Row 4, selected” + `.isSelected` |
| `EX-PRV-SORT` | `.button` | “Sort by total, descending, preview only” |
| `EX-PRV-COLUMNS` | `.button` | “Columns, 8 of 12 selected; 5 fully visible” |
| `EX-PRV-PAGE` | `.adjustable` | “Page 1 of 2,484” |
| `EX-PRF-BASIS` | `.staticText` | “Quick profile, sampled, 10,000 of 248,310 rows” |
| `EX-PRF-PROGRESS` | `.progressIndicator` | value “4 of 12 columns, 33 percent” |
| `EX-PRF-CANCEL` | `.button` | “Cancel full profile” |
| `EX-DIA-ITEM-<n>` | `.staticText` | “Warning, malformedRow, 596 rows skipped, basis import report” |
| `EX-EXP-PRIMARY` | `.button` | “Export CSV, 248,310 rows, 12 columns” |
| `EX-EXP-REPLACE` | `.button` | “Replace file, destructive” |
| `EX-DS-RELOAD` | `.button` | “Reload orders.csv from source” |
| `EX-DS-BANNER` | `.status` | banner title + detail |

Fokus:
- Sheet: fokus awal ke file picker (import) / destination (export); `Esc` menutup; `⌘↩` aksi primer.
- Error blocking: pindahkan fokus ke ringkasan error (`EX-IMP-ERROR`), lalu ke field terkait.
- Setelah sheet sukses: fokus ke grid (`EX-PRV-GRID`), bukan toolbar.
- Overwrite confirmation: fokus awal di **Cancel**, bukan Replace.
- Announcement (`AccessibilityNotification.Announcement`) untuk: import selesai dengan N skipped, full profile
  selesai/cancel, evicted, source changed/missing, export sukses/gagal.

---

## 10. Error mapping

| Error | State | Copy / hook |
|---|---|---|
| `ImportError.fileNotFound` | import file | “File not found at …” → `EX-IMP-FILE-ERROR` |
| `ImportError.fileNotReadable` | import file | “File can’t be read. Check permissions.” |
| `ImportError.emptyFile` | import empty | “This file is empty.” |
| `ImportError.unsupportedEncoding` | encoding field | “This file can’t be decoded as <encoding>.” |
| `ImportError.invalidConfiguration(msg)` | field terkait | tampilkan `msg`; fokus field |
| `ImportError.malformedRow(line,expected,actual)` | import fail | “Import stopped at line N: expected X columns, found Y.” |
| `ImportError.unterminatedQuote(line)` | import fail | “Unterminated quote at line N.” |
| `ImportError.conversionRejected(column,failed,examples)` | conversion | “N values in <column> could not be converted.” |
| `ImportError.noValidRows(skipped,quarantined)` | import empty | “No usable rows: N skipped, M quarantined.” |
| `EngineError.datasetNotFound` | dataset | “Dataset is no longer available.” → reset empty |
| `EngineError.datasetEvicted` | dataset | evicted banner → Reload |
| `EngineError.datasetPinned` | evict menu | disabled + “Pinned — unpin first” |
| `EngineError.datasetNotRecomputable` | evict menu | disabled + “No source file” |
| `EngineError.exportDestinationExists(path)` | export | overwrite confirmation (path) |
| `EngineError.exportWouldOverwriteSource(path)` | export | source protection banner; Export disabled |
| `EngineError.sourceChangedOnReload(path)` | dataset | source changed banner; Re-import |
| `EngineError.sourceMissingOnReload(path)` | dataset | source missing banner; Re-import |
| `EngineError.invalidOperation(msg)` | export/import | inline field error + `msg` |
| `CancellationError` | profile/reload/preview | cancel state; restore previous result |
| IO error (Cocoa) | export | “Could not write file: …” + Retry |

---

## 11. Stale-result & cancellation

| Operasi | Cancel | Stale guard |
|---|---|---|
| Preview query | `previewTask.cancel()` | request token + `activeHandle` + query hash; hasil lama dibuang |
| Import preview | `Task.cancel()` + `removeDataset(draft)` | jangan pasang handle bila task sudah dibatalkan; kalau import selesai telat, hapus handle |
| Full profile | `profileTask.cancel()` | generation + mode + handle; hasil untuk generation lama dibuang |
| Reload | `Task.cancel()` | handle + generation; metadata lama dipertahankan sampai sukses |
| Export | **tidak ditawarkan** selama write | cek artifact/handle; jangan tampilkan sukses tanpa `ExportArtifact` |

Catatan: `importCSV` dan `exportCSV` adalah operasi actor yang menjalankan I/O; cancellation Swift belum tentu
menghentikan I/O di tengah jalan. UI harus:
- menonaktifkan kontrol yang dapat memicu operasi kedua pada handle yang sama;
- membuang hasil telat, bukan menganggapnya sukses;
- untuk export, menunggu artifact dan tidak menampilkan progress yang dapat dibatalkan sampai kontrak cancel ada
  **[needs contract]**.

---

## 12. UI test / evidence hooks

| Test | ID yang di-assert |
|---|---|
| Import preview partial | `EX-IMP-REPORT` menampilkan `89,214` read, `5,000` loaded, `12` skipped, `0` quarantined, `84,202` not loaded; invariant 5,000+12+0+84,202=89,214; chip `partial` |
| Null/empty/invalid distinct | `EX-PRV-CELL-2-discount` label null; `...-4-discount` empty; `...-3-items` invalid |
| Sort preview-only | `EX-PRV-SORT` label “preview only”; source order kembali setelah Clear |
| Quick sampled | `EX-PRF-BASIS` label “sampled 10,000 / 248,310”; tidak ada `exact` |
| Full exact | `EX-PRF-BASIS` label “exact 248,310 / 248,310”; progress selesai |
| Cancel full | `EX-PRF-CANCEL` → state cancelled; basis kembali quick |
| Export source protection | destination source → `EX-EXP-PRIMARY` disabled; banner |
| Overwrite | destination exists → `EX-EXP-REPLACE` step; fokus awal Cancel |
| Evicted | `EX-DS-BANNER` + `EX-DS-RELOAD`; tidak ada baris data |
| Source changed/missing | copy berbeda; aksi Re-import, bukan Reload |
| Keyboard | Tab mencapai semua ID; `Esc` menutup sheet; `⌘↩` primer |

Screenshot evidence (untuk card `[UI]`): light+dark pada 1280×820 dan 1100×700; state di atas; keyboard focus
ring terlihat.

---

## 13. Yang belum boleh di-wire (needs contract)

| Fitur | Alasan | Rujukan |
|---|---|---|
| Histogram / bin distribution | `ColumnProfile` hanya `topDistribution`; tidak ada bins | M-09 deferral |
| Type confidence | inference tidak mengembalikan confidence/evidence | §4.3 required fields, M-09 |
| Quality rules (numeric-looking strings, high null rate, dup keys) | `RuntimeDiagnostic` hanya dari import/conversion | §7.1, DEC-BRIEF-11 |
| Suggested action / evidence / basis per diagnostic | field tidak ada | §7.1/§7.2 |
| Export byte estimate / preflight | `ExportArtifact` post-write | M-10 |
| Relink source | engine hanya `reload`; tidak ada update URL | §4.1 / P3 |
| Cancel export / progress | tidak ada progress/cancel API | [needs contract] |
| Raise memory budget | `memoryBudgetBytes` hanya init | [needs contract] |
| Project-level config persistence | `CSVImportConfig` belum disatukan dengan `Persistence.ImportConfiguration` | M-07 |
| Post-import type change | gunakan re-import; `schemaOverride` ada tetapi bukan alur Explore P2 | keputusan owner |
