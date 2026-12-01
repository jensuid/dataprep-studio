# Explore — State Inventory (P2)

> **Status: REVISION 2 — r2 PASS-WITH-CAVEATS; FROZEN pending sign-off.** Setiap state di bawah dipetakan ke sinyal engine yang benar-benar ada.
> Yang belum ada ditandai **[needs contract]** dan tidak boleh dirender sebagai tombol/angka palsu.

---

## 1. Definisi state

| State | Definisi di Explore | Pembawa sinyal (engine) | Aturan tampilan |
|---|---|---|---|
| **empty** | Tidak ada data untuk ditampilkan: belum ada source, atau filter/search tidak cocok | Daftar source kosong, atau `PreviewPage.totalRows == 0` setelah filter | Copy + satu aksi utama; **bukan** dataset 0 baris — header-only = `emptyFile` |
| **loading** | Operasi sedang berjalan dan belum ada hasil baru | Task aktif; `ProfileProgress`; query preview | Pertahankan hasil lama bila ada; progress yang dapat dibatalkan untuk operasi mahal |
| **partial** | Hasil sah tetapi tidak lengkap | `ImportReport.isPartial`, `rowsOmitted > 0`; `ProfileBasis.isSampled`; `rowsScanned < rowsTotal` | Label eksplisit di tempat angka itu dipakai, bukan tooltip tersembunyi |
| **warning** | Ada kualitas/limitation yang perlu diketahui, tidak memblokir | `RuntimeDiagnostic.severity == .warning`; `rowsSkipped`; `rowsQuarantined`; `isOverBudget` | Banner/chiptext + angka; never color-only; dapat dibuka ulang |
| **error** | Operasi gagal; tidak ada hasil baru yang dapat dipercaya | `ImportError`, `EngineError`, IO error | Pesan spesifik + penyebab + recovery; fokus dipindah ke ringkasan error |
| **cancel** | Pengguna atau sistem menghentikan operasi | `CancellationError`; Task dibatalkan | Kembali ke state sebelumnya; tidak ada partial commit; jelaskan bahwa hasil lama dipertahankan |
| **success** | Operasi selesai dan hasilnya tersedia | `ImportResult`, `ProfileResult`, `ExportArtifact` | Tampilkan hasil + metadata yang dapat diverifikasi; tidak ada toast sukses sebelum artifact ada |

**`idle` tidak dipakai sebagai status dataset di Explore.** `NodeExecutionStatus.idle` adalah vocabulary node P3;
dataset yang belum pernah diimpor tidak ditampilkan sebagai `idle`, melainkan empty state. Ini juga menghindari
kombinasi kontras N-15 (idle chip di atas baris terpilih).

---

## 2. Peta state dataset (lintas layar)

```text
             ┌─────────────┐   import sukses    ┌──────────────┐
  no source  │  EMPTY      │ ─────────────────► │  RESIDENT    │
             │  S0         │                    │  pinned      │
             └─────────────┘                    └──────┬───────┘
                                                     │
                       explicit evict / budget ──────┤
                                                     ▼
                                              ┌──────────────┐
                                              │  EVICTED     │  status .stale
                                              │  metadata    │  isResident=false
                                              └──────┬───────┘
                                                     │ reload
                                      ┌──────────────┼──────────────┐
                                      ▼              ▼              ▼
                                 resident       sourceChanged   sourceMissing
                                 (pinned)       (blocked)       (blocked)
```

| State | `isResident` | `NodeExecutionStatus` | Aksi yang tersedia | Yang tidak boleh dilakukan |
|---|---|---|---|---|
| Empty (no dataset) | — | — | Import CSV… | Menampilkan tombol Export/Profile |
| Resident | `true` | `.succeeded` atau `.succeededWithWarnings` | Preview, Profile, Export, Pin/Unpin, Evict (jika tidak pinned) | Evict saat pinned |
| Evicted | `false` | `.stale` | Reload, Re-import, Remove metadata | Preview/Profile/Export dari cache lama |
| Source changed | `false` | `.stale` | Re-import…, Keep metadata | Reload berulang tanpa penjelasan |
| Source missing | `false` | `.stale` | Re-import…, Keep metadata | Menjanjikan “Locate…” (relink belum ada) |
| Over budget | `true` (sebagian) | bervariasi | Evict dataset…, Memory details | Menjanjikan “raise budget” tanpa setting |

---

## 3. State per layar

### S0 — Workspace kosong (belum ada source)

