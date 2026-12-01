# Explore — Review Checklist (P2)

> **Status: REVISION 2 — r2 PASS-WITH-CAVEATS; D1–D12 decided; FROZEN pending sign-off.** Keputusan tercatat di
> `docs/design/FROZEN.md`; FROZEN final menunggu review UX/visual independen (C6) + visual sign-off owner.
> Card `[UI]` TASK-P2-005 tetap **BLOCKED** sampai FROZEN. TASK-P2-REM-4 sudah selesai (`6bbdc59`).
> Respons r1: `design-review-round1-response.md`; sign-off visual masih pending.

---

## 1. Cara review (30–45 menit)

1. Baca `design-review-round1-response.md`; verifikasi F-01..F-17 dan bukti ukuran.
2. Buka `wireframes.html`; toggle light/dark; periksa W4 (1100×700) dan W4b (1280×820), serta W1/W7 sheet. Untuk W4b, gunakan viewport ≥1328 px; pada 1280 frame-wrap scroll 48 px.
3. Baca `flow.md` §1–§6 dan `state-inventory.md` §5–§6; cek angka sample/partial dan basis.
4. D1–D12 sudah decided; jangan diputuskan ulang. Fokus pada verifikasi eksekusi dan minor F-18..F-27.
5. Review UX/visual r2 oleh sesi/agent berbeda (C6); owner visual review sebelum FROZEN.

**Pertanyaan inti:** Apakah alur ini cukup jujur tentang data yang *tidak* lengkap, dan cukup aman untuk
mencegah export yang salah? Jika ya, sisanya copy dan prioritas.

---

## 2. Ringkasan yang diminta keputusan

| # | Topik | Rekomendasi | Dampak jika salah |
|---|---|---|---|
| D1 | IA Explore (central preview + inspector Profile/Diagnostics) | Terima adaptasi P2 | Menyimpang dari §3.1; preview kembali ke inspector saat P3 |
| D2 | Arah desain | A — table-first | B/C menunda `[UI]`, risiko gate naik |
| D3 | Import: satu sheet + live preview draft | Ya | Tanpa draft, §4.2 “preview sample” tidak terpenuhi |
| D4 | Batas preview awal | 5.000 baris | Terlalu besar = lambat; terlalu kecil = sampel menyesatkan |
| D5 | Lifecycle handle preview | Draft handle, diganti saat full load | Handle bocor / dataset ganda |
| D6 | Export dengan error unresolved | Conditional: mock “Export anyway” berlabel contractual; P2 engine hanya `.warning` | Data cacat diekspor tanpa sadar |
| D7 | Source changed/missing | Hanya Re-import (relink nanti) | Janji fitur yang tidak ada |
| D8 | Zebra tabel | Tanpa zebra | Kepadatan visual |
| D9 | Gaya tombol destruktif | `error-text` + tint (bukan filled red) | Tidak ada token destructive |
| D10 | Chip `sampled` | Netral (bukan warning) | Alarm palsu / warning kehilangan makna |
| D11 | Tipografi path | Mono 12 untuk path & angka | Tidak ada deviasi token |
| D12 | Bahasa UI | Inggris (istilah engine) | Shell FROZEN saat ini campur ID/EN |

---

## 3. Keputusan owner

### D1 — IA Explore: preview di tengah, profile di inspector

**Pilihan**
- **A (rekomendasi):** central = preview grid; inspector tabs = Profile/Diagnostics. Saat canvas P3 hadir,
  preview node kembali ke inspector; Explore tetap mode dataset-level.
- **B:** ikuti §3.1 secara literal — central canvas placeholder, preview di tab inspector. P2 akan terasa kosong
  dan preview hanya 320 px.
- **C:** split-stage permanen (arah C) — rail profile selalu terlihat, inspector jadi drawer.

