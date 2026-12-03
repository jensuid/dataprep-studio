# P5 Addendum — Guided Challenges panel + Right/Full join selector

> **Card:** `TASK-P5-DESIGN-2` · **Mode:** desain (bukan coding) · **Baseline:** `6698773`
> (P5-004/P5-005 selesai; `verify.sh` 459/459; schema v4).
> **Status: DRAFT — BUKAN FROZEN.** Addendum ini belum punya review independen §7 dan belum
> punya owner visual sign-off. Jangan buka card `[UI]` P5-006/P5-007 sebelum reviewer menulis
> laporan dan owner mencatat entri FROZEN addendum di `docs/design/FROZEN.md`.
> **Tidak diubah:** `Sources/`, `Tests/`, `Package.swift`, `scripts/`, `docs/design/tokens.md`,
> `docs/design/FROZEN.md`, artefak FROZEN `docs/design/p5/` (15 frame + 18 crop + prototype),
> `docs/design/explore/`, `docs/design/workspace/`, `docs/implementation/`, `docs/phase-5/`.
> **Q1 tetap netral:** tidak ada warna/ikon node baru untuk Aggregate/Unpivot di addendum ini
> (bar netral `text-secondary` + label). Proposal slate/plum tetap PENDING di
> `docs/design/p5/token-mapping.md` §6.

---

## 1. Mengapa addendum ini ada

Dua card P5 yang tersisa menyentuh UI di luar kontrak FROZEN P5:

1. **TASK-P5-006 Guided Challenges** — FROZEN P5 secara eksplisit *tidak* mengklaim guided
   challenge panel, validator, atau progres kurikulum (`state-inventory.md` §7). Card `[UI]`
   P5-006 tidak boleh mengimprovisasi panel, copy, state, atau validator.
2. **TASK-P5-007 Right/Full outer join** — inspector join FROZEN hanya mengenal `Inner` dan
   `Left` (`docs/design/workspace/wireframes.html` WF-04; `JoinKind` saat ini `inner, left`).
   Menambah dua kind tanpa addendum akan melanggar C1/C2 dan membuat copy/diagnostics dikarang
   di kode.

Addendum ini kecil dan **tidak mendesain ulang** shell P4/P5:

- **Tidak ada region baru yang permanen.** Panel challenges adalah **tray bawah in-flow** yang
  bisa ditutup; saat tertutup tidak ada satu piksel pun yang berubah dari FROZEN.
- **Tidak ada perubahan pada toolbar 1100×700.** Entry point ada di header **Flow Outline**
  (ikon bendera 24×24) dan menu bar `Learn ▸ Guided challenges…` (`⌘⇧G`).
- **Inner/left join tidak berubah** — baik label, copy, urutan statistik, maupun footer. Yang
  bertambah hanya dua opsi selector dan blok copy/diagnostics khusus `Right`/`Full`.
- **Tidak ada token baru.** Semua warna/tipe/spasi dari `docs/design/tokens.md`; status chip
  memakai pasangan teks-di-surface yang sudah diukur AA, bukan tint baru.

## 2. Artefak & cara review

| File | Isi | Status |
|---|---|---|
| `README.md` | Scope, keputusan, ringkasan, open questions, yang tidak diklaim | Review |
| `challenge-content.md` | 3 challenge kurasi: objective, dataset, expected outcome, validator checks (output, bukan klik), hints, reset | Review |
| `join-selector.md` | Selector 4 kind, copy/diagnostics right/full, nullability, ordering, schema v5 notes; inner/left unchanged | Review |
| `flow-copy.md` | Lifecycle challenge + join, copy deck English, announcement | Review |
| `wireframes.html` | Frame full 1280×820 + 1100×700 + crop: GC-01…GC-14, J-01…J-08; light/dark | Review |
| `prototype.html` | Prototype interaktif: challenge empty/loading/ready/running/pass/fail/cancelled/reset/hints; join selector 4 kind; theme + 1280/1100 | Review |
| `state-inventory.md` | Matriks state GC-01…GC-19 + J-01…J-16, trigger, aksi, source kontrak, traceability ke bukti | Review |
| `a11y-keyboard.md` | Focus order, key map, label/value, announcement, target, kontras yang diukur ulang | Review |
| `review-checklist.md` | Keputusan G/J, rubrik reviewer independen §7, bukti yang wajib saat `[UI]` | Review |

