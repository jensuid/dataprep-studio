# P5 Design Spike — Independent Review Round 3

> **Reviewer:** `p5-review3` (agent terpisah; §7 `docs/EXECUTION_PROTOCOL.md`) · **Tanggal:** 2026-12-03
> (Asia/Jakarta) · **Baseline review:** commit `e724005` (revisi 2 P5-DESIGN).
> **Scope:** delta `docs/design/p5/` terhadap round 2 + regresi artefak; kontrak
> `docs/phase-5/p5-001-aggregate.md`, `p5-002-unpivot.md`, `docs/design/tokens.md`,
> `docs/design/FROZEN.md`, `docs/EXECUTION_PROTOCOL.md` §4a/§7.
> **Mode:** read-only. Tidak ada artefak desain, `Sources/`, `Tests/`, `docs/implementation/`,
> `tokens.md`, atau `FROZEN.md` yang diubah. Tidak ada `git add`/commit.
> **Metode:** pembacaan artefak + render/ukur/klik headless Chrome (CDP) pada `prototype.html`,
> `wireframes.html`, `state-crops.html`; JS dijalankan dari halaman itu sendiri, tanpa server/engine.
> Tidak ada klaim screenshot/estetika subjektif.
> **Status FROZEN:** tidak ada. Review ini tidak menutup FROZEN; itu keputusan owner.

---

## 1. Verdict

**FAIL** — **1 blocking (R-04), 2 major (R-07, R-08), dan 1 minor parsial (R-17) masih
terbuka**; **4 temuan round 2 tertutup** (R-03, R-14, R2-01, R2-02); **3 temuan baru minor**
(R3-01…R3-03).

| Severity | Terbuka | ID |
|---|---:|---|
| **blocking** | **1** | R-04 |
| **major** | **2** | R-07, R-08 |
| **minor** | **1** | R-17 (parsial) |
| **baru (minor)** | **3** | R3-01, R3-02, R3-03 |

**Kenapa FAIL, bukan PASS-WITH-CAVEATS:** R-04 masih melanggar C5 dan kriteria round 2 secara
literal — `token-mapping.md` masih menulis `type/mono` **11** di tiga baris, dan render aktual
`wireframes.html` masih memuat **22 elemen teks mono 11 px** (`td.num`/`td.null` mewarisi
`.tbl{font-size:11px}`), meskipun response menyatakan “semua mono 11 → 12”. R-07 masih memetakan
state ke frame yang tidak menampilkannya (ST-04 → WF-02 yang masih Config dirty; ST-34 → WF-01 yang
tidak punya card), jadi klaim “44 state, 44 bukti / tidak ada state tanpa bukti” belum benar. R-08
masih menyisakan kontradiksi angka yang nyata: WF-07 (“output 0 baris”) merender Aggregate
`9 × 5 succeeded` dan downstream `18 × 5`. R-03 dan R-14 memang sudah benar — jangan dikembalikan.

Tidak ada klaim FROZEN dan tidak ada card `[UI]` yang boleh dibuka. Q1 tetap keputusan owner
(pending, bukan defect).

---

## 2. Status R-01…R-17 + R2-01/R2-02