**Rekomendasi A** karena §3.1 mengizinkan inspector resizable/collapse dan P2 belum punya canvas; A memberi
grid 538 px pada window minimum dan tetap mempertahankan profile berdampingan.
**Keputusan owner (decided 2026-12-01):** ☑ A ☐ B ☐ C · Catatan: adaptasi P2; preview kembali ke inspector saat P3

### D2 — Arah desain

**Pilihan:** ☐ A table-first (skor 4.70) ☐ B inspector-first (2.90) ☐ C split-stage (3.30)
**Rekomendasi A** dengan dua pinjaman: sinkronisasi seleksi kolom → profile, dan navigasi kolom per-baris.
**Keputusan owner (decided 2026-12-01):** ☑ A · Alasan jika bukan A: —

### D3 — Import sheet dengan live preview draft

**Pilihan**
- **A (rekomendasi):** satu sheet dua kolom; “Preview first 5,000 rows” membuat **draft handle** (dipin selama
  sheet terbuka), preview sample + report tampil di kolom kanan; “Load full file” membuat handle final dan
  membuang draft.
- **B:** sheet tanpa live sample; preview hanya setelah sheet ditutup. Lebih sederhana, tetapi §4.2 “preview
  sample” dan perbaikan delimiter/tipe menjadi lambat.
- **C:** wizard multi-langkah. Ditolak: setting saling bergantung, preview mudah basi.

**Risiko A:** draft handle harus dibersihkan saat Cancel/close; jika tidak, handle bocor.
**Keputusan owner (decided 2026-12-01):** ☑ A ☐ B · Catatan: draft preview dipin selama sheet

### D4 — Batas preview awal

**Rekomendasi:** 5.000 baris (configurable di engine `previewRowLimit`), label selalu “partial”.
**Alternatif:** 1.000 (lebih cepat, lebih menyesatkan) / 10.000 (lebih lambat).
**Keputusan owner (decided 2026-12-01):** ☑ 5.000 ☐ 1.000 ☐ 10.000

### D5 — Lifecycle handle preview → full

**Rekomendasi:** handle baru untuk full import; draft dihapus **setelah** full sukses; jika full gagal, draft
tetap sampai sheet ditutup. Jangan “memperbesar” handle draft (tidak ada API).
**Keputusan owner (decided 2026-12-01):** ☑ setuju ☐ minta perilaku lain

### D6 — Export dengan unresolved errors

**Pilihan**
- **A (rekomendasi):** warning selalu; jika ada diagnostic `severity == .error`, tombol Export meminta
  konfirmasi “Export anyway” (satu checkbox/step). Engine tidak memblokir.
- **B:** warning saja, tanpa konfirmasi tambahan (paling dekat engine, risiko salah kirim).
- **C:** blokir total selama ada error (butuh kontrak baru; bukan perilaku engine).

**Keputusan owner (decided 2026-12-01):** ☑ A (conditional; P2 has no .error) ☐ B ☐ C
**Catatan eksekusi:** engine P2 hanya menghasilkan `severity: .warning`; tidak ada sumber `.error`. Mock
“Export anyway” di W7e diberi label **contractual/future** dan tidak diklaim sebagai state nyata.
FROZEN harus mencatat **D6 = conditional/future, bukan acceptance criterion P2**; `[UI]` tidak boleh
mengimplementasikan “Export anyway” sampai ada sumber `.error`.

### D7 — Source changed / missing

**Rekomendasi:** tampilkan dua state berbeda + aksi **Re-import…** (membuat handle baru dengan config terekam).
**Relink** (memilih file pengganti untuk handle yang sama) **belum ada** di engine → jangan tampilkan
“Locate…”. Jika owner ingin relink di P2 Explore, itu **blocking contract** dan menunda `[UI]`.
**Keputusan owner (decided 2026-12-01):** ☑ Re-import saja ☐ tambah relink (blocking)

### D8 — Zebra tabel preview