**Cara review yang disarankan**

1. Buka `wireframes.html`; baca tabel frame di atas; periksa setiap state GC/J terhadap
   `state-inventory.md` (state yang diklaim harus punya frame/crop atau referensi FROZEN yang
   eksplisit).
2. Buka `prototype.html`; mulai challenge 1, lihat loading → ready → check → pass/fail, buka
   hints, reset, collapse, close; lalu tab **Join selector** dan ganti Inner → Left → Right →
   Full sambil memeriksa copy/diagnostics. Coba toggle tema dan 1280/1100.
3. Baca `challenge-content.md` dan `join-selector.md`; cocokkan angka dengan fixture Phase 0
   (lihat §4) dan semantik engine (`docs/phase-5/p5-001-aggregate.md`,
   `docs/phase-5/p5-002-unpivot.md`, `Sources/Execution/OperationExecutor.swift`).
4. Baca `a11y-keyboard.md`; tab melalui panel tanpa mouse; cek tidak ada focus trap.
5. Tulis temuan di file review terpisah pada sesi berikutnya (S2), **jangan edit artefak ini**.
   Owner visual sign-off → entri FROZEN addendum (dibuat S2/owner, bukan addendum ini) →
   card `[UI]` P5-006/P5-007 dibuka.

## 3. Keputusan addendum (ringkas)

| # | Keputusan | Alasan / acuan |
|---|---|---|
| G1 | Panel challenges = **tray bawah in-flow** yang menutup/membuka, bukan overlay/modal; tinggi tertutup 32 px, expanded maks. 40% tinggi window dengan scroll internal | FROZEN P5-D4 (in-flow, bukan modal); 1100×700 |
| G2 | Entry: ikon bendera 24×24 di header **Flow Outline** + menu bar `Learn ▸ Guided challenges…` (`⌘⇧G`); toolbar tidak berubah | Toolbar 1100×700 sudah penuh (FROZEN N-14); entry tetap ada saat sidebar collapse lewat menu/shortcut |
| G3 | Satu challenge aktif per sesi; `Start`/`Reset` mengganti flow **sebagai satu langkah undo**, dengan dialog konfirmasi **`Replace the current flow?`** (CROP-GC19) bila flow berisi konten | Tidak ada data-loss diam-diam; P4 undo tersedia |
| G4 | Validator menilai **hasil (ExecutionTable + column specs)**, bukan urutan node/klik; target = node non-input terpilih yang punya hasil selesai, fallback ke satu-satunya terminal node | Spek §7.3 “output correctness, not merely whether a user clicked…” |
| G5 | Check memakai **snapshot epoch**; bila hasil berubah saat check berjalan, hasil check dibuang dan state menjadi `Result changed — check again`, bukan pass/fail palsu | Menghindari klaim correctness pada hasil yang sudah berganti |
| G6 | Hints = 3 tingkat, session-only, satu per klik, tanpa timer, tidak auto-reveal saat gagal; hint terakhir boleh menyebut operasi, bukan konfigurasi persis | Spek §7.3 progressive disclosure; anti-kebisingan |
| G7 | State minimum: empty/loading/ready/running/passed/not-yet/cancelled + load error, result changed, collapsed, start confirmation, reset confirmation | Requirement card + kejujuran state |
| G8 | Join selector = segmented 4 opsi `Inner / Left / Right / Full`; **inner/left label, copy, urutan statistik, footer tidak berubah** | “inner/left tidak berubah” |
| G9 | `Right` menambah baris right-only dengan left columns NULL; `Full` menambah kedua sisi; semua kolom output yang relevan menjadi nullable; `_right` collision & duplicate-key warning tidak berubah | Semantik §4.5 + FROZEN W6 |
| G10 | Diagnostics right/full memakai counter yang sudah ada; `Matched right` **diturunkan** (`rightRows − unmatchedRightRows`) agar tidak perlu field engine baru; `Matched left` juga tersedia dari `leftRows − unmatchedLeftRows` | Tidak ada kontrak engine baru yang dikarang |
| G11 | Perubahan join kind = **draft staged** (Preview → Apply → Run); tidak auto-run; kind `right/full` persisted → schema v5 (dikerjakan P5-007, bukan addendum ini) | Workspace W2; schema gate §S5 |
| G12 | Copy English; istilah engine (`NULL`, `stale`, `exact`) dipertahankan; tidak ada copy Indonesia di UI | FROZEN D17 |
| G13 | **Q1 netral:** frame challenge memakai node Aggregate/Unpivot dengan bar `text-secondary` + label; tidak ada `--prop-*`/hex baru | FROZEN P5-D3; C5 |
| G14 | Kontras: status chip diletakkan di `surface` (tanpa tint) agar memakai pasangan `success-text`/`warning-text`/`accent-text` yang sudah terukur; tint hanya pada banner warning (5.64/7.64) dan `accent-muted` (4.97/5.02) | Tidak ada klaim AA baru yang tidak diukur |
| G15 | Header punya **Change** untuk memilih challenge lain tanpa menutup panel; progress/hints challenge aktif dibersihkan dengan announcement, flow tidak dihapus | Menghindari jebakan “satu challenge selamanya”; tetap non-blocking |