| ID | Sev | Status round 3 | Bukti ringkas |
|---|---|---|---|
| R-01 | B | **CLOSED** | D12 info auto-suffix; WF-12 satu error + satu info; field `name` bukan `.input err`; flow B23. Tidak berubah. |
| R-02 | B | **CLOSED** | 18 crop ada (15 lama + ST-14/17/18); trigger terlihat. |
| R-03 | B | **CLOSED** | Apply/Run jujur: Aggregate Apply → Unpivot/Output stale; Unpivot Apply mempertahankan `18 × 5` + Output stale; Preview → Output `—`; Aggregate Run → “Run completed”, bukan “Nothing has run”. §7. |
| R-04 | B | **OPEN** | `token-mapping.md:30,60,82` masih `type/mono` 11; `wireframes.html:185-191` membuat `td.num`/`td.null` mono 11 (22 elemen terukur). `prototype-hooks.md:63` dan `.node .f` sudah 12. §3.1. |
| R-05 | B | **CLOSED** | `operation.columnNotFound` di WF-06/WF-12; tidak ada kode fiktif. |
| R-06 | M | **CLOSED** | Status P5-002 landed (`3fa6c7e`, schema v4, 407/407) tetap ada. |
| R-07 | M | **OPEN** | Tag index↔frame konsisten, tetapi isi frame tidak cocok: ST-04→WF-02 (Config dirty), ST-34→WF-01 (tidak ada card), WF-08 ditag ST-05 padahal disabled/bypass. ST-14/17/18 sudah tertutup. §3.2. |
| R-08 | M | **OPEN** | `30 × 4` = 0 (fixed); WF-05 downstream `—` (fixed); Apply `18 × 5` stale (fixed). Sisa: WF-07 output 0 baris tetapi node `9 × 5`/`18 × 5`; WF-01 “belum punya counts” tetapi `9 × 5`; WF-06 failed tetapi downstream `18 × 5` idle. §4.1. |
| R-09 | M | **CLOSED** | Copy NULL = baris / “every group”; tidak berubah. |
| R-10 | M | **CLOSED** | Target prototype ≥24; tab ARIA + roving; Learn dinamis. Esc focus: R3-01 (minor baru). |
| R-11 | M | **CLOSED** | Keputusan draft editable + Apply/Preview disabled saat run tertulis. |
| R-12 | M | **CLOSED** | 168×72 (4/4 prototype, 60/60 wireframe, 3/3 crop); badge kanan-atas (top/right 7–9). |
| R-13 | M | **CLOSED** | NULL secondary; CROP-33 terukur mono 12 secondary. |
| R-14 | m | **CLOSED** | `a11y-keyboard.md:158-160` memakai 5.64/7.64 (warning tint) dan 5.82/5.34 (secondary di muted) pada pasangan yang benar. Hitung ulang: 5.65/7.67 dan 5.82/5.34 — selisih pembulatan. §5.2. |
| R-15 | m | **CLOSED** | Footer prototype menyatakan data statis / no engine call. |
| R-16 | m | **CLOSED** | D1–D19, §1–§8, skor, baseline spike vs review. |
| R-17 | m | **OPEN (parsial)** | WF-09 kini 8 rowline + `max-height:224px`, tetapi 8 baris tidak muat: `clientHeight 222` vs `scrollHeight 246`; hanya 7 baris utuh, baris ke-8 terpotong 18,5 px. Copy “8 of 12 visible” belum akurat. §5.2. |
| R2-01 | m | **CLOSED** | Diagnostics mempertahankan kanvas terakhir: setelah Aggregate Run `9 × 5 ok`, setelah Unpivot Run `18 × 5 ok`; tidak reset ke draft. |
| R2-02 | m | **CLOSED** | Chip `Hints (1)` di header inspector, hanya tampil saat Learner ON + hint dismissed; reopen tidak menyalakan Learner Mode. Catatan konteks node: R3-02. |

---

## 3. Blocking & major (R-04, R-07)

### 3.1 R-04 — [blocking, OPEN] `type/mono` 11 masih didokumentasikan dan masih dirender

**Lokasi:** `token-mapping.md:30` (Hints chip), `:60` (type chip Group by), `:82` (selection
count); `wireframes.html:185` (`.tbl{font-size:11px}`), `:189` (`td.num` mono), `:190`
(`td.null` mono), `:191` (`td.empty` mono); pembanding `tokens.md:103` (`type/mono` hanya 12) dan
`FROZEN.md:99` (W3: counts mono 12).

**Bukti:**

- Tiga baris `token-mapping.md` masih berbunyi `type/mono` **11**. `prototype-hooks.md:63` sudah
  benar (`mono 12`), dan `.node .f` di wireframe/prototype/crop sudah 12 — jadi perbaikan hanya
  parsial.
- Render headless `wireframes.html` (15 frame) menemukan **22 elemen** dengan
  `font-family: mono` + `font-size: 11px`: 12 `td.null` (WF-02/WF-03 column names + WF-05 `NULL`)
  dan 10 `td.num` (WF-05 angka `520`, `432,014.61`, …). Semuanya mewarisi `.tbl{font-size:11px}`.
- Ukuran produk tetap hanya {16,13,12,11} — tidak ada ukuran baru — tetapi role yang diklaim
  `type/mono` 12 masih muncul sebagai mono 11. Ini persis R-04 round 2; klaim response
  “Semua `mono 11` → `mono 12` di `token-mapping.md` …” tidak benar.

**Perbaikan:** ubah tiga baris `token-mapping.md` menjadi `type/mono` 12 (atau `type/caption` 11
bila memang caption, bukan mono); tambahkan `font-size:12px` untuk `.tbl td.num`, `.tbl td.null`,
`.tbl td.empty` (header tabel tetap caption 11); pertahankan set {11,12,13,16}. Setelah itu ukur
ulang: mono 11 harus 0.

