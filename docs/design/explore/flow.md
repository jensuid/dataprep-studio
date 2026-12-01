# Explore — Flow Map (P2)

> **Status: REVISION 2 — r2 PASS-WITH-CAVEATS; FROZEN pending sign-off.** Basis: Spek §1.4, §3.1–§3.5, §4.2, §4.3, §4.8, §7.1; kontrak
> engine P2 (`DataEngine`, 204/204, tag `p2-engine-gate`). Semua state di bawah harus dapat dipetakan ke
> API/tipe yang ada; yang belum ada ditandai **[needs contract]** dan tidak divisualkan sebagai fitur jadi.

---

## 1. Problem frame

Pengguna P2 baru saja menerima file CSV dari sistem lain. Mereka perlu menjawab tiga pertanyaan berurutan
sebelum membangun workflow:

1. **"Apa isi file ini?"** — jumlah baris/kolom, tipe hasil inferensi, nilai hilang, rentang nilai.
2. **"Apakah saya bisa mempercayai angka ini?"** — apakah profil dihitung dari seluruh file atau sample;
   apakah import tadi memotong baris; apakah ada baris malformed yang dibuang.
3. **"Apakah output saya aman dikirim?"** — apakah export mempertahankan null/empty/date/decimal, dan
   apakah saya tidak menimpa source atau file lain tanpa sadar.

Tiga mode kegagalan yang paling mahal dan harus dicegah oleh desain:

| Mode kegagalan | Akar | Konsekuensi |
|---|---|---|
| **Sample dianggap populasi** | Quick profile + preview import tidak selalu dilabeli | Keputusan cleaning berdasarkan 4% data; export tampak "lengkap" padahal partial |
| **Null / empty / invalid dianggap sama** | Grid hanya menampilkan string kosong | Filter `isNull` vs `isEmpty` salah; konversi tipe menghapus nilai yang seharusnya dipertahankan |
| **Export mengubah makna** | Null representation, delimiter/encoding/quote, date/decimal format | File tidak round-trip; source tertimpa; re-import menghasilkan schema berbeda |

Problem frame ini yang mengurutkan hierarki layar: **data dulu, statistik sebagai konteks, export sebagai
konsekuensi** — bukan dashboard statistik di depan.

## 2. Jobs to be done

| ID | Job | Kapan muncul | Bukti sukses di UI |
|---|---|---|---|
| JTBD-1 | "Saat saya mendapat CSV baru, saya ingin melihat bentuk dan tipe datanya dalam hitungan detik, supaya saya tahu apakah file ini layak dipakai." | Setelah Add Data | Quick profile tampil < 2 dtk untuk file 10k baris; jumlah baris/kolom + tipe terlihat tanpa membuka dialog |
| JTBD-2 | "Saat saya mencurigai satu kolom, saya ingin memastikan sebuah sel itu null, string kosong, atau nilai yang gagal dikonversi, supaya aturan cleaning saya tidak salah." | Preview + Profile | Tiga status sel berbeda secara visual **dan** teks; filter `isNull`/`isEmpty` tersedia; detail sel menampilkan original value |
| JTBD-3 | "Saat file besar, saya ingin tahu sebelum menunggu apakah file ini akan muat, supaya saya tidak memblokir mesin dan kehilangan pekerjaan." | Sebelum import full | Preflight menampilkan estimasi + rekomendasi; pilihan "Preview first" adalah default aman |
| JTBD-4 | "Saat saya perlu angka yang dapat dipercaya, saya ingin menjalankan full profile dan melihat basisnya, supaya saya bisa membedakan `exact` dari `sampled`." | Sebelum export | Full profile punya progress + cancel; setiap statistik membawa label basis; sample tidak pernah tampil sebagai exact |
| JTBD-5 | "Saat saya mengekspor, saya ingin file tujuan tidak menimpa source atau file lain tanpa konfirmasi, supaya kesalahan tidak merusak data asli." | Export | Source path diblokir dengan penjelasan; destination exists → langkah konfirmasi eksplisit; artifact sukses menampilkan path/baris/kolom/byte |
| JTBD-6 | "Saat dataset hilang dari memori karena import lain, saya ingin memulihkannya tanpa mengulang seluruh konfigurasi, supaya konteks kerja saya tidak hilang." | Kembali ke dataset lama | Banner `evicted` + tombol Reload; metadata (baris/kolom/config) tetap terlihat; source berubah/hilang dibedakan |

