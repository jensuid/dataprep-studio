# Workspace — Flow & JTBD

> **Card:** TASK-P3-DESIGN · Basis: Spek §3.1–§3.8, §4.4–§4.6, §5.5; Design Foundation FROZEN.
> Bahasa UI: **Inggris** (D12 Explore dipertahankan). Dokumen ini bahasa kerja.

---

## 1. Problem frame

Setelah data diimpor dan diprofilkan di Explore, pengguna perlu membangun **alur persiapan yang
dapat diulang dan diaudit** — bukan mengetik ulang langkah setiap kali file berubah. Alur itu harus
terlihat sebagai graph (bukan skrip tersembunyi), setiap langkah dapat dikonfigurasi dan dipreview
sebelum diterapkan, dan hasil tiap node dapat diperiksa beserta asal-usulnya.

P3 menjawab satu pertanyaan desain: **bagaimana membuat graph preparation terasa seperti papan kerja
visual yang tenang dan presisi, tanpa kehilangan kontrol atas hasil dan tanpa berbohong tentang apa
yang sudah dijalankan?**

## 2. Jobs to be done

| # | Job | Bukti keberhasilan di UI |
|---|---|---|
| J1 | "Saya ingin menambahkan langkah ke data dan melihat alurnya." | Add Step dari node terpilih; node baru langsung terhubung; outline ikut memperbarui |
| J2 | "Saya ingin tahu langkah ini akan melakukan apa **sebelum** saya menerapkannya." | Inspector: staged draft + Preview changes (tidak commit) + ringkasan before/after |
| J3 | "Saya ingin menjalankan ulang hanya yang perlu." | Run mengeksekusi stale + downstream; node yang masih valid menampilkan "up to date"; cache |
| J4 | "Saya ingin tahu kenapa hasilnya begini / gagal." | Badge status + Diagnostics tab dengan pesan per node; status tidak warna-saja |
| J5 | "Saya ingin join dua sumber dan tahu risikonya." | Join inspector: key pairs, null-key copy, angka exact, duplicate-key + many-to-many warning |
| J6 | "Saya ingin bekerja dengan keyboard." | Flow Outline = alternatif penuh; fokus terlihat; key map S-3 (Tab order, panah, Enter, Shift+F10, Esc) dan menu baris untuk semua aksi |
| J7 | "Saya ingin tahu data mana yang saya pakai dan apakah berubah." | Data Sources sidebar: nama, rows/cols, status source; export selalu ke file baru |

## 3. Golden path (happy path)

```text
W0 Empty workspace
   │  Add Data
   ▼
W1 Import sheet (reuse P2) ──► input node dibuat + di-pin + auto-run (status succeeded)
   │
   │  Add Step ▸ Clean ▸ Filter Rows        (dari node terpilih / output terakhir)
   ▼
W2 Node baru terhubung (status idle)  ──►  inspector Config terbuka, draft kosong
   │  isi kolom/operator/nilai
   ▼
W3 Preview changes (draft → eksekusi sementara pada input, TIDAK commit)
   │  ringkasan: 7.992 → 4.795 rows · 12 → 12 cols · removed 3.197
   ▼
W4 Apply  ──►  config tersimpan di FlowNode.operation, node + downstream = stale
   │
   │  Run
   ▼
W5 Running (badge running, tombol Cancel, progress strip) ──► succeeded
   │
   ▼
W6 Selected node: Preview tab (bounded 100 rows) + Diagnostics (kosong / warning)
   │  Add Step ▸ Combine ▸ Join (input ke-2 via drag/picker)
   ▼
W7 Join inspector + diagnostics (left/right, matched, duplicates, many-to-many)
   │
   │  Export (selected node / output)
   ▼
W8 Export sheet (reuse P2) ──► artifact di file baru, source unchanged
```

Setiap node yang berhasil menjalankan menampilkan **row × column counts** dan **status**; node yang
stale menampilkan "stale — run to update". Tidak ada auto-run per keystroke.

## 4. Cabang & state