### 3.2 R-07 — [major, OPEN] Dua state masih dipetakan ke frame yang salah; klaim 44/44 belum benar

**Lokasi:** state index `wireframes.html:271-278`; tag frame `:284` (WF-01), `:377` (WF-02),
`:990` (WF-08); traceability `state-inventory.md:142` (ST-04), `:143` (ST-05), `:150` (ST-34);
klaim `state-inventory.md:133` (“44 state, 44 bukti”) dan `:162-164` (“Tidak ada state tanpa
bukti”).

**Bukti (dibaca + dicek di DOM):**

| State | Bukti yang diklaim | Isi bukti sebenarnya | Verdict |
|---|---|---|---|
| ST-04 preview clean | WF-02 | WF-02 masih **Config dirty**: tab Config `sel`, banner “Unapplied changes … Nothing has run”, tanpa tabel preview. Preview clean ada di **PROTOTYPE** (`ag-preview`, “Preview only”). | **SALAH MAP** |
| ST-34 card collapsed | WF-01 | WF-01 **tidak punya `.card` sama sekali** (DOM: `card:false`). Card collapsed ada di **WF-02** (`wireframes.html:454`). Proof WF-01 sendiri berbunyi “card collapsed”, jadi frame-nya kontradiktif. | **SALAH MAP** |
| ST-05 applied → stale | WF-08 | WF-08 adalah **disabled · bypass** (banner “Disabled — bypass”, node `7,992 × 12` disabled); bukan applied→stale. ST-05 hanya terbukti di PROTOTYPE, bukan WF-08. | **TAG SALAH** |

ST-14 (CROP-14: `sum(status)` + `min(active)` + `operation.invalidConfiguration`), ST-17
(CROP-17: `sum_total_2`, Apply enabled), dan ST-18 (CROP-18: `1,240 groups` / `Showing 100 of
1,240`) **sudah benar** dan tidak perlu dikembalikan. Flow B1–B28 tetap unik dan konsisten.
Dengan dua mis-map (plus tag ST-05), klaim “44 state, 44 bukti” dan “Tidak ada state tanpa bukti”
belum boleh dipertahankan.

**Perbaikan:** ganti ST-04 → PROTOTYPE (`ag-preview`) atau tambahkan frame preview clean; pindahkan
ST-34 → WF-02 dan hapus tag ST-34 dari WF-01/index; hapus ST-05 dari WF-08 (ST-05 cukup
PROTOTYPE) atau tambahkan frame applied→stale; perbarui §8 dan klaim 44/44.

---

## 4. Major (R-08)

### 4.1 R-08 — [major, OPEN] Angka node/preview masih tidak konsisten di frame non-golden-path

**Lokasi:** `wireframes.html:943` (WF-07 Aggregate `9 × 5`), `:950` (Unpivot `18 × 5`), `:957`
(Output `18 × 5`); `:329/336/343` (WF-01); `:846/853/860` (WF-06).

**Bukti terukur (DOM per frame):**

| Frame / state | Isi frame | Kontradiksi |
|---|---|---|
| **WF-07** Aggregate empty input (`ST-15`) | KPI `0 input rows → 0 output rows`; banner “Output rows are 0”; node Aggregate `9 × 5` **succeeded**; Unpivot/Output `18 × 5` idle | Input 0 baris tidak mungkin menghasilkan `9 × 5`; downstream `18 × 5` juga tidak mungkin. |
| **WF-01** Aggregate empty config (`ST-01`) | Node Aggregate `9 × 5` idle; Unpivot/Output `18 × 5` idle | Proof `:374` berbunyi “Node Aggregate idle, **belum punya counts**”. |
| **WF-06** Aggregate failed (`ST-12/32`) | Aggregate `9 × 5` **failed**; Unpivot/Output `18 × 5` **idle** | Flow B9/ST-32: downstream harus `blocked — upstream failed` (minimal stale), bukan idle dengan hasil penuh. |

Yang **sudah benar**: `30 × 4` = 0 (grep seluruh artefak; hanya tersisa di dokumen review);
WF-05 Aggregate `15 × 4`, Unpivot/Output `—`; WF-10 `9 → 18` + node `18 × 5` stale; Apply setelah
Preview mempertahankan `18 × 5` (diuji klik; §7). Jadi R-08 bukan “semua salah”, tetapi klaim
“angka node/preview konsisten” belum terpenuhi.