**Bukan job P2:** membangun transformasi, join, dedupe, aggregate, chart interaktif, atau kolaborasi.
Itu P3+ dan tidak boleh muncul sebagai affordance palsu di Explore.

## 3. IA dan peta layar

Explore adalah **mode** dari workspace 4-region FROZEN, bukan jendela baru:

```
┌─────────────────────────────────────────────────────────────────────────────┐
│ Toolbar  project · save · [Add Data] · [Export] · theme                     │
├───────────────┬─────────────────────────────────────────────┬───────────────┤
│ Sidebar 240   │ Central workspace                           │ Inspector 320 │
│ Data Sources  │ Preview grid (bounded page)                 │ Profile       │
│  · orders.csv │  status bar: rows × cols, basis, pin       │ Diagnostics   │
│  · customers  │  toolbar: search/filter/sort/columns/page   │               │
├───────────────┴─────────────────────────────────────────────┴───────────────┤
│ Status bar: memory · pinned · preview-only indicator · source fingerprint  │
└─────────────────────────────────────────────────────────────────────────────┘

Overlay: Import sheet (920×668)        Overlay: Export sheet (720×660)
         Preflight panel (inline)               Overwrite confirmation (sheet step)
```

**Adaptasi sadar dari §3.1:** di P2 belum ada canvas, sehingga region tengah dipakai untuk preview dan
tab inspector menjadi **Profile / Diagnostics** (bukan Preview/Profile). Saat canvas hadir di P3, preview
kembali menjadi tab inspector untuk node terpilih; Explore tetap menjadi mode dataset-level. Keputusan ini
dicatat sebagai D1 di `review-checklist.md` — bukan deviasi senyap.

### Layar & entry/exit

| Layar | Masuk dari | Keluar ke |
|---|---|---|
| `S0` Workspace kosong (belum ada source) | Buka project baru | Import sheet (Add Data) |
| `S1` Import sheet | Add Data / "Re-import…" | Workspace dengan dataset (preview/full), atau tetap di sheet saat error |
| `S1a` Preflight (inline di sheet) | File dipilih & file besar | Preview import / full import / batal |
| `S2` Workspace + Preview grid | Import sukses, pilih source di sidebar | Profile, Diagnostics, Export, Import lagi |
| `S2a` Banner dataset lifecycle | Dataset evicted / source changed / missing / partial | Reload / Re-import / pilih source lain |
| `S3` Profile panel (inspector) | Tab Profile / pilih kolom / "Profile this column" | Preview (fokus sel), Export, Diagnostics |
| `S4` Diagnostics panel (inspector) | Tab Diagnostics / banner issues | Detail issue, filter baris terkait (bila ada), Export |
| `S5` Export sheet | Toolbar Export / menu dataset | Artifact sukses / tetap di sheet saat error |
| `S5a` Overwrite confirmation | Destination sudah ada | Export / batal |
| `S6` Export sukses (banner + detail) | Export selesai | Workspace (tetap), Reveal in Finder |

## 4. Golden path — import → preview → profile → export

```text
[Add Data]
    │
    ▼
(S1) Import CSV ── pilih file ──► sniff/preflight (ukuran, estimasi baris/kolom, budget)
    │                                   │
    │                                   ├─ file besar / tidak muat → (S1a) "Preview first" (default)
    │                                   └─ file kecil → langsung form
    ▼
  atur settings: delimiter · header · encoding · decimal/thousands · date/locale
                 null tokens · empty-string policy · malformed policy · type override
    │
    ├─ [Preview first 5,000 rows] ──► preview import (draft handle, isPartial=true)
    │        │                              │
    │        │                              ├─ malformed fail → error, tidak ada handle
    │        │                              ├─ skip/quarantine → report + banner
    │        │                              └─ sukses → sample grid + counts di sheet
    │        │
    │        └─ ubah setting → [Update preview] (bukan otomatis per keystroke)
    │
    ├─ [Cancel] ──► hapus draft handle, tidak ada perubahan state
    │
    ▼
[Load full file] ──► import full (previewRowLimit=nil) → handle final + quick profile
    │                        │
    │                        ├─ error → tetap di sheet, settings dipertahankan
    │                        └─ sukses → pin handle, tutup sheet
    ▼
(S2) Preview grid — baris 1..100 dari total; null/empty/invalid berbeda
    │   search / filter / sort (preview-only) / column visibility / page
    │   pilih kolom → fokus profile; pilih sel → detail + original value
    ▼
(S3) Profile — quick (sampled bila >100k baris) → [Run full profile]
    │   progress per kolom + [Cancel]; hasil full: basis exact
    │   Diagnostics: import issues + conversion failures yang tersedia
    ▼
(S5) Export CSV — destination · delimiter · encoding · header · null · date/decimal
    │   estimasi baris×kolom · warning unresolved issues · proteksi source
    │   destination exists → (S5a) konfirmasi Replace
    ▼
(S6) Artifact — path · rows · columns · bytes · "source unchanged"
```