**Tipografi:** hanya ukuran FROZEN 11 (caption), 12 (mono), 13 (body/section), 16 (title); 20 dipakai hanya untuk judul halaman HTML (seperti artefak FROZEN), bukan UI produk. Tidak ada ukuran 9/10/10.5/11.5/14/15.

## 4. Angka & provenance (C4 — bukan angka karangan)

| Challenge | Dataset | Angka yang dipakai | Provenance |
|---|---|---|---|
| 1 — Clean the retail orders | `spikes/fixtures/dirty.csv` | 20.000 baris × 5 kolom → **19.024** baris (976 duplikat `id` dibuang, keep-first); `category` apple 14.336 / banana 4.688; **6.394** tanggal NULL; **1.938** `num` NULL; non-NULL `num` 17.086, total **849.040,38** | Dihitung ulang dari file fixture Phase 0 (bukan estimasi). File ada di repo, tidak diubah |
| 2 — Match orders to customers | `SnapshotFixture` 400-baris (`orders.csv` 400×12) + `customers.csv` 180×8 | 400 baris kiri, 180 kanan → left join **400 × 19**; matched **153**; unmatched left **247**; right-only **27**; inner 153; full 427; 0 duplicate key groups | Dibangkitkan oleh generator fixture Phase 0 dengan `orderRows: 400`; dihitung dari aturan generator (`customer_id = 5000 + (i×13) mod 480`) |
| 3 — Monthly expenses | `monthly_expenses.csv` **belum ada di Phase 0** — 12×14 design-only (12 bulan) | Unpivot 12 kolom → **144 × 5**; aggregate by month → **12 × 3**; total per bulan 7.197,87 … 7.752,08; grand total **76.458,22** | **Design data**, bukan fixture Phase 0. Lihat Q-C1: P5-006 butuh fixture data-only 12×14 atau re-scope. Prototipe menyebut “design data, not an engine run” |

**Raw numbers C1 (dihitung dengan dedupe keep-first):**

```text
rows in / out:        20.000 → 19.024
unique ids:           19.024
duplicates removed:   976
category:             apple 14.336 · banana 4.688
NULL date:            6.394
NULL num:             1.938  (token "N/A")
non-NULL num:         17.086 · sum 849.040,38
```

**Raw numbers C3 (design data):**