| State | Trigger | Yang terlihat | Aksi / exit | A11y |
|---|---|---|---|---|
| empty | Tidak ada source di project | Sidebar “Data sources will appear here.”; center: “No data sources yet.” + “Import a CSV or TSV file to explore its schema, preview rows, and profile columns.” | **Import CSV…** (primary); tidak ada tombol Export | Heading level 1 untuk judul; empty state dibacakan sekali, bukan live region |
| loading | Project sedang membuka source (P3+) | Skeleton sidebar 3 baris; center spinner + “Opening project…” | Cancel bila operasi > 1 dtk | Progress indeterminate punya label; tidak ada focus trap |
| warning | Project berisi source yang hilang saat reopen (**[needs contract]** untuk project lifecycle) | Banner “2 sources are missing” | Relink/Re-import (P3) | Banner `role="status"`, tidak mencuri fokus |
| error | Project gagal dibuka | Dialog error + path | Close / Try again | Fokus ke tombol Close |

### S1 — Import sheet

| State | Trigger | Yang terlihat | Aksi / exit | A11y |
|---|---|---|---|---|
| empty | Baru dibuka, belum pilih file | File field kosong; tombol “Choose file…” fokus; setting terisi default (delimiter `,`, header on, UTF-8); preview “No sample parsed yet” | Choose file / Cancel | Fokus awal di file picker; `Esc` menutup |
| loading | Sniff/preflight atau preview import berjalan | Spinner pada tombol aksi; form tetap dapat dibaca; tombol aksi disabled + label “Reading file…” | Cancel (batalkan Task) | `aria-busy` pada sheet; jangan hilangkan form |
| partial | Preview import selesai dengan `previewRowLimit` | Chip `partial · 5,000 loaded / 89,214 read`; report read/loaded/skipped/quarantined/not-loaded; “Load full file” muncul | Load full / Update preview / Cancel | Angka partial dibacakan sebagai satu grup |
| warning | Skipped/quarantined/conversion failures | Banner kuning + angka + “View report”; field tipe bermasalah ditandai ⚠ | Ganti policy/tipe; tetap boleh lanjut | Warning diumumkan via live region sekali; tidak time-limited |
| error | Fail malformed, file kosong, encoding salah, config invalid, conversion rejected | Banner merah spesifik + fokus ke field/aksi terkait; tidak ada dataset baru | Perbaiki / ganti policy / Cancel | Fokus pindah ke error summary; `aria-describedby` field |
| cancel | Pengguna menutup sheet saat preview berjalan | Konfirmasi “Discard preview?”; setelah ya, draft handle dihapus | Discard / Keep editing | Fokus kembali ke Add Data setelah sheet tertutup |
| success | Preview/full import sukses | Full: sheet menutup, workspace menampilkan dataset. Preview: sheet tetap, sample + report tampil | Full: lanjut ke S2. Preview: Load full | Setelah sheet tertutup, fokus ke grid (bukan ke toolbar) |

### S1a — Preflight file besar (inline di S1)

| State | Trigger | Yang terlihat | Aksi | A11y |
|---|---|---|---|---|
| empty | File kecil / `fitsBudget == true` | Card preflight ringkas: “41.2 MB · estimated 248,310 rows × 12 · fits budget” | Lanjut ke form | Tidak ada heading baru; bagian dari form |
| warning | `fitsBudget == false` atau `recommendation == .previewFirst` | “This file may not fit in memory” + tabel estimasi + catatan “estimate, not a guarantee” | Preview first (default) / Load full + checkbox | Radio group punya label; angka monospace; fokus ke rekomendasi |
| error | Preflight gagal (file hilang/tidak terbaca) | Inline error pada file field | Choose another file | — |
| cancel | Pengguna membatalkan | Kembali ke form tanpa import | — | — |

### S2 — Preview grid