**Perbaikan:** turunkan node dari state frame: WF-07 Aggregate `0 × 5` + downstream `—`; WF-01
Aggregate tanpa counts (atau `—`) dan downstream `—`; WF-06 downstream `blocked`/`stale`; sisanya
pertahankan skenario 9×5→18×5.

### 4.2 Catatan R-08 yang sudah tertutup (jangan diubah lagi)

- `30 × 4` tidak ada lagi di 15 frame (`grep` = 0; hanya disebut di laporan review/response).
- WF-05 memakai satu skenario 15×4 dan downstream `—` (bukan `18 × 5`).
- Prototype setelah Unpivot Preview → Apply tidak menurunkan `18 × 5`; Output menjadi stale.
- Sidebar/outline `7,992` konsisten; Diagnostics golden path kosong.

---

## 5. Minor dan catatan

### 5.1 R-17 — [minor, parsial] 8 baris ada, tetapi tidak muat di 224 px

`wireframes.html:1165-1174` merender tepat **8 rowline** (`order_id` … `city`) dan container
`:1165` memakai `max-height:224px`. Namun tiap rowline memasang `margin:4px 4px`, sehingga tinggi
efektif ±30,75 px/baris. Terukur: `clientHeight 222`, `scrollHeight 246`, hanya **7 baris utuh**;
baris ke-8 berakhir 18,5 px di bawah container. Copy `:1176` “8 of 12 visible” belum akurat.
**Perbaikan:** hilangkan margin vertikal rowline (atau set `max-height:246px`) agar 8×28 px benar-
benar terlihat, atau ubah copy menjadi “7 of 12 visible”.

### 5.2 R-14 — [minor, CLOSED] Kontras sudah pada pasangan yang benar

`a11y-keyboard.md:158` menulis `warning-text` pada tint warning 12% = **5.64 light / 7.64 dark**;
`:160` menulis `text-secondary` pada `surface-muted` = **5.82 / 5.34** dengan catatan bahwa
6.35/6.39 adalah di atas surface. Hitung ulang WCAG 2.1 (alpha-composite 12%/22%): 5.65/7.67 dan
5.82/5.34 — cocok dalam pembulatan, semuanya ≥4,5 AA. Tidak ada defect.

---

## 6. Temuan baru

### R3-01 — [minor] `Esc` menutup card tanpa mengembalikan fokus ke `Learn`

**Lokasi:** `prototype.html:805-817` (handler Escape); kontrak `a11y-keyboard.md:65,77`
(“`Esc` saat card terbuka menutup card dan mengembalikan fokus ke tombol `Learn`”).

**Bukti:** buka card Unpivot, fokuskan `#unCardDismiss`, tekan `Escape`. Hasil: card tertutup
(`aria-expanded=false`, `.open=false`), tetapi `document.activeElement` tetap `unCardDismiss`
(elemen yang kini tersembunyi); tidak ada `learnBtn.focus()`. Untuk pengguna keyboard ini
kehilangan titik fokus. **Perbaikan:** setelah menutup card lewat `Esc`, panggil
`$('learnBtn').focus()` (dan pertahankan perilaku yang sama untuk sheet Learn more).

### R3-02 — [minor] Chip `Hints (1)` muncul di node yang tidak punya hint

**Lokasi:** `prototype.html:286` (chip di header bersama), `:669`
(`hidden = !(hintDismissed && learnerOn)`), `:780-783` (reopen).

**Bukti:** dengan Learner ON, pada Unpivot dismiss hint → chip tampil (benar). Pindah ke
Aggregate (screen nav 1) → chip **tetap tampil** meski tidak ada hint di panel Aggregate; klik
chip menghilangkan chip tetapi hint Unpivot tetap tidak terlihat (`visibleHint=false` karena
panelnya tidak aktif). **Perbaikan:** tampilkan chip hanya saat node aktif punya hint
(scope per-node), atau simpan status dismiss per node.

### R3-03 — [minor] Metadata status masih menyebut “review round 2”

**Lokasi:** `README.md:3-4` (“remediasi selesai; menunggu review round 2”), `state-inventory.md:7`
(“REVISI 1 … menunggu review round 2”), `review-checklist.md:3` (“REVISI 1 — menunggu review round
2”).