**Rekomendasi:** tanpa zebra; header `surface-muted`, pemisah `border`, hover/seleksi `accent-muted`.
**Alternatif:** zebra `surface-muted` (token menyebutnya untuk zebra). Risiko: header dan baris genap sama.
**Keputusan owner (decided 2026-12-01):** ☑ tanpa zebra ☐ zebra

### D9 — Gaya tombol destruktif (Replace file)

**Rekomendasi:** tombol outline dengan `error-text` + tint error 12% + ikon; bukan filled merah karena tidak
ada token “destructive control” dan filled red akan menjadi aksen kedua. Konfirmasi tetap dua langkah.
**Keputusan owner (decided 2026-12-01):** ☑ setuju (ikon ditambahkan) ☐ minta filled 

### D10 — Chip `sampled`

**Rekomendasi:** netral (`text-secondary`, ikon `~`, teks `sampled 10,000 / 248,310`), bukan warning.
Sampled adalah batasan metode, bukan kualitas buruk; warning kuning dikhususkan untuk isu data.
**Keputusan owner (decided 2026-12-01):** ☑ netral ☐ warning ☐ accent

### D11 — Tipografi path/format string

**Rekomendasi:** semua path/format string memakai `type/mono` 12, sama seperti angka — konsisten dan sudah diukur
muat di sheet 420 px.
**Alternatif:** caption 11 mono untuk path panjang (menyimpang dari role mono).
**Keputusan owner (decided 2026-12-01):** ☑ mono 12 ☐ caption 11

### D12 — Bahasa UI

**Rekomendasi:** **Inggris** untuk P2 Explore, karena istilah engine dan dokumentasi teknis berbahasa Inggris
(`sampled`, `invalid`, `preview-only`, `pinned`, `evicted`) dan `shell.html` sudah memakai label aksi Inggris
(“Load orders”, “Add Data”).
**Catatan:** `shell.html` FROZEN masih memiliki beberapa label Indonesia (“Baris masuk”, “Kolom”). Ini perlu
diputuskan sebelum `[UI]` agar tidak mencampur bahasa.
**Pilihan:** ☑ Inggris ☐ Indonesia (perlu terjemahan istilah engine) ☐ campur (tidak direkomendasikan)
**Keputusan owner (decided 2026-12-01):** Inggris

---

## 4. Copy deck — setujui atau ganti

| Konteks | Copy yang diusulkan | Alternatif | Catatan |
|---|---|---|---|
| Import sheet title | **Import CSV** | Import data | TSV memakai judul “Import TSV” |
| Scope preview | **Preview first 5,000 rows** | Preview sample | Angka eksplisit |
| Scope full | **Load full file** | Import all rows | “Load” konsisten dengan bahasa dataset |
| Partial banner | **Rows read 89,214 · loaded 5,000 · skipped 12 · not loaded 84,202 (preview limit).** | “Partial data” | Jangan “not read”; invariant 5,000+12+0+84,202=89,214 |
| Malformed fail | **Import stopped at line 4,201 — expected 12 columns, found 13.** | “Malformed row” | Sertakan baris + shape |
| Malformed skip | **12 rows skipped — malformed** | “12 bad rows” | “Malformed” istilah engine |
| Malformed quarantine | **12 rows quarantined — raw text kept** | “Kept for inspection” | Jelaskan arti |
| Null | **NULL** | null / ∅ | Teks + ikon |
| Empty string | **`""`** | Empty string / EMPTY | Hanya kolom string; blank numerik = NULL/invalid |
| Invalid | **⚠ n/a** + detail “invalid — original n/a” | Invalid value | Jangan hanya warna |
| Preview sort | **PREVIEW-ONLY — sorted by total; source order unchanged** | “View sort” | Wajib menyebut source |
| Filter no match | **No rows match this view** | “No results” | Bukan “empty dataset” |
| Quick profile | **Quick profile — sampled 10,000 / 248,310 rows** | “Estimated profile” | “sampled” istilah engine |
| Full profile | **Full profile — exact 248,310 / 248,310 rows** | “Complete profile” | Hanya bila exact |
| Profile cancel | **Full profile cancelled. No partial result was saved.** | “Cancelled” | Jelaskan konsekuensi |
| Evicted | **orders.csv was evicted to free memory.** | “Not in memory” | “Evicted” istilah engine |
| Source changed | **Source file changed since import; reload was rejected.** | “File modified” | Bedakan dari missing |
| Source missing | **Source file is missing.** | “File not found” | Path ditampilkan |
| Pin | **Pinned — will not be evicted** | “In use” | Pin = in-use contract |
| Over budget | **Memory estimate exceeds the budget: 312 MB of 256 MB.** Evict a dataset; no raise-budget setting. | “Low memory” | “Estimate”, bukan RSS; budget init-only |
| Export CTA | **Export CSV** | Export | — |
| Export warning | **2 warning categories: malformedRow 596 · conversionFailed 349.** + quality note “5.0% null (quick profile, sampled 10,000/248,310)” | “Data quality issues” | Kategori bukan 3 item; null-rate bukan diagnostic |
| Overwrite | **Replace existing file?** + **Replace file** | “Overwrite” | “Replace” lebih jelas |
| Source protection | **You can’t overwrite the original source file.** | “Protected file” | Sebut source |
| Null representation | **Automatic — recorded null policy** | “Write null as NA” | Harus round-trip |
| Export success | **orders_clean.csv was exported.** + rows/cols/bytes/source unchanged | “Export complete” | Artifact sebagai bukti |