```text
month       sum_amount   count_amount
jan_2025     7.197,87         12
feb_2025     6.336,80         12
mar_2025     5.855,60         12
apr_2025     6.612,44         12
may_2025     5.173,99         12
jun_2025     6.527,40         12
jul_2025     6.791,99         12
aug_2025     6.777,22         12
sep_2025     4.848,54         12
oct_2025     5.389,59         12
nov_2025     7.194,70         12
dec_2025     7.752,08         12
grand total  76.458,22        144
```

## 5. Ringkasan rekomendasi (untuk reviewer)

1. **Challenge panel**: satu challenge aktif, tray bawah 32 px collapsed / ±228 px expanded (±323 px saat daftar check hasil ditampilkan, tetap ≤40% dari 820 px),
   header dengan status + hints + reset + close, body tiga kolom (Objective / Expected outcome &
   checks / Hints) di 1280, dua kolom + hints full-width di 1100. Empty state memuat 3 challenge
   sebagai baris ringkas, bukan kartu besar.
2. **Validator**: deklaratif, output-only. `Check result` menampilkan target node dan counts
   sebelum berjalan. Pass/fail adalah daftar `expected → actual` per check, bukan skor samar.
   Tidak pernah Apply/Run; tidak pernah mengubah graph.
3. **Non-blocking**: tidak ada overlay, tidak ada `accessibilityViewIsModal`, tidak ada focus
   trap; workspace tetap bisa dikonfigurasi saat check berjalan (panel hanya memblokir tombol
   Check-nya sendiri). Collapse/close kapan pun; entry flag tetap terlihat.
4. **Join**: empat segmen; `Full` adalah label pendek untuk “full outer”. Right/full menambah
   satu baris penjelasan semantik + nullability; grid statistik right/full menampilkan
   `Matched left` dan `Matched right`; inner/left tetap persis FROZEN.
**Catatan ukuran:** “1280×820” dan “1100×700” adalah ukuran **frame aplikasi** di artefak, bukan viewport halaman HTML; halaman viewer menambahkan header dokumen di atas frame. Pengukuran layout dilakukan pada `.frame`/`.app`, bukan `document.scrollWidth` halaman.

5. **Q1 tetap netral**: challenge C3 menampilkan Unpivot/Aggregate dengan bar dan ikon netral
   `text-secondary`, label “Unpivot”/“Aggregate”; tidak ada warna proposal, tidak ada
   perubahan `tokens.md`.

## 6. Open questions untuk reviewer/owner

