# P5 Design Spike — Independent Review Round 4

> **Reviewer:** `p5-review4` (agent terpisah; §7 `docs/EXECUTION_PROTOCOL.md`) · **Tanggal:** 2026-12-03
> (Asia/Jakarta) · **Baseline review:** commit `80e8e08` (revisi 3 P5-DESIGN).
> **Scope:** delta `docs/design/p5/` terhadap round 3 + regresi artefak; kontrak
> `docs/phase-5/p5-001-aggregate.md`, `p5-002-unpivot.md`, `docs/design/tokens.md`,
> `docs/design/FROZEN.md`, `docs/EXECUTION_PROTOCOL.md` §4a/§7.
> **Mode:** read-only. Tidak ada artefak desain, `Sources/`, `Tests/`, `docs/implementation/`,
> `tokens.md`, atau `FROZEN.md` yang diubah. Tidak ada `git add`/commit.
> **Metode:** pembacaan artefak + render/ukur/klik/keyboard headless Chrome (CDP, Chrome 158
> `--headless=new`) pada `prototype.html`, `wireframes.html`, `state-crops.html`; viewport
> 1400×1200 untuk pengukuran umum, plus 1280×820 (prototype) dan 1100×700 (WF-14). Tidak ada
> klaim screenshot/estetika subjektif.
> **Status FROZEN:** tidak ada. Review ini tidak menutup FROZEN; itu keputusan owner.

---

## 1. Verdict

**PASS-WITH-CAVEATS** — semua temuan blocking/major round 3 **tertutup** (R-04, R-07, R-08, R-17,
R3-01, R3-02, R3-03); tidak ada regresi pada node/target/ARIA/layout/token/copy engine. Tiga
**residual minor** ditemukan: dua teks traceability yang masih menyebut WF-01 untuk ST-34
(R4-01), tabel status di README yang masih “Revisi 1 / Siap review 3” (R4-02), dan dokumentasi
tinggi daftar kolom yang masih 224 px sementara WF-09 memakai 250 px (R4-03).

| Severity | Terbuka | ID |
|---|---:|---|
| **blocking** | **0** | — |
| **major** | **0** | — |
| **minor (baru)** | **3** | R4-01, R4-02, R4-03 |

**Kenapa PASS-WITH-CAVEATS, bukan PASS:** substansi desain sudah benar dan terukur; tiga temuan
baru hanya inkonsistensi dokumentasi/metadata yang tidak mengubah mapping state, angka frame,
tipografi, atau perilaku prototype. Tidak ada alasan untuk memblokir FROZEN dari sisi review ini,
tetapi teks-teks tersebut harus diselaraskan sebelum owner menandatangani FROZEN agar reviewer
`[UI]` tidak membaca bukti yang salah.

Tidak ada klaim FROZEN dan tidak ada card `[UI]` yang boleh dibuka. Q1 tetap keputusan owner
(pending, bukan defect).

---

## 2. Status R-04…R-17 + R3-01/R3-02/R3-03

| ID | Sev | Status round 4 | Bukti ringkas |
|---|---|---|---|
| R-04 | B | **CLOSED** | `token-mapping.md:30,60,82` sudah `type/mono` **12**; `.tbl{font-size:12px}` dan `td.num`/`td.null`/`td.empty` mewarisi 12. Render: **0** elemen mono 11 di wireframe, prototype, dan crop. Ukuran produk hanya {16,13,12,11}. §3.1. |
| R-07 | M | **CLOSED** | Index WF-01→ST-01, WF-02→ST-34, WF-08→ST-16; tag frame sama; `state-inventory.md` §8 baris ST-34→WF-02. ST-04/05/07/23/40 → PROTOTYPE; ST-14/17/18 crop ada; 44 state punya target bukti nyata. Residual teks: R4-01. §3.2. |
| R-08 | M | **CLOSED** | WF-01 semua counts `—`; WF-07 semua `0 × 5`; WF-06 Unpivot/Output `—` + `stale` (bukan idle 18×5); `30 × 4` = 0; Apply mempertahankan `18 × 5` + Output stale. §4. |
| R-17 | m | **CLOSED** | WF-09 8 rowline; `clientHeight == scrollHeight == 246`; 8 baris utuh; copy “8 of 12 visible” akurat. Catatan dokumentasi tinggi: R4-03. §5.1. |
| R3-01 | m | **CLOSED** | Buka card Unpivot, fokus `#unCardDismiss`, `Escape`: card tertutup, `document.activeElement.id === 'learnBtn'`, `aria-expanded=false`. §6.1. |
| R3-02 | m | **CLOSED** | Learner ON + hint dismissed: chip tampil hanya di node Unpivot; pindah Aggregate → `hidden=true`; kembali Unpivot → tampil; reopen → hint terlihat dan `aria-pressed` Learner tetap `true`. §6.2. |
| R3-03 | m | **CLOSED** | Header README `:3-4`, `state-inventory.md:7`, `review-checklist.md:3` sudah “REVISI 3 … review round 4”. Residual tabel README: R4-02. §6.3. |

