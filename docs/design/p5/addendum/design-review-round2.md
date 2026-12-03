# P5 addendum — Independent design review, round 2 (S2)

> **Reviewer:** reviewer independen §7 (bukan penulis) · **Tanggal:** 2026-12-04
> **Target remediasi:** `c7c4fa0` di atas `2cb510c` (baseline `6698773`);
> **dibandingkan dengan:** `design-review-round1.md` dan `design-review-round1-response.md`.
> **Rubrik:** `addendum/review-checklist.md` §2–§3; `FROZEN.md` §P5; `tokens.md` §1/§4; WF-04.
> **Sifat review:** read-only. Tidak ada artefak yang diubah, tidak ada commit.

---

## Verdict

**PASS-WITH-CAVEATS** — blocker round 1 **A-B7** dan **A-B12** sudah diperbaiki secara substantif,
dan **R1-03/R1-04** berfungsi. Tidak ada blocker baru. Tersisa satu caveat AX yang harus
diperbaiki sebelum card `[UI]` P5-006 (bukan sebelum FROZEN): fokus tidak kembali ke `Start`
setelah dialog dikonfirmasi/dibatalkan, meski `a11y-keyboard.md` §2.5 mensyaratkannya.

**Ringkasan (5 baris):**

1. J-01/J-02 kini memuat `Key pairs` + `+ Add key pair`, footer `Preview join › Run › Apply`,
   `NULL keys never match.` bold/uppercase, tanpa banner “Unapplied changes”; diff inti vs WF-04
   hanya selector 4 opsi + fixture.
2. Start/Next membuka `Replace the current flow?` (Cancel default, undo disebut); `CROP-GC19`
   ada dan state inventory GC-19/traceability konsisten; tidak ada Start tanpa dialog.
3. Playwright: Passed → `Check again` → Not yet berfungsi; ArrowRight di `Preview join` tidak
   mengubah kind, sedangkan di selector mengubah (Inner → Left).
4. Token/angka/state tetap sehat: hanya ukuran 11/12/13/16/20, Q1 netral, C1/C2 persis,
   C3 pending; 0 pageerror; 1100 frame tanpa overflow horizontal.
5. Caveat baru: fokus jatuh ke `body` setelah Start dialog Cancel/Esc; prototipe juga masih
   menampilkan banner status join yang tidak ada di J-01/J-02.

---

## Tabel A-B1 … A-B12 (blocking)

