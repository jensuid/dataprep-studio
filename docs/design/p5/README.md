# Design Spike — Learning & Aggregate/Unpivot (P5)

> **Card:** TASK-P5-DESIGN · **Status: FROZEN — owner visual sign-off 2026-12-03.** Review r4 PASS-WITH-CAVEATS; Q1 warna/ikon
> node diputuskan **NETRAL SEMENTARA** (proposal pending, `tokens.md` tidak diubah). Entri FROZEN:
> `docs/design/FROZEN.md` §P5. Card `[UI]` P5-004/P5-005 dibuka; bukti implementasi tetap wajib. Card `[UI]` TASK-P5-004 dan
> P5-005 tetap **tertutup** (C1) sampai review §7 selesai dan owner menandatangani FROZEN.
> Respons per temuan: `design-review-round1-response.md`.
> **Baseline:** commit `7bb0af9` (P5-001 aggregate engine, schema v3); P5-002 unpivot engine landed at
> `3fa6c7e` (schema v4, verify 407/407) during this spike's parallel card.
> **Integrasi root 2026-12-03:** `prototype.html` dilengkapi setelah agent desain berhenti; angka kolom
> Unpivot dikoreksi `5 → 4` menjadi `5 → 5` karena engine mempertahankan kolom identifier `count`.
> **Basis kontrak:** Spek §3.1–§3.8, §4.7, §7.1–§7.3, §13 Phase 5; Design Foundation FROZEN
> (`docs/design/tokens.md`, `docs/design/FROZEN.md`); Explore + Workspace FROZEN
> (`docs/design/explore/`, `docs/design/workspace/`); kontrak engine `docs/phase-5/p5-001-aggregate.md`.
> **Non-goals:** implementasi UI/engine, Pivot, guided challenge UI, expression language, token baru,
> klaim FROZEN.

---

## 1. Problem frame

P5 menambah dua hal yang berbeda sifatnya ke Workspace yang sudah FROZEN:

1. **Dua operasi reshape struktural** — Aggregate (baris → grup) dan Unpivot (kolom → baris).
   Keduanya mengubah **jumlah baris dan/atau jumlah kolom** secara drastis, dan keduanya punya
   keputusan semantik yang tidak terlihat dari form: bagaimana NULL dihitung, bagaimana nama/tipe
   output dibentuk, apa yang terjadi saat tipe kolom bentrok. Analis tidak boleh menebak.
2. **Lapisan belajar opsional** (Learner Mode §7.3) — concept card + quality hint yang menjelaskan
   operasi/peringatan saat itu. Lapisan ini harus berguna bagi pemula tanpa menjadi gangguan,
   pop-up, atau pelajaran wajib bagi expert.

Tegangan desain yang harus diselesaikan spike ini:

| Tegangan | Kalau salah satu ekstrem dipilih |
|---|---|
| Belajar dekat kontrol vs tidak menggeser/menutupi kontrol | Card inline selalu terbuka → form terdorong; card mengambang → menutupi field/CTA |
| Hint kontekstual vs kebisingan | Setiap peringatan jadi banner → analis mengabaikan semuanya |
| Kejujuran hasil vs kepadatan inspector 320 px | Semua aturan NULL ditulis di form → form tidak terbaca; disembunyikan → salah tafsir |
| Konsistensi FROZEN vs kebutuhan node kind baru | Warna node aggregate/unpivot dikarang seolah FROZEN → melanggar C5 |

**Prinsip yang dipakai:** form tetap sumber konfigurasi; penjelasan adalah lapisan yang bisa
ditutup dan dibuka lagi; setiap angka sebelum→sesudah berasal dari preview nyata, bukan estimasi;
tidak ada warna/ikon node baru yang diklaim FROZEN — semuanya proposal yang menunggu owner.

## 2. Jobs to be done

| # | Job | Keberhasilan |
|---|---|---|
| J1 | "Saat saya butuh ringkasan per grup, saya ingin memilih Group By dan measure tanpa menebak cara NULL dihitung, supaya angka saya cocok dengan definisi bisnis." | Form + ringkasan null semantics + preview 7,992 → 9 baris; `count(*)` vs `count(col)` terlihat berbeda. |
| J2 | "Saat saya butuh bentuk long untuk chart/export, saya ingin memilih kolom yang jadi baris dan tahu apa yang terjadi bila tipenya bentrok, supaya tidak ada nilai hilang diam-diam." | Daftar kolom + name/value + warning tipe bentrok + fallback string eksplisit. |
| J3 | "Saat saya menemui operasi/peringatan yang tidak saya pahami, saya ingin penjelasan singkat di tempat saya bekerja, dan bisa menutupnya permanen tanpa kehilangan akses." | Concept card + hint: dismiss, reopen dari header, tidak memblokir Apply/Run. |
| J4 | "Sebagai expert, saya tidak ingin pelajaran muncul terus." | Learner Mode bisa dimatikan; hint tetap tersedia di Diagnostics; tidak ada modal wajib. |
| J5 | "Saat saya mengubah konfigurasi, saya ingin tahu dampaknya sebelum commit." | Staged draft → Preview changes (tidak commit) → Apply (stale) → Run; before/after + sample. |