Temuan lama lain: **tidak dibuka ulang**. Tidak ada bukti regresi baru untuk R-01/02/03/05/06/
09/10/11/12/13/14/15/16 atau R2-01/R2-02.

---

## 3. Blocking & major round 3

### 3.1 R-04 — [blocking → CLOSED] Mono 11 sudah nol

**Lokasi yang diperiksa:** `token-mapping.md:30` (Hints chip), `:60` (type chip Group by), `:82`
(selection count); `wireframes.html:185` (`.tbl`), `:189-191` (`td.num`/`td.null`/`td.empty`);
`prototype-hooks.md:63`.

**Hasil:**

- Tiga baris `token-mapping.md` sekarang `type/mono` **12**; tidak ada lagi `mono 11` di
  `token-mapping.md`/`prototype-hooks.md`.
- `.tbl{font-size:12px}`; `td.num`/`td.null`/`td.empty` hanya mengatur `font-family`/warna sehingga
  mewarisi 12 px. Header `.tbl th` tetap caption 11 (bukan mono).
- Render seluruh 15 frame: **0** elemen teks mono 11. Prototype: **0**. 18 crop: **0**.
- Histogram ukuran di dalam frame: `{16:30, 11:540, 13:619, 12:302}`; prototype
  `{16:2, 11:125, 13:60, 12:130}`; crop `{12:83, 13:61, 11:120}` — semua ∈ {16,13,12,11}.
  Satu-satunya ukuran di luar set adalah `20px` pada `h1` dokumen wireframe (doc chrome, di luar
  `.frame`), bukan ukuran produk.
- 54 sel tabel diperiksa: tidak ada `scrollWidth > clientWidth`; kenaikan 11→12 tidak
  memotong angka (`td{overflow:hidden;text-overflow:ellipsis}` tidak aktif).

### 3.2 R-07 — [major → CLOSED] Mapping/tag/index sudah benar

| State | Bukti round 4 | Isi bukti aktual | Verdict |
|---|---|---|---|
| ST-01 empty config | WF-01 | Frame tag `ST-01`; Aggregate/Unpivot/Output `—`, idle; tidak ada `.card` | BENAR |
| ST-34 card collapsed | WF-02 | Frame tag `ST-34`; `.card` collapsed ada di `wireframes.html:454`; form configured | BENAR |
| ST-04 preview clean | PROTOTYPE | `ag-preview`: `7,992 → 9`, `12 → 5`, banner “Preview only”, Output `—` | BENAR |
| ST-05 applied → stale | PROTOTYPE | Setelah Aggregate Apply: Aggregate stale, Unpivot/Output stale | BENAR |
| ST-07 succeeded | PROTOTYPE | Run Aggregate: banner “Run completed”, node `9 × 5 ok`, Output `9 × 5 ok` | BENAR |
| ST-23 preview clean unpivot | PROTOTYPE | `un-result` preview: `18 × 5`, Output `—`, “Preview only” | BENAR |
| ST-40 stale hint | PROTOTYPE | hint “Upstream aggregate is stale…” tampil setelah Apply | BENAR |
| ST-16 disabled bypass | WF-08 | Satu-satunya state tag di WF-08/index; node `7,992 × 12 disabled · bypass` | BENAR |
| ST-14/17/18 | CROP-14/17/18 | Crop ada dan berisi `operation.invalidConfiguration`, `sum_total_2`, `1,240 groups` | BENAR |

- Index `wireframes.html:271-278`: WF-01 `ST-01`, WF-02 `ST-34`, WF-08 `ST-16`; baris bawah
  memindahkan `ST-04/05/07/23/40 → prototype.html`.