| ID | Status | Bukti round 2 |
|---|---|---|
| **A-B1** | **PASS** | `grep -oh 'font-size:…'` → 11 (88×), 12 (39×), 13 (24×), 16 (5×), 20 (2×, hanya `h1`). Hex hanya di blok token; tidak ada `--prop-*`/slate/plum (hanya substring `translate`). GC-14 tetap `.node.neutral` + `var(--ds-text-secondary)`. |
| **A-B2** | **PASS** | Tray tetap flex in-flow (`.tray{flex:none}`), collapsed 32 px, tanpa `position:fixed`/`accessibilityViewIsModal` pada panel. Dialog Start/Reset adalah alert user-invoked, bukan panel overlay. App 1100×700: footer inspector di dalam frame (bottom 872 ≤ app bottom 873). |
| **A-B3** | **PASS** | Tidak ada focus trap di panel: 20× Tab → fokus keluar tray. `Esc` hanya menutup panel saat fokus di dalam; `⌘⇧G` toggle. Dialog Start: `Esc` menutup dialog. (Fokus setelah Cancel = caveat R2-01, bukan trap.) |
| **A-B4** | **PASS** | State wajib tetap berbukti: empty GC-01, loading GC-02, running GC-04, passed GC-05/GC-12, not-yet GC-06, cancelled GC-07; plus GC-19 Start confirmation (`CROP-GC19`) dan CROP-GC15/16/18, J-09…J-12. Semua state punya trigger + frame/crop atau referensi FROZEN. |
| **A-B5** | **PASS** | Validator tetap output-only: `challenge-content.md` §1.1 menerima `ExecutionTable` + `[ColumnSpec]` + generation token, tidak membaca urutan node/nama operation/event klik; target/epoch/disabled reasons eksplisit (§1.2–§1.4). Tidak ada perubahan kontrak ke arah klik. |
| **A-B6** | **PASS** | C1/C2 tidak berubah dan tetap dapat dihitung ulang: C1 19.024 / 6.394 / 1.938 / 849.040,38; C2 400/180/153/247/27, inner 153, full 427, 0 duplicate. C3 tetap **PENDING/design data**, bukan Phase 0 (README §4, `challenge-content.md` §4). |
| **A-B7** | **PASS-WITH-CAVEAT** | J-01/J-02 sekarang memuat `Key pairs` (orders.customer_id = customers.customer_id), `+ Add key pair`, footer `Preview join › Run › Apply` (Run primary), dan `<b>NULL keys never match.</b>`; 0 banner di J-01/J-02; 7 stat dan label tidak berubah (`wireframes.html` J-01/J-02; Playwright `#j-01 .insp`). Caveat: frame masih tidak memuat banner example many-to-many + hint “Right keys are unique…” milik WF-04 (R2-03), dan prototipe menampilkan banner status default yang tidak ada di frame (R2-02). Inti “label/copy/stats/footer unchanged” terpenuhi. |
| **A-B8** | **PASS-WITH-CAVEAT** | J-03/J-04: 8 stat (`Matched left/right`), output 180 `(all right)` / 427 `(both sides)`, unmatched 247/27, matched 153, nullability + formula benar. `_right`/drop key tetap didokumentasikan (`join-selector.md` §2.1, C2 hints), tetapi contoh visual `_right` tidak ada di fixture C2 dan secara eksplisit diserahkan ke P5-007/engine tests (R1-08). |
| **A-B9** | **PASS-WITH-CAVEAT** | Target 24×24 (`.gc-btn`, `.seg4` min-height 24, `.jstat`), label/AX (`aria-label="Join type"`, `aria-pressed`, announcement) dan keyboard path tersedia. Caveat: setelah Cancel/Esc dialog Start, `document.activeElement` = `body`, bukan tombol `Start` seperti `a11y-keyboard.md` §2.5 (R2-01); role mock `alertdialog` tidak menahan Tab (R2-05). |
| **A-B10** | **PASS** | `c7c4fa0` menyentuh 11 file, semuanya di `docs/design/p5/addendum/` (termasuk round1 report + response); `git status --porcelain` kosong; header tetap `DRAFT — BUKAN FROZEN`; README §7 tidak mengklaim FROZEN/sign-off; `FROZEN.md`/`tokens.md`/`Sources`/`Tests` tidak berubah. |
| **A-B11** | **PASS** | `grep` `http://`/`https://`/`<link` = 0 pada kedua HTML; semua CSS/JS/SVG inline; Chrome membuka `file://` dengan 0 `pageerror`. |
| **A-B12** | **PASS** | `requestStart()` membuka `Replace the current flow?`; `Start`/`Next challenge` memakai jalur ini (Playwright: C1 Next → dialog C2), tidak ada Start tanpa dialog; Cancel default + undo copy. Check tetap read-only; kind change staged (`Unapplied changes`, tanpa auto-run). Caveat: dialog selalu tampil walau flow kosong, sedangkan `flow-copy.md` §3.7 menyebut kondisi “bila flow berisi konten” (R2-04). |

---

## Tabel A-N1 … A-N14 (non-blocking)