**Keputusan copy:** ☑ disetujui owner; dikoreksi di Revision 1 (F-01/F-02/F-03/F-05/F-12) dan Revision 2 (R2-04/R2-05/R2-10).
**Perubahan:** partial counts; empty-string pindah ke kolom string; warning 2 kategori + basis sampled.

---

## 5. Prioritas state (setujui)

| Prioritas | State | Alasan |
|---|---|---|
| **P0 — wajib sebelum `[UI]`** | empty workspace; import fail/skip/quarantine; partial preview; preview null/empty/invalid; quick sampled label; export source protection; overwrite confirmation; export success; evicted/reload; source changed/missing | Tanpa ini produk berbohong atau merusak data |
| **P1 — wajib di slice yang sama** | full profile progress/cancel; no-match filter; diagnostics empty; over budget; pinned; export write failure; reload running | Menentukan kepercayaan & recovery |
| **P2 — boleh menyusul** | cache-hit text; columns popover; cell detail; filter builder; preflight proceed vs preview-first; export retry | Penting, bukan blocker |
| **Needs contract** | relink; histogram; confidence; export bytes; budget settings; diagnostics evidence/actions; import progress/cancel | Tidak boleh dirender sebagai fitur jadi |

**Keputusan prioritas:** ☑ setuju (0-row dataset dikeluarkan) ☐ ubah

---

## 6. Needs contract (gap engine — jangan dikarang)