- 18 crop ada (`crop-02`…`crop-44`); ST-14/17/18 masing-masing punya crop khusus.
- 44 state ST-01…ST-44 semuanya punya target bukti yang eksis: 15 frame, 18 crop, prototype.
  Satu-satunya pemakaian ganda yang disengaja adalah ST-09 memakai CROP-41 (crop yang sama
  menampilkan warning `Measure 'avg_total' is NULL for every group` untuk ST-09 dan perilaku
  “warning baru menggantikan hint” untuk ST-41); ini sudah dinyatakan di response round 1 dan
  bukan temuan baru.

**Residual (R4-01):** narasi di bawah tabel §8 masih menulis “ST-01/34 memakai WF-01”, dan proof
WF-01 masih menyebut “card collapsed” padahal WF-01 tidak punya `.card`. Tabel dan tag sudah
benar; hanya teks naratif yang tertinggal.

---

## 4. R-08 — [major → CLOSED] Angka node/preview konsisten

Diukur dari DOM per frame (bukan hanya grep):

| Frame | Aggregate | Unpivot | Output | Verdict |
|---|---|---|---|---|
| WF-01 empty config | `—` idle | `—` idle | `—` idle | sesuai “belum punya counts” |
| WF-07 empty input | `0 × 5` succeeded | `0 × 5` idle | `0 × 5` idle | sesuai input 0 baris |
| WF-06 failed config | `9 × 5` failed | `—` **stale** | `—` **stale** | bukan idle `18 × 5` |
| WF-08 disabled | `7,992 × 12` disabled · bypass | `18 × 5` stale | `18 × 5` idle | konsisten bypass + downstream lama |
| WF-05 warning | `15 × 4` warn | `—` idle | `—` warn | satu skenario 15×4 |

- `30 × 4`: **0** di seluruh isi halaman wireframe/prototype/crop (hanya tersisa di dokumen review).
- Apply mempertahankan `18 × 5`: Aggregate Preview → Apply → Unpivot `—` stale; Unpivot Preview →
  `18 × 5` preview/Output `—`; Unpivot Apply → `18 × 5` stale, Output `—` stale. Tidak ada
  penurunan ke `9 × 5`.
- Run Aggregate: `9 × 5 ok`, Output `9 × 5 ok`, banner “Run completed”; Diagnostics tidak
  mereset canvas (R2-01 tetap tertutup).

---

## 5. Minor round 3

### 5.1 R-17 — [minor → CLOSED] 8 baris muat; copy akurat

`wireframes.html:1165` memakai `max-height:250px` (bukan 224/246). Terukur pada container daftar:

- `clientHeight = 246`, `scrollHeight = 246` (tidak ada overflow).
- 8 rowline (`order_id` … `city`); row terakhir berakhir di 242,5 px di dalam box 247,5 px.
- Copy `:1176` “8 of 12 visible” ada dan akurat: 8 dari 12 kolom ditampilkan; 4 sisanya tidak
  dirender di wireframe statis.
- Tidak ada baris terpotong; perbaikan margin/tinggi berhasil.

Catatan dokumentasi: `token-mapping.md:78` dan `a11y-keyboard.md:176` masih menulis “maks. 8 baris
(224 px)”, sedangkan response round 3 menulis 246 dan implementasi 250. Ini R4-03.

### 5.2 R-14 — [minor, CLOSED] Tidak berubah

Kontras masih pada pasangan yang benar: warning tint 5.64/7.64; secondary di muted 5.82/5.34.
Tidak ada regresi.

---

## 6. R3-01/R3-02/R3-03

### 6.1 R3-01 — [minor → CLOSED] Esc mengembalikan fokus ke Learn

Skenario: Learner ON, layar Unpivot, klik `Learn` (card `open`), fokuskan `#unCardDismiss`, kirim
`KeyboardEvent('keydown',{key:'Escape',bubbles:true})`.

Hasil terukur:

- Sebelum: `document.activeElement.id = 'unCardDismiss'`, `#unCard.open = true`,
  `#learnBtn[aria-expanded] = 'true'`.
- Sesudah: `#unCard.open = false`, `aria-expanded = 'false'`, `learnBtn` tidak lagi `.on`, dan
  `document.activeElement.id = 'learnBtn'`. Fokus tidak tertinggal di elemen tersembunyi.
- Handler yang sama berlaku untuk card Aggregate (`agCard`).

### 6.2 R3-02 — [minor → CLOSED] Chip Hints per-node