| State | Trigger | Yang terlihat | Aksi / exit | A11y |
|---|---|---|---|---|
| empty (no match) | Filter/search menghasilkan 0 dari dataset yang ada | “No rows match this view” + ringkasan filter; total dataset tetap terlihat | Clear filters/search | Jumlah hasil diumumkan; fokus tetap di toolbar |
| loading | Query halaman berjalan | Baris lama tetap terlihat + indikator indeterminate tanpa persentase; tombol “Stop waiting” | Stop waiting (hasil telat dibuang) | `aria-busy` pada grid; jangan blanking |
| partial | `isPartial` true | Banner “Rows read 89,214 · loaded 5,000 · skipped 12 · not loaded 84,202…” + Load full file | Load full / Continue | Banner `role="status"`; tidak auto-fokus |
| warning | Diagnostic warning / skipped rows / over budget | Badge “⚠ 2 categories” + status bar; banner hanya untuk isu baru yang penting | Buka Diagnostics | Teks + ikon, bukan warna saja |
| error | `datasetEvicted` / `datasetNotFound` / query error | Banner state yang sesuai (lihat §4) + metadata; grid diganti state | Reload / Re-import | Fokus ke banner; grid `aria-disabled` |
| cancel | Query dibatalkan | Kembali ke halaman sebelumnya; tidak ada perubahan offset permanen | — | Live region “Loading cancelled” |
| success | Halaman baru dimuat | Baris baru + “Rows 101–200 of 248,310” | — | Posisi fokus sel dipertahankan bila memungkinkan |

### S3 — Profile panel

| State | Trigger | Yang terlihat | Aksi | A11y |
|---|---|---|---|---|
| empty | Dataset 0 kolom | “No columns to profile.” | Preview / Import | — |
| loading (quick) | Quick profile saat import atau refresh | Skeleton 3 baris + “Profiling…” | Tidak ada cancel terpisah; quick berjalan sebagai bagian dari import/refresh | Progress indeterminate berlabel |
| loading (full) | `profileResult(mode:.full)` berjalan | “Scanning 4 of 12 columns”, progress 33%, Cancel | Cancel (batalkan Task) | `accessibilityValue` “4 of 12”; Cancel fokusable |
| partial | `basis.isSampled == true` | Basis chip `~ sampled 10,000 / 248,310`; setiap statistik berchip `~ sampled`; CTA Run full | Run full | Label dibacakan bersama nilai, bukan terpisah jauh |
| warning | Diagnostic ada | Badge tab Diagnostics + ringkasan; banner hanya jika baru | Open Diagnostics | — |
| error | `profileResult` melempar error (dataset evicted) | Panel diganti state “Profile unavailable — dataset evicted” | Reload | — |
| cancel | `CancellationError` | Chip “Stopped”; banner “Full profile cancelled. No partial result was saved.”; kembali ke quick | Run again | Live region “Full profile cancelled” |
| success (full) | `basis.isSampled == false`, `statLabel == .exact` | Chip `✓ exact 248,310`; stats tanpa `~`; `fromCache` ditampilkan bila true | Refresh | — |

### S4 — Diagnostics

| State | Trigger | Yang terlihat | Aksi | A11y |
|---|---|---|---|---|
| empty | Tidak ada diagnostic | “No issues found in this import.” | — | — |
| loading | `runtimeMetadata` diambil | Skeleton 2 baris | — | — |
| partial | `issuesTruncated == true` atau runtime cap 100 | “945 issues across 2 codes; report retains up to 1,000, runtime first 100” | View report (bila ada) | Angka truncation dibacakan |
| warning | Severity warning | Daftar item: ikon, judul, `code`, kolom, pesan | Filter, buka detail | Setiap item adalah list item, bukan tombol palsu |
| error | Severity error (mis. conversion rejected) | Item merah + tindakan yang tersedia | Retry/ubah policy | — |
| cancel | — | Tidak ada cancel; diagnostik adalah hasil, bukan operasi | — | — |

### S5 / S5a — Export sheet & overwrite

| State | Trigger | Yang terlihat | Aksi | A11y |
|---|---|---|---|---|
| loading | Menulis file | Tombol “Exporting…” disabled; progress indeterminate; sheet tidak dapat ditutup sampai artifact diterima | Tidak ada Cancel selama write (engine menulis atomik; cancel belum dikontrak) | `aria-busy`; fokus tetap |
| partial | Dataset partial / unresolved warning | Banner “2 warning categories…”; estimasi baris = baris yang ada | Review diagnostics / Export | — |
| warning | Destination exists | Step konfirmasi (S5a) dengan path + ukuran + modified | Replace / Choose another name / Cancel | Fokus awal di **Cancel**, bukan Replace |
| error | `exportWouldOverwriteSource`, `datasetEvicted`, `invalidOperation`, IO error | Inline/banner spesifik + field error; Export disabled bila source/evicted | Choose another destination / Reload / perbaiki | Fokus ke field error |
| cancel | Batal di sheet/konfirmasi | Tidak ada file ditulis; settings dipertahankan | — | Fokus kembali ke tombol Export |
| success | `ExportArtifact` diterima | S6: path, rows, columns, bytes; “Source unchanged” | Show in Finder / Done | Live region “Export complete” |