| ID | Status | Catatan |
|---|---|---|
| A-N1 | PASS | Copy English konsisten; `NULL` uppercase/bold sudah seragam di frame dan prototipe (kecuali banner status R2-02). |
| A-N2 | PASS-WITH-CAVEAT | Frame app 1100×700: 2 kolom + hints full-width, 8 stat 2 kolom, footer dalam frame, body tanpa scroll. `document.scrollWidth` = 1.100 pada viewport 1.100 (horizontal overflow fixed). Halaman tetap lebih tinggi dari 700 karena header dokumen; README kini menyatakan 1100×700 = frame app, bukan viewport. |
| A-N3 | PASS | Dark memakai token dark; computed background `rgb(30,30,30)`; chip/check/hint `*-text`; `NULL` mono; tidak ada warna mentah sebagai teks. |
| A-N4 | PASS | Empty state 3 baris ringkas; C3 `Dataset pending` + tooltip Q-C1. |
| A-N5 | PASS | Objective/expected 3–4 baris; hints scroll; panel ≤40%. |
| A-N6 | PASS | Check list expected→actual; failed memakai ikon + `warning-text`, bukan warna saja. |
| A-N7 | PASS | Hint 1–2 tidak membocorkan jawaban; hint 3 menyebut operasi umum, bukan konfigurasi persis. |
| A-N8 | PASS-WITH-CAVEAT | Reset copy jelas, Cancel default, Esc = Cancel, undo disebut; prototipe memakai mock `role=alertdialog`, native alert di `[UI]` (wording sudah dikualifikasi). Fokus setelah cancel ikut R2-01. |
| A-N9 | PASS | Helper right/full tenang; nullability dan NULL dijelaskan; tanpa Venn. |
| A-N10 | PASS | `Full` di segmen; `Full outer` di kind line/helper/AX. |
| A-N11 | PASS | Kontrol simulasi berlabel “Prototype only”; kontrol dokumen terpisah dari shell. |
| A-N12 | PASS | Tidak ada klaim PNG; bukti frame/crop HTML. |
| A-N13 | PASS | C3 konsisten 7.197,87 … 7.752,08; 76.458,22 di README/challenge/prototype; ditandai design data. |
| A-N14 | PASS-WITH-CAVEAT | GC-01…GC-19 + J-01…J-16 ada; `CROP-GC19` ada (total 9 crop); FROZEN reference eksplisit untuk J-13…J-15. Caveat: klaim “tidak ada state tanpa bukti” tetap benar, tetapi bukti interaktif dialog Start tidak mengembalikan fokus (R2-01). |

---

## Temuan round 2

### R2-01 — MAJOR (AX): fokus tidak kembali ke `Start` setelah dialog Cancel/Esc

**Severity:** major, harus diperbaiki sebelum `[UI]` P5-006; tidak menghalangi FROZEN desain.
**Bukti:** Playwright — klik `Start` C1 → fokus awal `Cancel` (benar); klik `Cancel` atau `Esc`
→ dialog hilang tetapi `document.activeElement` menjadi `<body>` (teks “P5 Addendum — Interactive
Prototype”), bukan tombol `Start`. `a11y-keyboard.md` §2.5 (yang diperbarui di commit ini)
menyatakan “Setelah Cancel, fokus kembali ke tombol Reset/Start”. Implementasi `closeStart()`
hanya `hidden=true; innerHTML=''` tanpa `focus()` (`prototype.html:596–597`).
**Dampak:** pengguna keyboard kehilangan posisi setelah membatalkan; Tab berikutnya mulai dari
awal dokumen. Ini regresi dari dialog baru.
**Rekomendasi:** simpan elemen pemicu (`start`/`next`), lalu `el.focus()` setelah `closeStart()`
pada Cancel/Esc; setelah konfirmasi, fokus ke header panel. Tambahkan satu langkah keyboard-only
di bukti `[UI]`.

### R2-02 — MINOR: prototipe join menampilkan banner status yang tidak ada di J-01/J-02