Skenario: Learner ON → buka Unpivot → `Dismiss` hint → cek chip → pindah Aggregate → kembali
Unpivot → klik chip.

Hasil terukur:

| Langkah | `hintReopen.hidden` | `staleHint.hidden` | Learner `aria-pressed` |
|---|---|---|---|
| Unpivot, hint dismissed | **false** (`Hints (1)`) | true | true |
| Pindah Aggregate | **true** | true | true |
| Kembali Unpivot | **false** | true | true |
| Klik chip (reopen) | **true** | **false** | **true** |

Reopen hanya mengubah `hintDismissed`; tidak menyalakan Learner Mode (tetap `true` karena memang
sedang ON) dan tidak membuka card. Chip juga tidak muncul saat Learner OFF.

### 6.3 R3-03 — [minor → CLOSED] Header status sudah revisi 3/review 4

- `README.md:3-4`: “REVISI 3 — review round 3 FAIL … menunggu review round 4”.
- `state-inventory.md:7`: “REVISI 3 (review round 3 FAIL → remediasi; menunggu review round 4 …)”.
- `review-checklist.md:3`: “REVISI 3 — menunggu review round 4 …”.

Tidak ada lagi header yang menunggu round 2. Residual tabel README (R4-02) bukan header status.

---

## 7. Temuan baru

### R4-01 — [minor] Narasi traceability masih menempatkan ST-34/card di WF-01

**Lokasi:** `state-inventory.md:163` (“ST-01/34 memakai WF-01”); `wireframes.html:374` (proof
WF-01 butir 1: “card collapsed (bukan modal)”).

**Bukti:**

- Tabel §8 baris ST-34 sudah benar (`:150` → WF-02), tag WF-02 `ST-34`, dan WF-02 memang punya
  `.card` collapsed (`wireframes.html:454`).
- Tetapi catatan di bawah tabel masih mengatakan ST-01 **dan ST-34** memakai WF-01. WF-01 tidak
  punya `.card` sama sekali (DOM: `document.querySelector('#wf-01 .card') === null`).
- Proof WF-01 juga masih mengklaim “card collapsed”, padahal frame itu hanya empty config tanpa
  card. Ini persis teks yang round 3 kutip sebagai kontradiksi; tabelnya sudah diperbaiki, teks
  naratifnya belum.

**Dampak:** reviewer/implementer yang membaca narasi §8 atau proof WF-01 dapat mencari bukti
ST-34 di frame yang salah. Tidak mengubah mapping aktual (tabel/tag/index sudah benar), jadi minor.

**Perbaikan:** ubah `:163` menjadi “ST-01 memakai WF-01; ST-34 memakai WF-02”; ubah proof WF-01
butir 1 agar tidak menyebut card collapsed (mis. “Learn adalah reopen path permanen; empty config
tidak menampilkan card”).

### R4-02 — [minor] Tabel artefak README masih berstatus lama

**Lokasi:** `README.md:139` (`review-checklist.md … **Revisi 1**`), `README.md:141`
(`design-review-round1-response.md … **Siap review 3**`).

**Bukti:**

- Header `review-checklist.md:3` sudah “REVISI 3 — menunggu review round 4”, tetapi tabel README
  masih menulis “Revisi 1”.
- Response sekarang memuat bagian Round 3 dan berakhir “BELUM FROZEN sampai review round 4”
  (`design-review-round1-response.md:87-99`), tetapi tabel README masih “Siap review 3” dan
  ringkasannya hanya “R-01…R-17 + R2-01/R2-02 + bukti revisi 1/2” (tidak menyebut R3-01…R3-03).
- Header README sendiri sudah benar; hanya tabel inventaris artefak yang tertinggal.

**Perbaikan:** `review-checklist.md` → “**Revisi 3**”; response → “**Siap review 4** (R-01…R-17,
R2-01/R2-02, R3-01…R3-03)”.

### R4-03 — [minor] Tinggi daftar kolom tidak konsisten (224 vs 246/250)

**Lokasi:** `token-mapping.md:78` (“maks. 8 baris (224 px)”); `a11y-keyboard.md:176` (idem);
`wireframes.html:1165` (`max-height:250px`); `design-review-round1-response.md:94`
(“`max-height:246px`”).