| # | Gap | Layar terdampak | Blocker untuk `[UI]`? | Rekomendasi |
|---|---|---|---|---|
| N1 | Histogram/bin distribution tidak ada (`ColumnProfile` hanya `topDistribution`; nil bila numeric distinct >20) | Profile | Tidak | Tampilkan top values hanya bila != nil; histogram P3/P6. Jangan placeholder chart palsu |
| N2 | Type confidence/evidence inference tidak ada | Import types | Tidak | Tampilkan tipe hasil inferensi tanpa confidence; label “inferred” |
| N3 | Quality rules §7.1 (numeric-looking, high null rate, dup keys, dll.) belum ada | Diagnostics | Tidak | Hanya tampilkan diagnostic import/conversion; jangan mengarang rule |
| N4 | `RuntimeDiagnostic` tanpa evidence/basis/suggested action | Diagnostics | Tidak | Tampilkan severity/code/message/column; basis hanya bila dari import/profile |
| N5 | Export preflight byte estimate & artifact sebelum tulis tidak ada | Export | Tidak | Estimasi hanya rows/cols exact; byte setelah artifact |
| N6 | ~~Export encoding/quote~~ **fixed REM-4** (`6bbdc59`): `encoding`/`quoteCharacter` opsional, warisi config | Export | **Tidak — closed** | Tampilkan nilai efektif; jangan klaim quote fixed |
| N7 | Relink source tidak ada di engine | Dataset lifecycle | Tidak (kecuali D7 memilih relink) | Hanya Re-import; “Locate…” tidak dirender |
| N8 | Import progress/cancel tidak ada; import 10k bisa 5–10 dtk (debug) | Import | Tidak | Indeterminate “Reading file…”; jangan progress palsu |
| N9 | Export progress/cancel tidak ada | Export | Tidak | Indeterminate; tanpa Cancel selama write |
| N10 | Raise/lower memory budget tidak ada (init-only) | Over budget | Tidak | Hanya Evict; jangan janjikan setting budget |
| N11 | Persistensi `CSVImportConfig` ke `*.dataprep` belum (M-07) | Reopen project | Tidak untuk sesi ini | Explore hanya replay dalam sesi; project reopen P3 |
| N12 | Post-import type change via `schemaOverride` belum diputuskan untuk Explore | Profile/import | Tidak | Re-import untuk ubah tipe; jangan edit tipe di grid |
| N13 | Preview query scaling (filter/sort O(n) per request) belum dioptimalkan | Preview | Tidak | Debounce 200–300 ms + loading; P6 |

**Keputusan:** ☑ terima semua sebagai non-blocking (N6 closed) ☐ naikkan nomor: ______ menjadi blocker

---

## 7. A11y sign-off (wajib)

| # | Item | Bukti yang harus ada | Status |
|---|---|---|---|
| A1 | Golden path keyboard-only: Add Data → import → preview → profile → export | Rekaman/checklist langkah + screenshot focus | ☐ |
| A2 | Focus ring terlihat di light + dark, 2 px accent offset 1 | Screenshot W4 baris 5 + sheet | ☐ |
| A3 | Urutan fokus import sheet lengkap; `Esc`/`⌘↩` bekerja | Tabel `wireframes.html` §10.1 | ☐ |
| A4 | Grid: arrow keys, Space select, Home/End; VoiceOver membaca row/col/value | Uji VoiceOver pada 3 sel (null/empty/invalid) | ☐ |
| A5 | Progress full profile punya `accessibilityValue` “4 of 12” | Uji VoiceOver saat running | ☐ |
| A6 | Status tidak pernah warna saja: NULL/`""`/invalid/sampled/pinned punya teks | Inspeksi visual + code review | ☐ |
| A7 | Kontras AA untuk semua pasangan yang dipakai (tabel `token-mapping.md` §5) | Angka + metode | ☐ |
| A8 | N-15 residual dicatat & tidak dipakai di Explore | Backlog + screenshot | ☐ |
| A9 | Target pointer ≥ 24×24 untuk kontrol ikon | Ukur di implementasi | ☐ |
| A10 | Overwrite confirmation fokus awal di Cancel, bukan Replace | Uji keyboard | ☐ |
| A11 | Tidak ada hint time-limited; report/diagnostics bisa dibuka ulang | Uji | ☐ |
| A12 | Reduce Motion: tanpa animasi dekoratif | Uji setting sistem | ☐ |

**A11y owner sign-off:** ☐ lolos ☐ lolos dengan catatan: ______________________

---

## 8. Known issues yang diterima (bukan blocker desain)