## 3. Tiga arah desain (ringkas)

Detail, trade-off, dan skor di `directions.md`.

| Arah | Inti | Putusan |
|---|---|---|
| **A — Inline coach (rekomendasi)** | Concept card = disclosure inline di atas Config (collapsed default, in-flow), quality hint = banner inline di bawah header; reopen lewat tombol **Learn** di header inspector + toggle Learner Mode di toolbar. Tidak ada overlay, tidak ada focus-steal. | **Dipilih** — paling dekat ke kontrol, tetap bisa ditutup, dan tidak pernah menutupi CTA. Biayanya satu baris tinggi saat collapsed. |
| B — Learn tab | Tab keempat "Learn" berisi concept card + digest hint; Config tidak tersentuh. | Tidak dipilih — nol reflow, tetapi penjelasan terpisah satu klik dari field yang dijelaskan; 4 tab di 320 px sempit. |
| C — Sidebar Learning panel | Panel belajar permanen di sidebar kiri (spesifikasi §3.1 menyebut opsional) + hint chip di inspector. | Tidak dipilih — sidebar 240 px sudah memuat Data Sources + Flow Outline; di 1100×700 menjadi tiga daftar yang bersaing, dan card jauh dari kontrol. |

**Rekomendasi: Arah A**, dengan dua pinjaman:
1. Dari B: **Learn more** membuka sheet referensi (bukan menambah tab), sehingga teks panjang tidak
   memakan inspector.
2. Dari C: **toolbar Learner Mode toggle** (`aria-pressed`) sebagai saklar global; saat off, card dan
   hint disembunyikan tetapi tombol **Learn** di header tetap ada (reopen path permanen).

## 4. Rekomendasi utama (yang harus dibaca reviewer)

1. **Aggregate inspector** — urutan: header → hint slot → tab Config/Preview/Diagnostics →
   **Group by** (daftar kolom, tambah/hapus/urut) → **Measures** (function + column + output name) →
   ringkasan **Output columns** (nama + tipe + suffix tabrakan) → **Null semantics** (disclosure,
   teks persis kontrak engine) → validasi → ringkasan run terakhir → footer Revert/Preview/Apply.
2. **Unpivot inspector** — **Columns to rows** (search + multi-select + Select all/Clear, daftar
   panjang scroll) → **Name column** / **Value column** (default `name`/`value`) → **Kept columns**
   (read-only) → **Value type** (computed; warning bila bentrok → string fallback) → output preview
   count → footer.
3. **Null copy** memakai kalimat kontrak P5-001, bukan parafrase: `count(*)` menghitung semua baris;
   `count(column)` hanya non-NULL; `count distinct` mengabaikan NULL; `sum/avg/min/max` mengabaikan
   NULL dan menghasilkan **NULL** (bukan 0) bila tidak ada nilai; NULL adalah group key tersendiri.
4. **Nama output** deterministik: `count` untuk `count(*)`, `<prefix>_<column>` untuk lainnya
   (`count_total`, `sum_total`, `avg_total`, `min_when`, `max_qty`), suffix `_2`, `_3`, … saat
   tabrakan. Inspector menampilkan nama final **sebelum** Apply.
5. **Tipe bentrok unpivot** = warning + **seluruh kolom `value` menjadi string** (tidak ada cast
   lossy per sel), dengan daftar tipe sumber. Ini proposal yang butuh ratifikasi engine P5-002.
6. **Concept card** = 5 bagian §7.3 (what/why/before-after/caution/Learn more), English, ≤ 90 kata
   untuk what+why, caution selalu menyebut NULL atau tipe. Dismiss tersimpan per session/project,
   reopen dari tombol **Learn** (header) atau menu Learner Mode.
7. **Quality hint** = satu baris + evidence basis (`exact`/`sampled`) + `Show details` + `Dismiss`.
   Dismiss tidak menghapus warning dari badge/Diagnostics; hint muncul lagi hanya untuk warning baru
   atau saat diminta. Tidak ada hint yang hilang karena waktu.
8. **Tidak ada node color/icon FROZEN baru.** Proposal (PENDING) ada di `token-mapping.md` §6:
   Aggregate `sum` + slate `#4F6D8C`/`#8FB0CC`; Unpivot `rectangle.split.3x1` +
   plum `#9A4D8F`/`#C98BBF` (kontras non-teks ≥ 3:1 terukur). Nama simbol wajib diverifikasi A1 saat
   implementasi.