### S6 — Export result

| State | Trigger | Yang terlihat | Aksi |
|---|---|---|---|
| success | Artifact ada | Panel “Export complete” + path/rows/cols/bytes | Show in Finder / Done / Export another |
| warning | Artifact ada tetapi warnings unresolved | Panel sama + baris peringatan “Exported with 2 warning categories” | Review diagnostics |
| error | Tidak ada artifact | Panel “Export failed” + penyebab + destination | Retry / Choose another / Cancel |

---

## 4. State lifecycle dataset (banner di atas grid)

| State | Copy utama | Angka yang tetap terlihat | Aksi primer | Catatan |
|---|---|---|---|---|
| **Partial preview** | “Rows read 89,214 · loaded 5,000 · skipped 12 · not loaded 84,202 (preview limit).” | `rowsImported` 5,000, `rowsOmitted` 84,202, `totalRows` 5,000 | Load full file | Invariant 5,000 + 12 + 0 + 84,202 = 89,214; setelah load full, handle baru; draft dibuang |
| **Evicted** | “orders.csv was evicted to free memory.” | schema, row/col count, import config, generation | Reload | `isResident=false`, `status=.stale`; jangan render baris lama |
| **Reload running** | “Reloading orders.csv from source…” | metadata | Stop waiting (hasil telat dibuang) | Reload memakai config terekam; replay transform |
| **Source changed** | “Source file changed since import; reload was rejected.” | fingerprint (size+mtime), imported date | Re-import… | `sourceChangedOnReload`; bukan error file hilang |
| **Source missing** | “Source file is missing.” | path, metadata | Re-import… | `sourceMissingOnReload`; relink **[needs contract]** |
| **Pinned** | “orders.csv is active, so it stays pinned. Switching pins the new dataset first; unpin only after another dataset is active.” | row/col, memory | Unpin disabled untuk aktif; hanya non-aktif | `datasetPinned`; pin = in-use contract |
| **Over budget** | “Memory estimate exceeds the budget: 312 MB of 256 MB.” | resident/evicted/pinned counts | Evict dataset… | `MemoryStatus.isOverBudget`; estimasi, bukan RSS |
| **Not recomputable** | “This dataset has no source file and cannot be reloaded.” | metadata | Keep / Remove | `datasetNotRecomputable`; hasil pipeline P3 |

---

## 5. Sample vs full profile — apa yang terlihat

### 5.1 Matriks

| Elemen | Quick (sampled) | Full (exact) |
|---|---|---|
| Header chip | `~ sampled 10,000 / 248,310` | `✓ exact 248,310 / 248,310` |
| `ProfileBasis.isSampled` | `true` | `false` |
| Row count dataset | **Exact** setelah full import (248,310) — bukan hasil sample | Exact 248,310 |
| Column count | **Exact** dari schema (12) | Exact 12 |
| `missingCount` / `missingPercent` | Sampled; count ≤ 10.000 (contoh 500 = 5,0% dari sample); label `sampled` | Exact; contoh 12.406 (5,0% populasi) |
| `distinctCount` | Sampled; count ≤ 10.000 (contoh 3.412) | Exact; contoh 18.204 |
| `topDistribution` | Sampled; `nil` bila numeric distinct > 20 (contoh `total`); hanya untuk string/low-cardinality (contoh `status`) | Exact; aturan yang sama |
| `min` / `max` | `ProfileStatistic.sampledValue(value, sample: 10_000, total: 248_310)` → tampil dengan `~` | `ProfileStatistic.value(...)` → tanpa `~` |
| `ProfileLabel` (`statLabel`) | `.sampled(sample: 10_000, total: 248_310)` | `.exact(248_310)` |
| Date range | Sampled (`~`) | Exact |
| Diagnostics yang berasal dari import report | Exact untuk baris yang dibaca (partial import: 89.214 read) | Exact untuk seluruh file |
| Diagnostic berbasis rate (mis. 5% null) | Sampled; basis disebut | Exact |
| Progress | Tidak ada (cepat) | `ProfileProgress` + Cancel |
| Cache | `fromCache` bisa true; tetap berlabel sampled | `fromCache` bisa true; tetap exact |
| CTA | “Run full profile…” | “Refresh” (opsional) |

### 5.2 Aturan label yang tidak boleh dilanggar

1. **Sample tidak pernah exact.** Jika `ProfileStatistic.isExact == false`, UI wajib menampilkan `~` + label sampled;
   tidak boleh menyembunyikan label di tooltip.