### 4.1 Langkah dan kontrak engine

| # | Aksi UI | Engine call (kontrak aktual) | Data yang ditampilkan | Catatan kejujuran |
|---|---|---|---|---|
| 1 | Pilih file | `preflightImport(url:config:)` | `fileSizeBytes`, `estimatedRows`, `estimatedColumnCount`, `estimatedResidentBytes`, `fitsBudget`, `recommendation`, `note` | Label **estimate**, bukan jaminan; `recommendation` hanya advisory |
| 2 | Preview first | `importCSV(url:config:)` dengan `previewRowLimit = 5_000` (nilai UI, configurable) | `ImportResult`: `rowsImported`, `rowCount`, `schema`, `columnProfiles`, `profileBasis`, `previewPages`, `report` | `report.isPartial = true`, `rowsOmitted` dihitung; handle ini **draft**, dipin selama sheet terbuka |
| 3 | Ubah setting | validasi lokal (delimiter 1 char, decimal ≠ thousands ≠ delimiter, date format) | pesan error inline | Validasi engine tetap dipanggil; UI tidak mengklaim config valid sebelum `importCSV` sukses |
| 4 | Update preview | ulang langkah 2 (buang handle draft lama via `removeDataset`) | sama | Tidak ada auto-import per keystroke |
| 5 | Load full file | `importCSV(url:config:)` tanpa `previewRowLimit` | hasil final + quick profile | `previewRowLimit` draft tidak boleh terbawa; config final = settings efektif preview tanpa limit |
| 6 | Pin | `pin(handle:)` | `DatasetRuntimeMetadata.isPinned` | Wajib (DEC-BRIEF-9); unpin saat dataset tidak lagi aktif |
| 7 | Preview page | `preview(handle:query:)` | `PreviewPage` (`rowIDs`, `cells`, `totalRows`, `columns`) | `limit` di-clamp `maxPreviewRows` (default 500); `totalRows` setelah filter/search |
| 8 | Sort/filter/search | yang sama dengan `PreviewQuery(projection:filters:search:sort:offset:limit:)` | halaman baru | **Preview-only**: frame & urutan sumber tidak berubah; UI menandainya |
| 9 | Quick/full profile | `profileResult(handle:request:progress:)` | `ProfileResult` (`profiles`, `basis`, `fromCache`, `generation`) | `basis.isSampled`/`statLabel` menentukan label; sample tidak pernah exact |
| 10 | Cancel profile | batalkan `Task` yang membungkus `profileResult` | kembali ke hasil sebelumnya | `CancellationError`; engine tidak commit hasil parsial |
| 11 | Diagnostics | `runtimeMetadata(for:)` + `ImportResult.report` | `diagnostics` (severity, code, message, column), `report.conversions`, `report.issues` | Item yang tidak ada di kontrak ditandai needs contract |
| 12 | Export | `exportCSV(handle:to:settings:)` | `ExportArtifact` (`destination`, `rowCount`, `columnCount`, `byteCount`) | Estimasi sebelum tulis = `runtimeMetadata.result`; byte count hanya setelah tulis |
| 13 | Evict | `evict(handle:)` | `DatasetRuntimeMetadata.isResident=false` | Gagal bila pinned/non-recomputable (`datasetPinned`/`datasetNotRecomputable`) |
| 14 | Reload | `reload(handle:)` | metadata baru | Menolak bila source hilang/berubah (`sourceMissingOnReload`/`sourceChangedOnReload`) |
| 15 | Memory | `memoryStatus()` | `MemoryStatus` | `isOverBudget` memakai estimasi, bukan RSS |

## 5. Cabang non-golden

### 5.1 Error / empty / cancel