## 5. Prioritas (untuk `[UI]` P5-004/P5-005)

| Prioritas | Isi | Alasan |
|---|---|---|
| **P0** | Aggregate config valid + preview/apply/run; Unpivot config valid + preview/apply/run; sebelum→sesudah; validation error; concept card collapsed/expanded; hint warning sederhana; keyboard path inti; 1280×820 + 1100×700 | Golden path + keselamatan hasil |
| **P1** | Null group keys; all-NULL measure; tipe bentrok unpivot; daftar kolom panjang; stale; disabled/bypass; dismiss/reopen; dark theme; VoiceOver announcement | Kejujuran + aksesibilitas |
| **P2** | Empty input; missing column setelah upstream berubah; name collision; Learn more sheet; Reduce Motion; empty selection states | Edge/polish (tetap diimplementasi; bukti boleh selektif) |

## 6. Keputusan yang butuh owner (open questions)

| # | Pertanyaan | Rekomendasi spike | Dampak bila ditunda |
|---|---|---|---|
| Q1 | Warna + SF Symbol node `aggregate`/`unpivot` (mapping 11 NodeKind FROZEN) | Proposal §6 token-mapping; jangan update `tokens.md` sebelum owner setuju | P5-005 tidak bisa render node baru secara konsisten; sementara pakai netral + label |
| Q2 | Copy null semantics: pakai kalimat engine apa adanya atau versi lebih pendek? | Pakai kalimat engine (5 butir) di disclosure, 1 baris ringkas di form | Salah tafsir `count(*)` vs `count(col)` |
| Q3 | Default nama output & resolusi tabrakan | `count`/`sum_total`/… + suffix `_2` (sesuai P5-001), tampil sebelum Apply | Nama berubah setelah Apply → membingungkan |
| Q4 | Kebijakan tipe bentrok Unpivot | Seluruh `value` → string + warning `unpivot.mixedTypes`; tanpa cast lossy; Apply enabled. **Engine P5-002 sudah mengimplementasikan ini** | Tinggal ratifikasi copy di FROZEN |
| Q5 | Apakah `_source` (provenance) kolom default Unpivot ditampilkan? | Tidak; `name` adalah provenance kolom dan engine P5-002 **tidak** menambah `_source` | Duplikasi nama/provenance; provenance baris tambahan = keputusan owner terpisah |
| Q6 | Learner Mode default on/off untuk instalasi baru | **Off**; toolbar toggle; concept card tetap bisa dibuka via Learn | Expert terganggu / pemula tidak menemukan |
| Q7 | Persistensi dismiss (session vs project) | Session; project persistence menyusul bila P5-003 menyimpan progres | Dismiss hilang saat restart (dapat diterima) |
| Q8 | Concept card collapsed vs expanded saat pertama kali operation dipilih | Collapsed (satu baris) + badge "New"; user membuka | Reflow tak terduga / pelajaran terlewat |
| Q9 | Label `Group By` vs `Group by` dan `name`/`value` casing | Sentence case di UI: "Group by", "Name column", "Value column" | Inkonsistensi copy |
| Q10 | Apakah hint boleh muncul saat node stale (bukan warning kualitas)? | Ya, satu hint stale; tidak dihitung sebagai quality hint | Dua sumber kebenaran status |

Q1 wajib sebelum `[UI]` P5-005 menyentuh rendering node. Q4/Q5 sudah diimplementasikan engine P5-002
(migrasi v4) dan tinggal diratifikasi owner bersama FROZEN; sisanya dapat diratifikasi bersamaan.

## 7. Artefak & cara review

| File | Isi | Status |
|---|---|---|
| `README.md` | Problem frame, JTBD, ringkasan 3 arah, rekomendasi, prioritas, open questions | Review |
| `directions.md` | 3 arah lengkap + trade-off + skor + konsekuensi | Review |
| `flow.md` | Flow map, golden path, cabang state, lifecycle concept card/hint, copy deck | Review |
| `wireframes.html` | 15 frame low-fi (aggregate, unpivot, learning, 1100×700, dark) | Review |
| `state-crops.html` | 18 crop state tambahan (ST-02/06/10/11/13/14/17/18/19/21/22/25/30/31/33/37/41/44) | Review |
| `prototype.html` | Hi-fi golden path 4 layar (Aggregate config/preview, Unpivot config/result); fixture `orders.csv`; light+dark toggle | Review |
| `state-inventory.md` | Matriks state (ST-01…ST-44) + trigger + aksi + source kontrak | Review |
| `token-mapping.md` | Elemen → token FROZEN; proposal warna/ikon node (PENDING) | Review |
| `prototype-hooks.md` | ID/hook → view/model/engine call | Review |
| `a11y-keyboard.md` | Focus order, label/value, announcement, target, key map | Review |
| `review-checklist.md` | D1–D19, copy, prioritas, rubrik reviewer independen §7, bukti `[UI]` | **Revisi 4** |
| `design-review-round1.md` | Laporan reviewer independen §7 round 1 (FAIL 5B/8M/4M) | **Remediasi** |
| `design-review-round1-response.md` | Respons R-01…R-17 + R2/R3/R4 + bukti revisi 1–4 | **Siap owner sign-off** |
| `design-review-round2.md` | Laporan reviewer independen round 2 (FAIL 2B/2M/2m) | **Remediasi** |
| `design-review-round3.md` | Laporan reviewer independen round 3 (FAIL 1B/2M/1m+3m) | **Remediasi** |
| `design-review-round4.md` | Laporan reviewer independen round 4 (PASS-WITH-CAVEATS) | **Siap owner sign-off** |