**Bukti terukur:** container WF-09 `max-height: 250px`, `clientHeight = scrollHeight = 246`.
Delapan rowline masing-masing ±30,75 px (28 px + margin 4+4) sehingga 8 baris membutuhkan ±246 px;
kap 224 px akan kembali memotong baris ke-8 seperti round 3. Response menyebut 246, implementasi
250; dokumen desain masih 224.

**Dampak:** implementasi `[UI]` yang mengikuti `token-mapping.md`/`a11y-keyboard.md` secara literal
(224 px) akan mereproduksi R-17. Tidak ada dampak pada render saat ini (8 baris muat), jadi minor.

**Perbaikan:** samakan angka pada satu nilai — mis. “maks. 8 baris (250 px; rowline 28 px + margin
vertikal)” di `token-mapping.md` dan `a11y-keyboard.md`, dan koreksi response 246 → 250; alternatif:
hapus margin vertikal rowline dan kembalikan container ke 224 px.

---

## 8. Regresi & pengukuran headless Chrome

Chrome 158 `--headless=new`, CDP, viewport 1400×1200 (umum), 1280×820 (prototype), 1100×700
(WF-14).

| Objek | Hasil |
|---|---|
| Node 168×72 | Prototype **4/4** (168,00×72,00); wireframe **60/60**; crop **3/3** |
| Badge node kanan-atas | Prototype top 8–9 / right 8–9; wireframe top 7–8 / right 7–8; crop 8/8 |
| Target prototype | Tidak ada tombol/`.x` terlihat <24 px; `.btn.small` 24; remove 24×24; Learn 24×24; tab ≥26; Dismiss 24 |
| Target frame statis | `.frame .btn` visual 22 px (bukan kontrol interaktif; a11y §7 target 24 via padding) — sama seperti round 3, bukan regresi |
| ARIA tab/Learn | Tab `aria-controls` + panel `aria-labelledby`; roving tabindex; ArrowRight memindah fokus ke `tabPreview` dan panel `ag-preview`; Learn label/controls dinamis (`Aggregate`↔`Unpivot`) |
| 15 frame | 1280×820; `scrollWidth == clientWidth` (1278/1278); WF-14 1100×700 `1098/1098` |
| WF-14 | Toolbar 1098/1098; body 508/508; footer 45 px, bottom 699 (terlihat); tidak ada clipping |
| Prototype app | 1280×820; internal 1278/1278; toolbar 1278/1278; inspector 319/319; body scroll internal; dokumen 1304/1265 pada viewport 1280 (padding halaman 24 px + scrollbar) — sama seperti catatan round 2, bukan clipping app |
| Font produk | Wireframe `{16:30, 11:540, 13:619, 12:302}`; prototype `{16:2, 11:125, 13:60, 12:130}`; crop `{12:83, 13:61, 11:120}` — semua ∈ {16,13,12,11} |
| Mono 11 | Wireframe **0**; prototype **0**; crop **0** (R-04 closed) |
| WF-09 | 8 rowline; `clientHeight 246 == scrollHeight 246`; tidak ada baris terpotong; copy “8 of 12 visible” akurat |
| Tabel wireframe | 54 `td/th`; tidak ada sel terpotong (`scrollWidth > clientWidth`) setelah `.tbl` 12 px |
| state-crops | 18 section (`crop-02`…`crop-44`); node 168×72; mono hanya 12; ukuran {12,13,11} |
| 30 × 4 | 0 di wireframe/prototype/crop |
| Tokens/FROZEN | `git diff e724005..HEAD -- docs/design/tokens.md docs/design/FROZEN.md` kosong; commit terakhir keduanya `31ee50e` |
| Q1 | **PENDING** di README/token-mapping/prototype; dashed outline + legend; footer “PENDING FROZEN” |
| Copy engine | `5 → 5`; `name` = provenance tanpa `_source`; mixed types → string + warning, Apply enabled; NULL = baris, `nullMeasure` = setiap grup; `operation.columnNotFound` (WF-06/WF-12) dan `operation.invalidConfiguration` (CROP-14) nyata |
| 1280×820 & 1100×700 | Tidak ada clipping internal (prototype & WF-14); body memang scroll internal |

---

## 9. Rubrik §7.1