| Cabang | Trigger (kontrak) | Yang terlihat | Recovery |
|---|---|---|---|
| `E-IMP-EMPTY` | `ImportError.emptyFile` | Sheet tetap; empty state "This file is empty." + file info | Pilih file lain |
| `E-IMP-ENC` | `ImportError.unsupportedEncoding` | Inline pada field Encoding + contoh byte? (tidak ada API preview byte) | Ganti encoding |
| `E-IMP-CFG` | `ImportError.invalidConfiguration` | Inline pada grup terkait; fokus ke field | Perbaiki |
| `E-IMP-MALF-FAIL` | `ImportError.malformedRow(line:expected:actual:)` | Banner error: "Import stopped at line 4,201: expected 12 columns, found 13." + tombol "Change policy to Skip/Quarantine" | Ubah policy atau perbaiki file |
| `E-IMP-MALF-SKIP` | `MalformedRowPolicy.skip` | Warning banner: `12 rows skipped` + link report | Review report; optionally switch to quarantine |
| `E-IMP-MALF-QUAR` | `.quarantine` | Warning banner: `12 rows quarantined`; report menyimpan `rawLine` | Inspect raw text; export tidak otomatis |
| `E-IMP-NOVALID` | `ImportError.noValidRows(skipped:quarantined:)` | Empty state error: "No usable rows. 12 skipped, 3 quarantined." | Ubah policy/settings |
| `E-IMP-CONV` | `ImportError.conversionRejected(column:failed:examples:)` atau `ColumnConversionReport.failed > 0` | Per-column error/warning; contoh nilai; kebijakan `.convertToNull`/`.keepOriginal`/`.rejectOperation` terlihat | Ganti tipe/policy |
| `E-IMP-CANCEL` | Task dibatalkan | Draft handle dihapus; sheet utuh; tidak ada dataset baru | Ulangi |
| `E-PRV-EMPTY` | `PreviewPage.totalRows == 0` setelah filter/search | Empty grid: "No rows match this view." + ringkasan filter; dataset tetap penuh | Clear filters / clear search |
| `E-PRV-EVICTED` | `EngineError.datasetEvicted` | Banner evicted + Reload; grid diganti metadata-only | Reload |
| `E-PRF-CANCEL` | `CancellationError` | Progress berhenti; chip "Cancelled" pada panel; kembali ke quick/cached | Run full lagi |
| `E-EXP-EXISTS` | `EngineError.exportDestinationExists` | Step konfirmasi Replace | Replace / pilih nama lain |
| `E-EXP-SOURCE` | `EngineError.exportWouldOverwriteSource` | Field destination error merah + Export disabled | Pilih path lain |
| `E-EXP-CFG` | `EngineError.invalidOperation(...)` | Inline pada separator/null; fokus field | Perbaiki |
| `E-EXP-WRITE` | IO error (bukan tipe engine; localized) | Banner "Export failed: …" + path; tidak ada artifact | Coba path lain |
| `E-REL-MISSING` | `EngineError.sourceMissingOnReload(path)` | Dialog/banner: "Source file is missing at …" | Re-import (relink belum ada) |
| `E-REL-CHANGED` | `EngineError.sourceChangedOnReload(path)` | Banner: "Source file changed since import. Reload blocked." | Re-import (config terekam) |
| `E-PIN-EVICT` | `EngineError.datasetPinned` | Menu Evict disabled + tooltip "Pinned — unpin first" | Unpin hanya untuk dataset non-aktif |
| `E-EVICT-NOTRECOMP` | `EngineError.datasetNotRecomputable` | Menu Evict disabled + tooltip "No source file" | — |

### 5.2 Partial states (bukan error)

| State | Sumber | Visual | Aksi |
|---|---|---|---|
| **Preview import partial** | `ImportReport.isPartial == true`, `rowsOmitted > 0` | Banner netral-warning di grid: "Rows read 89,214 · loaded 5,000 · skipped 12 · not loaded 84,202 (preview limit)." Invariant 5,000 + 12 + 0 + 84,202 = 89,214. | "Load full file" (import ulang dengan config sama) |
| **Sampled quick profile** | `ProfileBasis.isSampled == true`, `rowsScanned < rowsTotal` | Chip `sampled 10,000 / 248,310` pada header profile + setiap statistik dengan `statLabel`/`ProfileStatistic.sampledValue` | "Run full profile" |
| **Cache hit** | `ProfileResult.fromCache == true` | Teks kecil "cached · generation 3" (bukan state sukses) | Tidak ada CTA; cache invalid saat generation berubah |
| **Skipped/quarantined** | `report.rowsSkipped`/`rowsQuarantined` | Warning banner + angka; tidak pernah silent | Buka report |
| **Unresolved diagnostics** | `DatasetRuntimeMetadata.diagnostics` non-empty | Badge di tab Diagnostics + warning di Export | Review |