**Cara review (disarankan):**
1. Buka `wireframes.html` — toggle tema; baca tabel state di atas; periksa setiap frame terhadap
   `state-inventory.md` (state yang diklaim harus punya frame/crop).
2. Buka `prototype.html` — ikuti 4 layar golden path; coba toggle tema, buka/tutup concept card,
   dismiss hint lalu reopen, dan cek `Preview changes → Apply`.
3. Baca `review-checklist.md` §1–§5 dan `a11y-keyboard.md`; nilai dengan rubrik §7.
4. Tulis temuan di file review terpisah (bukan mengedit artefak) → respons → owner visual sign-off.

**Yang diminta dari reviewer independen:** bukan selera, tetapi bukti: token hanya dari
`tokens.md`; tidak ada overlay yang menutupi kontrol; setiap state punya trigger nyata; copy null
dan tipe sesuai kontrak engine; semua aksi punya jalur keyboard; klaim kontras diukur.

## 8. Batas & basis

- **Dibaca/dipakai:** `docs/EXECUTION_PROTOCOL.md` §4a (C1/C2/C5/C6/C7), `docs/design/README.md`,
  `tokens.md`, `FROZEN.md`, `shell.html`, spike Explore + Workspace, Spek §3/§4.7/§7, dan kontrak
  engine P5-001.
- **Tidak diubah:** `Sources/`, `Tests/`, `Package.swift`, `scripts/`, `docs/implementation/`,
  `docs/handoff/`, `docs/phase-5/`, `docs/design/tokens.md`, `docs/design/FROZEN.md`.
  Hanya `docs/design/p5/` yang dibuat.
- **Data dummy (C4):** `orders.csv` dari `SnapshotFixture` — 8.000 baris ditulis, 7.992 diimpor
  (8 baris malformed di-skip oleh kebijakan `skip`), 12 kolom. Angka agregat di prototipe dihitung
  dari fixture yang sama: Group by `channel` + `status` → 9 grup, `count` total 7.992,
  `sum_total` 1.328.748,30 untuk grup pertama, `avg_total` 830,99. Tidak ada lorem ipsum.
- **Engine:** P5-002 sudah landed (`3fa6c7e`, unpivot + schema v4, verify 407/407). Kontrak unpivot
  final: string fallback + warning `unpivot.mixedTypes`, `nameColumn` = provenance, tanpa `_source`,
  dan semua kolom tidak terpilih dipertahankan. Prototipe tetap memakai data statis, bukan engine run.

## 9. Risiko & caveat

| Risiko | Mitigasi |
|---|---|
| Concept card memakan tinggi inspector 320×820 | Collapsed default satu baris; expanded maksimal 40% tinggi lalu scroll internal; tidak pernah overlay; Learner Mode off menyembunyikan card |
| Hint menjadi kebisingan | Hanya satu hint aktif per node; dismissal persisten; hint baru hanya untuk warning baru; detail lengkap tetap di Diagnostics |
| Daftar 12+ kolom di Unpivot memakan ruang | Search + Select all/Clear + daftar scroll maksimal 8 baris; kolom terpilih diringkas di atas |
| Tipe bentrok disalahpahami sebagai error | Copy menyebut "stored as string" + daftar tipe + link ke Diagnostics; Apply tetap enabled (safe fallback), bukan blocked |
| Aggregate null semantics disalahpahami | Kalimat kontrak ditampilkan di form; contoh angka nyata; `count(*)` dan `count(col)` punya label berbeda, bukan ikon sama |
| Warna node proposal dianggap FROZEN | Semua di `token-mapping.md` §6 berlabel **PENDING FROZEN**; prototipe memakai variabel `--proposal-*`, bukan `--node-*`; `tokens.md`/`FROZEN.md` tidak disentuh |
| Angka prototipe dikira hasil engine | Footer prototipe menyebut "static design data computed from the orders.csv fixture; not an engine run" |