| ID | Status | Bukti |
|---|---|---|
| R-B1 — token/warna/ukuran baru tidak dipakai sebagai FROZEN | **PASS** | Mono 11 = 0; ukuran produk hanya {16,13,12,11}; proposal node ditandai dashed + `--prop-*`; `tokens.md`/`FROZEN.md` tidak berubah |
| R-B2 — card/hint bukan modal/focus trap | **PASS** | In-flow; tidak ada `role=dialog`/`aria-modal`; Esc menutup card |
| R-B3 — hint tidak hilang karena waktu dan bisa reopen | **PASS** | Tidak ada timer; dismiss/reopen di header; chip per-node; reopen tidak mengubah Learner Mode |
| R-B4 — null semantics & output naming sesuai P5-001 | **PASS** | `count(*)`/`count(column)`/NULL/`_2` konsisten; CROP-17 |
| R-B5 — tipe bentrok Unpivot eksplisit, tidak lossy | **PASS** | WF-11 + prototype; warning `unpivot.mixedTypes`, string fallback, Apply enabled |
| R-B6 — setiap state punya trigger + frame/crop | **PASS dengan catatan** | 44/44 target bukti ada; index/tag/tabel benar. Narasi §8/WF-01 proof masih stale (R4-01) |
| R-B7 — semua aksi P0 punya keyboard path + label | **PASS** | Focus order + roving tab + Learn; Escape mengembalikan fokus ke Learn |
| R-B8 — tidak ada klaim FROZEN/perubahan token | **PASS** | README/status “BELUM FROZEN”; diff `tokens.md`/`FROZEN.md` kosong; hanya laporan ini yang ditambahkan |
| R-B9 — angka prototype/frame dari fixture dan konsisten | **PASS** | WF-01 `—`; WF-07 `0 × 5`; WF-06 stale `—`; WF-05 15×4; Apply `18 × 5`; `30 × 4` = 0 |

---

## 10. Required before FROZEN

Tidak ada blocker desain yang terbuka. Sebelum owner menandatangani FROZEN, cukup rapikan:

1. **R4-01** — `state-inventory.md:163` dan proof WF-01 (`wireframes.html:374`) agar ST-34/card
   hanya menunjuk WF-02.
2. **R4-02** — tabel artefak `README.md:139,141` ke “Revisi 3” / “Siap review 4”.
3. **R4-03** — samakan angka tinggi daftar kolom (224 → 250/246) di `token-mapping.md` dan
   `a11y-keyboard.md`, atau hapus margin vertikal rowline dan kembalikan ke 224.

Tidak ada perubahan angka frame, mapping state, tipografi, target, atau copy engine yang diminta.
**FROZEN tetap keputusan owner**; review ini tidak menutupnya.

---

## 11. Pending owner (bukan defect)

| # | Isu | Status |
|---|---|---|
| Q1 | Warna/ikon node aggregate/unpivot | **PENDING**; semua artefak menandai proposal; jangan FROZEN sebelum owner setuju. |
| Q4 | Ratifikasi copy mixed-types | Pending owner; engine P5-002 sudah sesuai. |
| Q5 | Provenance `_source` | Pending owner; artefak menyatakan tidak ada `_source`. |
| Q11 | Ratifikasi kode diagnostik unpivot | Pending owner; `unpivot.mixedTypes` sesuai engine. |

Tidak ada Q1/Q4/Q5/Q11 yang dinilai sebagai defect.

---

## 12. Independensi & konfirmasi file

- Review oleh agent terpisah (`p5-review4`), bukan pembuat artefak; tidak ada self-review.
- Dibaca/diinspeksi: seluruh artefak `docs/design/p5/` yang diminta (README, flow, state-inventory,
  token-mapping, prototype-hooks, a11y-keyboard, review-checklist, wireframes, prototype,
  state-crops, laporan round 1–3 + response), `docs/EXECUTION_PROTOCOL.md` §4a/§7,
  `docs/design/tokens.md`, `FROZEN.md`, `docs/phase-5/p5-001-aggregate.md`,
  `p5-002-unpivot.md`.
- Headless Chrome dipakai hanya untuk mengukur box/target/font, clipping, dan menjalankan
  klik/keyboard; tidak ada screenshot/estetika subjektif yang diklaim.
- **Konfirmasi file:** satu-satunya file yang ditulis review ini adalah
  `docs/design/p5/design-review-round4.md` (baru). Tidak ada `git add`/commit; tidak ada
  perubahan pada artefak desain lain, `Sources/`, `Tests/`, `docs/implementation/`,
  `docs/design/tokens.md`, atau `docs/design/FROZEN.md`.