**Severity:** minor (fidelity prototipe vs frame). **Bukti:** J-01/J-02 memiliki 0 `.banner`,
sedangkan `renderJoin()` selalu memanggil `joinBanner()` dan pada state idle menampilkan
`Last completed result shown. Change the join type to stage a draft.` (Playwright
`#joinInspector .banner`). Ini bukan banner “Unapplied changes” yang diminta hilang, tetapi tetap
tambahan yang tidak ada di baseline FROZEN.
**Rekomendasi:** sembunyikan banner default pada kondisi baseline (tampilkan hanya saat dirty/
preview/applied/run), atau dokumentasikan sebagai status prototipe yang tidak diklaim FROZEN.

### R2-03 — MINOR: J-01/J-02 belum identik dengan WF-04 di blok contoh

**Severity:** minor. **Bukti:** WF-04 memuat banner `Many-to-many warning · example state` dan
hint “Right keys are unique… Preview uses both upstream results…”; J-01/J-02 tidak memuat
keduanya (J-05 menangani warning many-to-many secara terpisah). Klaim response “diff hanya dua
opsi + fixture” karena itu terlalu kuat.
**Rekomendasi:** pertahankan J-01/J-02 sebagai baseline ringkas (boleh), tetapi ubah kalimat
menjadi “elemen kontrak (label/copy/7 stats/footer/key pairs) tidak berubah; blok example
many-to-many dipindahkan ke J-05”, atau tambahkan blok tersebut bila owner ingin diff literal.

### R2-04 — MINOR: dialog Start selalu muncul, termasuk saat flow kosong

**Severity:** minor. **Bukti:** `requestStart()` tidak memeriksa apakah flow berisi konten;
`flow-copy.md` §3.7/`challenge-content.md` §5 menyebut konfirmasi “bila flow berisi konten” dan
“bila flow kosong, Start boleh langsung”. Playwright: Start C1 dari empty state tetap membuka
dialog.
**Rekomendasi:** ini superset yang aman (tidak ada data-loss), tetapi selaraskan copy: nyatakan
dialog selalu dipakai di prototipe/di `[UI]`, atau implementasikan conditional. Jangan biarkan
 copy menjanjikan “boleh langsung” sementara UX selalu bertanya.

### R2-05 — MINOR: mock alertdialog tidak menahan Tab

**Severity:** minor. **Bukti:** `role="alertdialog"` pada `#startDialog`/`#resetDialog` adalah
`<div>` biasa; Tab dapat keluar ke toolbar/dokumen. Native alert di `[UI]` akan menahan fokus;
artefak sudah menyebut “mock”, tetapi perilaku prototipe tidak identik.
**Rekomendasi:** beri focus loop sederhana pada mock atau catat eksplisit sebagai batasan mock;
pastikan `[UI]` memakai native alert (sesuai `a11y-keyboard.md` §2.5).

---

## Jawaban Q-C1 … Q-J1 (ringkas, round 2)

| # | Jawaban | Blocking? |
|---|---|---|
| **Q-C1** | C3 tetap **design data/pending**; jangan sebut Phase 0. Tambah fixture data-only 12×14 atau re-scope sebelum `[UI]` C3. | Blocking untuk C3, bukan shell panel. |
| **Q-C2** | Start/Reset + undo + dialog sekarang terlihat dan konsisten; conditional “bila flow berisi konten” perlu diselaraskan (R2-04). | **Tidak** — blocker round 1 sudah teratasi. |
| **Q-C3** | Selected non-input + fallback terminal adil, dengan label target dan alasan disabled. | Tidak. |
| **Q-C4** | Flag + menu + `⌘⇧G` cukup; uji discoverability di `[UI]`. | Tidak. |
| **Q-C5** | Urutan right/full harus deterministik dari engine; addendum tidak boleh menjanjikan urutan yang belum ada. | Blocking untuk P5-007 engine, bukan UI FROZEN. |
| **Q-C6** | `Full` vs `Full outer` konsisten. | Tidak. |
| **Q-C7** | Alert user-invoked dapat diterima; native di `[UI]`, mock di prototipe; perbaiki fokus (R2-01). | Tidak; caveat. |
| **Q-C8** | Nullability cukup di helper + `NULL` Preview; export ikut engine. | Tidak. |
| **Q-C9** | Progress session-only; Learner Mode independen. | Tidak. |
| **Q-C10** | Tidak perlu modal migrasi; diputuskan P5-007. | Tidak. |
| **Q-C11** | `Not yet` warning + ikon tepat, bukan error. | Tidak. |
| **Q-C12** | `Matched right` turunan exact dari counter; tidak perlu field baru. | Tidak. |
| **Q-J1** | `_right` + drop key persis FROZEN W6; contoh visual di P5-007/engine tests. | Tidak. |