**Bukti:** baseline `e724005` sudah meremediasi round 2 dan menambahkan response round 2, tetapi
tiga header status belum diperbarui; README bahkan memuat dua status yang saling bertentangan
(“remediasi selesai” vs “menunggu review round 2”). **Perbaikan:** ubah menjadi “REVISI 3 —
menunggu review round 3 + owner visual sign-off”.

---

## 7. Yang sudah tertutup — jangan dikembalikan

| ID | Bukti penutupan round 3 |
|---|---|
| R-03 | Aggregate Apply → Unpivot `—` stale + Output `—` stale; Unpivot Preview → `18 × 5` preview + Output `—`; Unpivot Apply → `18 × 5` stale + Output stale; Aggregate Run → banner “Run completed”, node `9 × 5 ok`; Unpivot Run → `18 × 5 ok`. Semua diuji klik DOM. |
| R-14 | Angka 5.64/7.64 dan 5.82/5.34 ada pada pasangan tint/muted yang benar. |
| R2-01 | Diagnostics setelah Aggregate Run mempertahankan `9 × 5 ok`; setelah Unpivot Run `18 × 5 ok`; tidak kembali ke draft. |
| R2-02 | Chip pindah ke header (`.ih .r`), hanya Learner ON + dismissed, reopen tidak menyalakan Learner Mode. |
| R-09/R-10/R-11/R-12/R-13/R-15/R-16 | Tidak berubah dari round 2; node 168×72, target ≥24, ARIA tab/Learn, NULL secondary, status P5-002, footer statis. |

---

## 8. Regresi & pengukuran headless Chrome

Viewport 1400×1200 untuk pengukuran umum; prototype juga diukur pada 1280×820; WF-14 pada frame
1100×700. Chrome `--headless=new`, CDP, klik/`KeyboardEvent` di DOM.

| Objek | Hasil |
|---|---|
| Node 168×72 | Prototype 4/4 (168,00×72,00); wireframe 60/60; state-crops 3/3 |
| Badge node kanan-atas | Prototype top 8–9 / right 8–9; wireframe top 7–8 / right 7–8; crop 8/8 |
| Target prototype | `.btn.small` **24**; remove 24×24; hint Dismiss **48,63×24**; Learn 24×24; tab 33,55; chip Hints 44,13×24 |
| Target frame statis | `.btn` dirender **22 px** visual (a11y §7: footer 22 px, target 24 via padding); frame bukan kontrol interaktif — tidak dihitung sebagai regresi |
| ARIA tab/Learn | Tab `aria-controls` + panel `aria-labelledby`; roving tabindex; Arrow/Home/End berfungsi; Learn `aria-controls=unCard`, label Unpivot, toggle buka/tutup. Escape: R3-01 |
| Font produk | Prototype `{16:2, 11:107, 13:54, 12:130}`; wireframe `{16:30, 11:475, 13:537, 12:262}`; crop `{12:83, 13:60, 11:106}` — semua ∈ {16,13,12,11} |
| Mono 11 | Prototype **0**; crop **0**; wireframe **22** (R-04) |
| WF-09 | 8 rowline; `clientHeight 222`, `scrollHeight 246`; 7 baris utuh; baris 8 terpotong 18,5 px (R-17) |
| 15 frame 1280×820 | Semua `scrollWidth == clientWidth`; tidak ada overflow internal |
| WF-14 | Frame 1100×700; toolbar 1098/1098; body 508/508; footer 44; tidak ada clipping |
| Prototype app | Kotak 1280×820; internal 1278/1278; toolbar 1278/1278; inspector 319/319; tidak ada clipping internal. Dokumen 1304 px pada viewport 1280 (padding halaman 24 px + scrollbar) — sama seperti catatan round 2, bukan clipping app |
| state-crops | 18 section (`crop-02`…`crop-44`); node 168×72; mono hanya 12 |
| Kontras | 5,65/7,67 (warning tint) dan 5,82/5,34 (secondary di muted) — AA |
| Tokens/FROZEN | `git diff 5b2244d..e724005 -- docs/design/tokens.md docs/design/FROZEN.md` kosong; commit terakhir keduanya `31ee50e` |
| Q1 | Masih **PENDING** di README/token-mapping/prototype (dashed outline + legend) |
| Copy engine | `5 → 5`; `name` = provenance tanpa `_source`; mixed types → string + warning; NULL = baris, `nullMeasure` = setiap grup; `operation.columnNotFound` / `operation.invalidConfiguration` nyata |
| 1280×820 & 1100×700 | Tidak ada clipping internal (prototype & WF-14) |