2. **Row count ≠ row profile basis.** Setelah full import, row count dataset exact meskipun quick profile
   per-kolom sampled. Jangan memberi chip `exact` pada seluruh panel hanya karena row count exact.
3. **`fromCache` bukan bukti kebaruan.** Cache ditampilkan sebagai “cached · generation N” di teks sekunder;
   generation berubah → cache dianggap tidak berlaku.
4. **Preview import mengubah arti “row count”.** Untuk dataset partial, “rows” adalah baris yang dimuat
   (5,000), bukan total file (89,214); 84,202 tidak dimuat dan 12 di-skip; total file muncul dari `rowsRead`.
5. **Diagnostics bukan profile.** `RuntimeDiagnostic` hanya severity/code/message/column; jangan menambahkan
   `basis`/`missingValueRate`. Null-rate adalah statistik profile dan harus menyebut `sampled 10,000 / 248,310`
   bila quick (Spek §7.2).
6. **Jangan menampilkan angka saat loading.** Skeleton/“—” bukan 0. 0 adalah nilai nyata (nol ≠ missing).
7. **Empty string hanya kolom string.** `PreviewCell.emptyString` tidak pernah muncul untuk integer/decimal/date; blank numerik adalah `null` atau `invalid(original:)` sesuai policy. Jangan menaruh contoh `""` di kolom decimal.
8. **Filter/search/sort hanya view.** Semua angka profile tetap dataset-level; UI harus menyatakan bahwa filter grid tidak mengubah profile.

### 5.3 Yang dilihat pengguna saat berpindah mode

| Dari → ke | Perilaku |
|---|---|
| Quick → Full (run) | Quick tetap terlihat sampai full selesai; progress di atas; cancel mengembalikan quick tanpa perubahan |
| Quick → Full (sukses) | Angka diganti; chip berubah ke `exact`; `~` hilang; CTA menjadi Refresh |
| Full → Quick (toggle) | Quick diambil dari cache bila ada; jika tidak, dihitung ulang; label berubah ke sampled |
| Full (cancel) | Kembali ke quick; banner “cancelled”; tidak ada angka parsial yang tersisa |
| Dataset berubah generation (P3) | Cache invalid; panel menampilkan loading + “Profile is stale, recomputing…” |

---

## 6. Aturan lintas-state

1. **Tidak ada state ganda yang membingungkan.** Satu banner utama per penyebab; warning import dan over-budget
   boleh tampil bersamaan hanya jika berada di area berbeda (grid vs footer).
2. **Fokus tidak dicuri.** Banner `role="status"` untuk info/warning; error blocking di sheet memindahkan fokus
   ke ringkasan error, lalu kembali ke kontrol pemicu saat sheet ditutup.
3. **Cancel bersifat atomik.** Import preview → hapus draft handle; full profile → tidak menyimpan hasil parsial;
   export → tidak meninggalkan artifact setengah jadi (engine menulis atomik).
4. **Disabled bukan hidden.** Aksi yang tidak tersedia tetap terlihat dengan alasan (mis. Evict disabled saat
   pinned), agar pengguna tidak mengira fitur hilang.
5. **Jangan menjanjikan yang tidak ada.** Semua state dengan **[needs contract]** tidak dirender sebagai tombol
   aktif: relink, histogram, export byte estimate, budget setting, suggested action diagnostics, cancel token
   untuk preview.
6. **Angka monospace, label tidak.** Semua count/duration/bytes memakai `type/mono` + digit monospaced.
7. **Waktu tidak membatasi.** Tidak ada toast yang hilang sebelum dibaca; report/diagnostics selalu dapat dibuka ulang.

---

## 7. Ringkasan state yang wajib ada di implementasi `[UI]`

| Prioritas | State | Layar |
|---|---|---|
| P0 | empty workspace, import error (fail/skip/quarantine), preview bounded + null/empty/invalid, quick sampled label, export source protection, export destination exists, export success | S0–S6 |
| P0 | evicted + reload, source changed, source missing | S2/S3 |
| P1 | partial preview + load full, full profile progress/cancel, no-match filter, diagnostics empty | S1–S4 |
| P1 | over budget, pinned, reload running, export failure | S2/S5 |
| P2 | cache hit indication, columns popover, cell detail, filter builder | S2/W5 |
| P2 | large-file preflight proceed vs preview-first | S1a |
| Needs contract | relink, histogram, confidence, export bytes, budget settings, diagnostics actions | — |