| State | Trigger | Tampilan | Aksi |
|---|---|---|---|
| W0 empty | belum ada node | canvas empty state: judul + 1 primary "Add Data" + hint "then add a step"; sidebar Data Sources empty; inspector tersembunyi | Add Data |
| W-no-selection | ada node, tidak ada selection | canvas normal; inspector collapsed/empty "Select a node to configure" | klik node, outline |
| W-config | node terpilih, tab Config | form sesuai kind; draft dirty menampilkan banner "Unapplied changes" | Preview / Apply / Revert |
| W-preview | node punya hasil valid | tabel bounded + summary bar; strip "preview only · source unchanged" | paging? (node preview: first 100 rows + Show more di P4) |
| W-before-after | draft dipreview atau node hasil baru | aggregate rows/cols in→out, removed/added, conversion failures, sample; label lineage | Apply / Revert |
| W-diagnostics | issues ada | daftar per severity + code; kosong = "No issues for this node" | pilih node terkait |
| W-running | Run | badge running + Cancel aktif; node queued; progress strip di canvas; inspector tetap terbaca | Cancel |
| W-cancelled | Cancel | node in-flight selesai tanpa partial result; node belum mulai = cancelled; copy "Stopped after N of M steps; completed results kept" | Run (retry) |
| W-stale | config/edge/enabled berubah setelah run | badge stale + "run to update"; hasil lama tetap **ditandai** stale, bukan dihapus diam-diam | Run, Preview changes |
| W-failed | node error | badge failed; banner error di inspector; downstream `blocked — upstream failed` | fix config, Run |
| W-disabled | toggle disable | node dim + label "disabled · bypass"; edge disorot putus-putus? (tidak; cukup label) | enable |
| W-missing-input | join/union dengan 1 input | badge warning "Needs 2 inputs"; edge ke port ke-2 kosong + hint "connect a second input" | connect |
| W-connect-invalid | attempt cycle/output→source/duplicate | banner error dengan alasan spesifik; edge tidak dibuat | pilih target lain, Esc |
| W-empty-result | filter 0 rows | preview "No rows match this step"; summary 7.992 → 0; bukan error | edit filter |
| W-min-window | 1100×700 | sidebar/inspektor dapat collapse; canvas tetap ≥ 540 px; toolbar tidak terpotong | toggle panel |

## 5. Copy deck (ringkas, final untuk slice)

| Konteks | Copy |
|---|---|
| Toolbar title | `Flow — Untitled` + caption `Session only · not saved` |
| Add Data | `Add Data` (help `Import a CSV or TSV file (⌘O)`) |
| Add Step | `Add Step` (help `Add a preparation step after the selected node (⌘⇧A)`) |
| Run | `Run` / `Run all` (help `Run stale steps and their downstream nodes (⌘R)`) |
| Cancel | `Cancel` (running; help `Stop between nodes; the node in flight finishes, no partial result`) |
| Undo/Redo | disabled, help `Undo arrives in P4` / `Redo arrives in P4` |
| Export | `Export` (help `Export the selected step's result to a new CSV file`) |
| Empty canvas | `Build a preparation flow` / `Add data, then add steps. Every step previews before it runs.` / `Add Data` |
| No selection | `Select a node to configure it.` / `The flow outline on the left lists every step.` |
| Unapplied draft | `Unapplied changes` / `Preview them without changing the flow, or Apply.` |
| Preview button | `Preview changes` (help `Run this draft on the input only; the flow is not changed`) |
| Apply | `Apply` / `Apply & Run` (secondary) |
| Revert | `Revert` (disabled until dirty) |
| Stale badge | `stale` (label `run to update`) |
| Missing input | `Needs 2 inputs` / `Connect a second input.` |
| Join null keys | `NULL keys never match. Rows with a NULL key count as unmatched on both sides.` |
| Many-to-many | `Duplicate keys can multiply rows: {n} left × {m} right keys. Output row count may exceed both inputs.` |
| Before/after limitation | `Aggregate summary. Cell-level diff needs stable row lineage (not in this build).` |
| Empty result | `No rows match this step.` / `The input is unchanged; edit the step to include rows.` |
| Export warning | reuse P2 copy; `Source files are never overwritten.` |
| Disabled | `disabled` / `Bypassed: data passes through unchanged.` |
| Diagnostics empty | `No issues for this node.` |
| Run summary | `Ran {completed} of {total} steps in {ms} ms` / `Stopped after {completed} of {total} steps` |
| Cancel result | `Completed results are kept. Run again to finish.` |

## 6. Batas alur (tidak diklaim)

- Tidak ada undo/redo, save/open project, autosave, atau unified Explore↔Prepare switch (P4).
- Tidak ada cell-level diff; before/after agregat + sample (N7).
- Tidak ada aggregate/pivot, regex split, right/full join (post-MVP).
- Tidak ada output-node selector lanjutan; Export memakai node terpilih atau output terakhir.
- Node disabled = bypass (N1, DEC-BRIEF).