---

## 9. Rubrik §7.1

| ID | Status | Bukti |
|---|---|---|
| R-B1 — token/warna/ukuran baru tidak dipakai sebagai FROZEN | **FAIL** | R-04: `type/mono` 11 di token-mapping dan 22 sel mono 11 di wireframe; `type/mono` 12 hanya di `tokens.md`. |
| R-B2 — card/hint bukan modal/focus trap | **PASS** | In-flow; tidak ada `role=dialog`/`aria-modal`; Esc menutup card (fokus: R3-01 minor). |
| R-B3 — hint tidak hilang karena waktu dan bisa reopen | **PASS** | Tidak ada timer; dismiss/reopen di header; chip hanya saat Learner ON + dismissed. |
| R-B4 — null semantics & output naming sesuai P5-001 | **PASS** | Copy `count(*)`/`count(column)`/NULL/`_2` konsisten; CROP-17. |
| R-B5 — tipe bentrok Unpivot eksplisit, tidak lossy | **PASS** | WF-11 + `prototype.html:429`; warning `unpivot.mixedTypes`, Apply enabled. |
| R-B6 — setiap state punya trigger + frame/crop | **FAIL** | R-07: ST-04/ST-34 salah map; WF-08 tag ST-05 salah; klaim 44/44 belum benar. |
| R-B7 — semua aksi P0 punya keyboard path + label | **PASS dengan catatan** | Path dokumen + roving tab + Learn lengkap; Escape belum mengembalikan fokus (R3-01). |
| R-B8 — tidak ada klaim FROZEN/perubahan token | **PASS** | README/status NOT FROZEN; `tokens.md`/`FROZEN.md` tidak berubah; hanya laporan ini yang ditambahkan. |
| R-B9 — angka prototype/frame dari fixture dan konsisten | **FAIL** | R-08: WF-07 0 baris vs `9 × 5`/`18 × 5`; WF-01 “belum punya counts” vs `9 × 5`; WF-06 failed vs downstream `18 × 5` idle. |

---

## 10. Required before FROZEN

1. **R-04** — tiga baris `token-mapping.md` (`:30,:60,:82`) → `type/mono` 12; `.tbl td.num/null/empty`
   → 12 px; target mono 11 = 0.
2. **R-07** — ST-04 → PROTOTYPE/`ag-preview` (atau frame preview clean); ST-34 → WF-02, hapus dari
   WF-01; hapus ST-05 dari WF-08 (atau frame applied→stale); perbarui §8 dan klaim 44/44.
3. **R-08** — WF-07 Aggregate `0 × 5` + downstream `—`; WF-01 tanpa counts/`—`; WF-06 downstream
   `blocked`/`stale`; pertahankan `30 × 4` = 0 dan Apply `18 × 5` stale.
4. **R-17** — buat 8 baris benar-benar muat di 224 px (hilangkan margin vertikal) atau ubah copy
   menjadi 7/12.
5. **R3-01/R3-02/R3-03** — fokus kembali ke Learn setelah Esc; chip hint per-node; perbarui header
   status ke round 3.

Setelah itu review round 4 cukup memverifikasi delta, pengukuran mono/target, dan traceability.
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

- Review oleh agent terpisah (`p5-review3`), bukan pembuat artefak; tidak ada self-review.
- Dibaca/diinspeksi: 14 file `docs/design/p5/` (termasuk laporan round 1/2 dan response),
  `docs/EXECUTION_PROTOCOL.md` §4a/§7, `docs/design/tokens.md`, `FROZEN.md`,
  `docs/phase-5/p5-001-aggregate.md`, `p5-002-unpivot.md`, serta kode
  `AggregatePlan.swift`/`AggregateExecutor.swift`/`ExecutionEngine.swift` untuk verifikasi kode
  diagnostik (read-only).
- Headless Chrome dipakai hanya untuk mengukur box/target/font, clipping, dan menjalankan
  klik/keyboard; tidak ada screenshot/estetika subjektif yang diklaim.
- **Konfirmasi file:** satu-satunya file yang ditulis review ini adalah
  `docs/design/p5/design-review-round3.md` (baru). Tidak ada `git add`/commit; tidak ada
  perubahan pada artefak desain lain, `Sources/`, `Tests/`, `docs/implementation/`,
  `docs/design/tokens.md`, atau `docs/design/FROZEN.md`.