| # | Pertanyaan | Rekomendasi addendum | Dampak bila ditunda |
|---|---|---|---|
| Q-C1 | **Dataset challenge 3 tidak ada di Phase 0.** `wide.csv` adalah `id + col_1…col_99`, bukan bulan; tidak ada file monthly expenses. | Tambah fixture data-only `monthly_expenses.csv` 12×14 (bukan perubahan engine/Operation) **atau** re-scope challenge 3 memakai `wide.csv` dengan narasi “wide metrics” yang jujur. Jangan mengklaim Phase 0 untuk data yang dikarang. | P5-006 tidak bisa memenuhi “data dari fixture Phase 0” untuk challenge 3; validator dan copy C3 hanya prototipe |
| Q-C2 | **Start/Reset mengganti flow saat ini** (satu langkah undo, konfirmasi bila ada konten). Apakah ini dapat diterima, atau challenge harus memakai dokumen sesi terpisah? | Ganti flow + undo + konfirmasi; dokumen terpisah terlalu besar untuk P5-006 dan menambah state save/open | Risiko kehilangan pekerjaan bila undo tidak tersedia/typo; keputusan arsitektur sesi |
| Q-C3 | **Target validator**: node non-input terpilih dengan hasil selesai, fallback terminal node. Apakah “selected result” cukup adil, atau harus selalu terminal/output node? | Selected non-input result + label target yang jelas; fallback terminal bila tidak ada seleksi | Validator bisa menilai node antara yang kebetulan cocok; review harus memutuskan |
| Q-C4 | **Entry point** di header Flow Outline + menu bar, bukan toolbar. Apakah discoverability cukup tanpa ikon toolbar? | Ya, dengan tooltip + menu + shortcut `⌘⇧G`; toolbar tidak boleh overflow | Pengguna mungkin tidak menemukan panel; alternatif menambah ikon toolbar perlu ukur ulang 1100 |
| Q-C5 | **Urutan output right/full** (left-driven matched/unmatched-left, lalu right-only sesuai urutan input kanan) belum final di engine. | Kontrak UI menampilkan urutan yang diberikan engine; usulkan urutan deterministik di atas ke P5-007 | Preview/export right/full tidak deterministik; gate P5 bisa menolak |
| Q-C6 | **Label `Full` vs `Full outer`** di segmen 4 opsi (280 px). | `Full` di segmen, `Full outer` di kind line/helper/AX label | Copy tidak konsisten; 4 opsi bisa sempit di 1100 |
| Q-C7 | **Alert untuk Reset/Start** (native di `[UI]`; mock `alertdialog` di prototipe; user-invoked, bukan overlay panel). Apakah alert modal dapat diterima? | Ya; alternatif inline “Reset?”/“Start?” menambah state dan risiko salah klik | Reviewer bisa menilai modal bertentangan dengan “non-blocking”; perlu keputusan |
| Q-C8 | **Right/full nullability di schema output**: semua kolom kiri (right) / semua kolom (full) menjadi nullable. Apakah ini perlu terlihat di Preview/Export atau cukup helper join? | Cukup helper + NULL di Preview; export schema mengikuti engine | Salah tafsir “kolom ini selalu ada” saat export |
| Q-C9 | **Progres challenge session-only** (tidak disimpan ke project) dan **tidak menyalakan Learner Mode**. | Session-only; Learner Mode independen | Progres hilang saat restart; expert tidak terganggu |
| Q-C10 | **Schema v5**: apakah membuka project v4 lalu memilih right/full harus menampilkan notice “project will be saved as v5”? | Tidak; save/open existing menangani migrasi + backup; UI tidak menambah modal | Pengguna tidak tahu format berubah; gate P5-007 memutuskan |
| Q-C11 | **Kontras status `Not yet`**: addendum memakai `warning-text` di `surface` (6.22/9.64) + ikon + teks, bukan `error-text`. | Warning, bukan error: gagal check bukan error aplikasi dan tidak memblokir edit | Reviewer bisa meminta merah/error; keputusan visual owner |
| Q-C12 | **`Matched right` diturunkan** dari `rightRows − unmatchedRightRows`; apakah reviewer menerima nilai turunan sebagai exact? | Ya, exact dari counter engine; tidak menambah field `JoinDiagnostics` | Jika tidak, P5-007 perlu field baru + tes |
| Q-J1 | **Kolom `_right` untuk full join**: baris right-only memiliki kolom kiri NULL; apakah collision naming tetap `_right` dan key kanan tetap dibuang? | Ya, persis FROZEN W6; tidak ada aturan baru | Nama kolom berubah antar kind → export/parity rusak |

## 7. Yang **tidak** diklaim

- FROZEN, owner sign-off, ratifikasi Q1, atau persetujuan Q-C1…Q-J1.
- Implementasi UI/engine, validator nyata, fixture `monthly_expenses.csv`, schema v5, migrasi,
  atau tes.
- Angka engine untuk challenge 3 (design data) atau hasil run nyata di prototipe.
- Bukti a11y native (AX audit, VoiceOver, kontras alat ukur) — addendum hanya rencana; bukti
  wajib saat `[UI]` P5-006/P5-007.
- Perubahan pada `Sources/`, `Tests/`, `tokens.md`, `FROZEN.md`, atau artefak FROZEN lain.

## 8. Batas sesi (disiplin mode)

Sesi ini **desain**, bukan coding. Tidak ada `swift build`/`swift test` yang diperlukan untuk
membuktikan artefak; yang diverifikasi adalah: file hanya di `docs/design/p5/addendum/`,
HTML self-contained, token hanya dari `tokens.md`, angka C1/C2 dapat dihitung ulang dari fixture,
dan tidak ada klaim FROZEN. Commit hanya artefak addendum.