### 5.3 Empty (belum ada data)

| Layar | Copy | Aksi utama |
|---|---|---|
| Workspace kosong | "No data sources yet." / "Import a CSV or TSV file to explore its schema, preview rows, and profile columns." | **Import CSV…** |
| Sidebar kosong | "Data sources will appear here." | Import CSV… |
| Profile kosong (0 kolom) | "No columns to profile." | Preview / Import |
| Diagnostics kosong | "No issues found in this import." | — |

## 6. Dataset lifecycle (pin / evict / reload)

```text
import sukses
   │
   ├─ pin (wajib selama dataset aktif di Explore)
   │
   ├─ dataset lain diimpor & budget terlampaui
   │        │
   │        ├─ dataset aktif (pinned) ── tetap resident
   │        └─ dataset lain ── evict otomatis ke tombstone (metadata tetap)
   │
   ├─ user memilih Evict (hanya jika tidak pinned & punya source)
   │        └─ tombstone: schema, column order, row count, import config, runtime snapshot
   │
   └─ Reload
            ├─ source hilang → sourceMissingOnReload → "Re-import" (relink: needs contract)
            ├─ source berubah (size/mtime) → sourceChangedOnReload → "Re-import"
            └─ sukses → metadata baru (generation sama; transform replay)
```

**Aturan UI yang mengikat wiring:**
1. Dataset yang sedang ditampilkan **selalu** di-pin (DEC-BRIEF-9). Pindah dataset → pin dataset baru
   *dulu*, baru unpin yang lama. Aksi `Unpin` **disabled** selama dataset tersebut aktif; hanya dataset
   lama/non-aktif yang boleh di-unpin.
2. `evict` tidak pernah otomatis dari UI; hanya aksi eksplisit di menu dataset, dan tombolnya disabled
   bila `isPinned` atau `sourceDisplayName == nil`.
3. Saat evicted, grid/profile/export diganti state metadata-only; **jangan** menampilkan data lama dari cache
   UI sebagai jika masih resident.
4. Reload harus memakai `Task` + progress indeterminate + cancel; error source tidak boleh menawarkan
   "Reload" berulang tanpa menjelaskan penyebab.
5. **Relink** (memilih file pengganti untuk handle yang sama) belum ada di engine → hanya "Re-import…"
   yang membuat handle baru; relink ditandai **[needs contract]**.

## 7. Keputusan alur yang masih terbuka

| # | Pertanyaan | Rekomendasi | Pemilik |
|---|---|---|---|
| F1 | Apakah import sheet boleh melakukan **preview import** (membuat handle draft) sebelum "Load full file"? | Ya — satu-satunya cara jujur menampilkan §4.2 "preview sample" dengan kontrak saat ini; draft di-pin & dibuang saat batal/tutup | Owner (D5) |
| F2 | Setelah preview import, apakah "Load full file" memakai handle baru atau memperbesar handle yang sama? | Handle baru (engine tidak punya "expand"); UI menghapus draft setelah sukses | Owner (D5) |
| F3 | Apakah sort/filter/search di preview boleh memicu query ulang per keystroke? | Debounce 200–300 ms, bukan auto per karakter tanpa debounce; tetap preview-only | Desain (dapat diputuskan implementasi) |
| F4 | Apakah Export diblokir saat ada diagnostic `error`? | **Conditional**: P2 engine hanya menghasilkan `.warning` (tidak ada sumber `.error`); D6 hanya berlaku bila kontrak masa depan menambah `.error`. Mock “Export anyway” diberi label contractual. | Owner (D6, decided; mock conditional) |
| F5 | Apakah "Re-import" tersedia untuk source berubah/hilang? | Ya, membuka import sheet dengan config terekam; **bukan** relink | Owner (D7) |
| F6 | Kapan full profile dijalankan otomatis? | Tidak otomatis; quick profile otomatis setelah import, full on demand (Spek §4.3) | Sesuai Spek |

## 8. Kriteria sukses spike

- Semua state di §5 dan `state-inventory.md` dapat dipetakan ke satu tipe/error engine yang ada, atau
  ditandai **[needs contract]**.
- Tidak ada copy yang menjanjikan histogram, confidence, relink, export preview bytes, atau quality rule
  yang belum ada di engine.
- Golden path dapat diselesaikan keyboard-only; fokus terlihat; label VoiceOver tersedia untuk grid,
  progress, dan status (detail di `review-checklist.md` §5).
- Owner dapat memilih arah dan copy tanpa membaca kode engine.