| Isu | Dampak di Explore | Mitigasi desain |
|---|---|---|
| **N-15** dark idle chip di baris terpilih 3.86:1 (light 4.51) | Tidak dipakai; Explore tidak punya status idle | Status dataset memakai pinned/evicted/partial/sampled; label teks |
| **N-22** export tidak mewarisi encoding/quote | File latin1/quote `'` bisa tidak round-trip | **Fixed `6bbdc59`**; default mewarisi config |
| **N-21** separator newline/quote diterima export | Artefak tidak round-trip | **Fixed `6bbdc59`**; export menolak separator invalid |
| Fingerprint size+mtime | Perubahan konten dengan size+mtime sama bisa lolos | Copy “fingerprint (size + modification time)”; jangan klaim hash |
| Memory estimate, bukan RSS | Over-budget bisa salah perkiraan | Copy “estimate”; tombol Evict; jangan klaim ceiling |
| Sampled threshold 100k/10k belum benchmark | Quick profile bisa terlalu agresif | Label sampled selalu; full profile tersedia |
| Preview filter/sort O(n) | Dataset 1M bisa lambat | Debounce, loading, “Stop waiting” (hasil telat dibuang) |
| Import 10k 5–10 dtk (debug) | Terasa freeze tanpa progress | Indeterminate + copy; progress API needs contract |
| Export sheet 720×660 | Body scroll internal; muat di window 700 | Diukur W10 §10.6; bukan 698/700,3 |
| Column fit W4/W4b | 8 selected; **5** penuh @538; **7** penuh @718; 4 hidden tidak di DOM | Copy “selected/fully visible”; scroll untuk sisa kolom terpilih |

---

## 9. Definition of done untuk FROZEN

FROZEN (oleh owner, bukan agent) hanya jika:

- [x] D1–D12 diputuskan (2026-12-01); arah final A tercatat di `FROZEN.md`.
- [x] Copy deck §4 disetujui; koreksi F-01/F-02/F-03/F-05/F-12 diterapkan di Revision 1.
- [x] Prioritas state §5 disetujui; 0-row dataset dikeluarkan; P0/P1 dipetakan ke acceptance criteria `[UI]`.
- [ ] A11y §7 disetujui; A1–A9 masih menunggu bukti `[UI]` (kontrak W10 §10.1–10.7 sudah lengkap).
- [x] Needs contract §6 diterima; N6 closed; tidak ada gap yang dirender sebagai fitur.
- [x] TASK-P2-REM-4 selesai (`6bbdc59`, 204/204) — prasyarat `[UI]` terpenuhi.
- [x] Review UX + visual r2 oleh sesi/agent berbeda (C6) — PASS-WITH-CAVEATS, 2026-12-02.
- [ ] Owner melakukan visual review light+dark pada 1280×820 dan 1100×700.
- [ ] Entri FROZEN ditulis di `docs/design/FROZEN.md` (tanggal + daftar layar + keputusan terkunci).

**Status saat ini:** **Revision 2 — r2 PASS-WITH-CAVEATS; FROZEN pending sign-off.** Tidak ada card `[UI]` yang boleh dibuka.

---

## 10. Sign-off

| Peran | Nama | Tanggal | Keputusan | Catatan |
|---|---|---|---|---|
| Owner (product) | owner | 2026-12-01 | ☑ D1–D12 decided; FROZEN pending | Lihat `FROZEN.md` |
| UX review (sesi lain) | p2-design-reviewer | 2026-12-02 | ☑ r2 PASS-WITH-CAVEATS | `design-review-round2.md`; r1 FAIL historis |
| Visual review (sesi lain) | p2-design-reviewer | 2026-12-02 | ☑ r2 PASS-WITH-CAVEATS | R2-01/R2-02/R2-03 fixed di Revision 2 |
| A11y review | — | — | ☐ lolos ☐ temuan | Menunggu `[UI]` |

**Blocker yang tersisa:** tidak ada blocking; F-09 dicatat conditional/future di FROZEN, F-21 bukti native menunggu `[UI]`; owner belum visual sign-off.
**Keputusan yang ditunda:** tidak ada D1–D12; D6 conditional/future; relink tetap needs contract.