---

## Verifikasi yang dijalankan + batasan

**Dijalankan:**

1. `git show --stat c7c4fa0` (11 file, semuanya `docs/design/p5/addendum/`; +475/−58),
   `git status --porcelain` kosong, `git log` `c7c4fa0 → 2cb510c → 6698773`.
2. Diff `2cb510c..c7c4fa0` untuk `prototype.html`, `wireframes.html`, README, state inventory,
   a11y, flow-copy, join-selector, review-checklist, challenge-content.
3. Recompute C1/C2 tidak berubah (fixture tidak disentuh): C1 19.024/6.394/1.938/849.040,38;
   C2 400/180/153/247/27/427; C3 dicek sebagai design data.
4. Token: `font-size` hanya 11/12/13/16/20; hex hanya blok token; tidak ada `--prop-*`/slate/plum;
   GC-14 neutral.
5. Playwright Chrome (`/Applications/Google Chrome.app/Contents/MacOS/Google Chrome`, headless,
   `file://`): Start dialog (Cancel/Esc/confirm), Next C1→C2 dialog, Passed → Check again →
   Not yet, ArrowRight di `Preview join` vs selector, join 4 kind, key pairs/footer/NULL copy,
   Tab/Esc, dark, 1280 dan 1100. 0 `pageerror` di kedua HTML.
6. `wireframes.html`: 9 crop, `#crop-gc19` ada; J-01/J-02 0 `.banner`; J-01 memuat Key pairs +
   Add key pair + footer Run/Apply.
7. 1280: `document.scrollWidth` = 1280. 1100×700: `scrollWidth` = 1100, app 1100×700, footer
   inspector di dalam frame; halaman viewer lebih tinggi karena header (didokumentasikan).

**Batasan:** AX native/VoiceOver, kontras alat ukur, validator nyata, schema v5, migrasi, dan
`_right` runtime tidak dapat diverifikasi dari artefak desain; bukti wajib saat `[UI]`.
`tidy` lawas tetap melaporkan elemen HTML5 sebagai “not recognized”; tidak ada mismatched tag,
dan Chrome memuat tanpa error — ini batasan alat, bukan klaim tidy bersih.

---

## Rekomendasi owner

**Siap owner visual sign-off: YA, dengan caveat** — blocker A-B7/A-B12 round 1 sudah diperbaiki;
round 2 tidak menemukan blocker baru. Sebelum card `[UI]` P5-006 dibuka, wajib:

1. **R2-01** — kembalikan fokus ke `Start` setelah Cancel/Esc dialog (dan ke header setelah
   konfirmasi), sesuai `a11y-keyboard.md` §2.5.
2. **R2-02/R2-03** — rapikan klaim “hanya dua opsi” dan banner status prototipe vs frame; cukup
   patch dokumen/prototipe kecil, tidak perlu round 3 penuh.
3. **R2-04/R2-05** — selaraskan copy conditional Start dan catat batasan mock alertdialog.

Dengan caveat itu dicatat di entri FROZEN addendum, reviewer merekomendasikan owner mencatat
FROZEN addendum dan membuka `[UI]` P5-006/P5-007; Q-C1 tetap harus diselesaikan untuk C3, dan
Q-C5 untuk P5-007 engine.
