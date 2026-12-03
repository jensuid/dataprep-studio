# P5 addendum — Independent design review, round 1 (S2)

> **Reviewer:** reviewer independen §7 (bukan penulis addendum) · **Tanggal:** 2026-12-04
> **Target:** `2cb510c` (baseline `6698773`), addendum DRAFT untuk `TASK-P5-DESIGN-2`
> **Rubrik:** `docs/design/p5/addendum/review-checklist.md` §2–§3; kontrak acuan
> `docs/design/FROZEN.md` §P5, `docs/design/tokens.md` §1/§4, `docs/design/workspace/wireframes.html` WF-04.
> **Sifat review:** read-only. Tidak ada artefak addendum yang diubah, tidak ada commit.

---

## Verdict

**FAIL** — dua item blocking (A-B7, A-B12) tidak terpenuhi. Ini bukan penilaian “copy kurang rapi”:
anatomi join inner/left yang diklaim “tidak berubah” kehilangan blok **Key pairs**, urutan footer
berubah, dan alur **Start** tidak memiliki konfirmasi yang dijanjikan copy-nya.

**Ringkasan (5 baris):**

1. Scope bersih: commit hanya 9 file addendum, `git status` bersih, tidak ada klaim FROZEN/sign-off.
2. Token/visual sehat: hanya ukuran 11/12/13/16/20; hex hanya blok token; Q1 Aggregate/Unpivot netral.
3. Angka C1 dan C2 **persis** dapat dihitung ulang dari fixture; C3 jujur ditandai *design data/pending*.
4. Panel GC memenuhi state wajib dan bukti frame/crop; non-blocking, tanpa focus trap.
5. Namun J-01/J-02 bukan baseline FROZEN yang utuh, dan Start mengganti flow tanpa jalur konfirmasi;
   ditambah “Check again” setelah Passed adalah no-op di prototipe.

---

## Tabel A-B1 … A-B12 (blocking)

| ID | Status | Bukti / catatan |
|---|---|---|
| **A-B1** | **PASS** | `grep -o 'font-size:[0-9.]*px'` → 11 px (86×), 12 (39×), 13 (24×), 16 (5×), 20 (2×, hanya `h1` dokumen). Semua hex/rgba berada di blok `:root` token (baris 8–33 `prototype.html`; 8–36 `wireframes.html`). Tidak ada `--prop-*`/slate/plum (satu-satunya hit “slate” adalah substring `translate`). GC-14 memakai `.node.neutral` + `background:var(--ds-text-secondary)` untuk Unpivot/Aggregate (`wireframes.html` GC-14). |
| **A-B2** | **PASS** | Tray adalah flex child in-flow (`.tray{flex:none…}`, `prototype.html:189`), tanpa `position:fixed`/overlay panel; tidak ada `accessibilityViewIsModal`. Collapsed = 32 px (`.gc-head{height:32px}`); expanded `.gc-body` 196–290 px, ≤40% dari 820. Di app 1100×700 footer inspector berada di dalam frame (foot bottom 872 ≤ app bottom 873). Catatan page-wrapper di R1-06. |
| **A-B3** | **PASS** | Prototipe tidak memasang trap: 20× Tab dari header panel → 9 fokus di dalam tray, sisanya keluar ke toolbar/kontrol dokumen (Playwright). `Esc` **tidak** menutup saat fokus di luar tray, dan menutup saat fokus di dalam. Fokus setelah check selesai dipindah ke `Check again`/`Check result` sesuai `a11y-keyboard.md` §2 (bukan “diam-diam”). |
| **A-B4** | **PASS-WITH-CAVEAT** | Semua state wajib punya bukti: empty GC-01, loading GC-02, running GC-04, passed GC-05 (+GC-12 dark), not-yet GC-06, cancelled GC-07; load-error CROP-GC15, result-changed CROP-GC16, hints GC-08, collapsed GC-10, reset GC-09. Caveat: transisi “Check again” dari Passed tidak berfungsi (R1-03). |
| **A-B5** | **PASS** | `challenge-content.md` §1: validator menerima `ExecutionTable` + `[ColumnSpec]` + generation token; tidak membaca urutan node/nama operation/event klik (§1.1). Tipe check deklaratif (§1.3), target selected non-input/terminal dengan alasan disabled (§1.2), epoch handling (§1.4), read-only/no auto-Apply (§1.5). Tidak ada check yang membaca `NodeKind`. |
| **A-B6** | **PASS** | Recompute Python dari `spikes/fixtures/dirty.csv`: 20.000 → 19.024; unik 19.024; dupes 976; apple 14.336 / banana 4.688; date NULL 6.394; num NULL 1.938; non-NULL 17.086; sum 849.040,38. C2 dari aturan `SnapshotFixture`: 400 kiri, 180 kanan, matched 153, unmatched left 247, right-only 27, inner 153, full 427, 0 duplicate group. C3 ditandai **PENDING/design data**, bukan Phase 0 (`challenge-content.md` §4 header; README §4). |
| **A-B7** | **FAIL** | J-01/J-02 tidak “hanya menambah dua opsi”. (a) Blok **Key pairs** + **Add key pair** yang ada di WF-04 FROZEN hilang seluruhnya dari J-01/J-02 — `grep "Key pairs"`/`"Add key pair"` di addendum = 0 hit; (b) urutan footer berubah dari FROZEN `Preview join › Run › Apply` menjadi `Preview join › Apply › Run`; (c) copy berubah dari `NULL keys never match.` menjadi `Null keys never match.` (huruf besar/kecil) dan tidak lagi bold. Bandingkan `docs/design/workspace/wireframes.html:2072–2105` dengan `addendum/wireframes.html:1400–1435` (J-01) dan `:1488–1522` (J-02). Caption J-01 justru mengklaim “key pair” ada. |
| **A-B8** | **PASS-WITH-CAVEAT** | J-03 right: 400/180, Matched left 153, Matched right 153, Unmatched left 247, Unmatched right 27, 0/0, `Output rows (all right) 180`; J-04 full: `Output rows (both sides) 427`, helper `153 + 247 + 27 = 427`, nullability. Aturan `_right`/drop key tetap ada di teks (`join-selector.md` §2.1/§2.3/§2.4; C2 hints), tetapi **tidak ada frame** yang memperlihatkan `_right` karena C2 hanya punya collision key yang dibuang (0 collision nama lain). Caveat R1-08. |
| **A-B9** | **PASS-WITH-CAVEAT** | Semua kontrol panel/selector punya jalur keyboard (Tab/Enter/Space; `⌘⇧G`; Esc) dan label/aria: `aria-label="Join type"`, `aria-pressed`, status/announcement di `a11y-keyboard.md` §3–§7; target `.gc-btn`/`.seg4`/`.jstat` ≥24 px. Caveat: handler panah join dipasang di seluruh `#joinApp`, bukan hanya saat fokus di selector (R1-04). |
| **A-B10** | **PASS** | `git show --stat 2cb510c` = 9 file, semua di `docs/design/p5/addendum/` (+4.549 baris); `git status --porcelain` kosong. Header addendum `DRAFT — BUKAN FROZEN`, dan README §7 secara eksplisit tidak mengklaim FROZEN/sign-off. Tidak ada perubahan `FROZEN.md`/`tokens.md`/`Sources`/`Tests`. |
| **A-B11** | **PASS** | Tidak ada `http://`, `https://`, `<link>`, CDN/font eksternal di kedua HTML; semua CSS/JS/SVG inline, dapat dibuka `file://` offline. Chrome memuat dengan 0 `pageerror`. |
| **A-B12** | **FAIL** | (a) Start tidak punya konfirmasi: `startChallenge()` langsung `state.active=…; state.phase='loading'` (`prototype.html:587–597`), padahal empty-state copy menjanjikan “Starting one replaces the current flow after confirmation” dan G3 mensyaratkan konfirmasi bila flow berisi konten; tidak ada frame/dialog Start-confirmation dan flow yang dipertahankan setelah `Change` tidak dimodelkan. (b) Check memang read-only, dan kind change memang staged (banner `Unapplied changes`, tanpa auto-run) — dua bagian ini lulus. |

---

## Tabel A-N1 … A-N14 (non-blocking / caveat)

| ID | Status | Catatan |
|---|---|---|
| A-N1 | PASS-WITH-CAVEAT | Copy English konsisten dan istilah engine dipertahankan, **kecuali** `Null keys` vs `NULL keys` yang juga masuk A-B7. |
| A-N2 | PASS-WITH-CAVEAT | App 1100×700: 2 kolom + hints full-width, 8 stat 2 kolom, footer di dalam frame, body tidak perlu scroll. Page wrapper menambah 24 px padding sehingga `document.scrollWidth` = 1.124 pada viewport 1.100 dan footer baru terlihat setelah scroll halaman (R1-06). |
| A-N3 | PASS | Dark memakai blok token dark; screenshot /tmp dan computed background `rgb(30,30,30)`; chip/check/hint memakai `*-text`, `NULL` dimono-kan, tidak ada warna mentah sebagai teks. |
| A-N4 | PASS | Empty state = 3 baris ringkas, C3 memakai chip `Dataset pending` + tooltip Q-C1; dapat dipindai <5 detik. |
| A-N5 | PASS | Objective/expected dibatasi 3–4 baris; hints area scroll; panel tidak penuh. |
| A-N6 | PASS-WITH-CAVEAT | Check list expected→actual per baris; failed memakai ikon + `warning-text`, bukan warna saja. Tidak ada skor persentase. |
| A-N7 | PASS | Hint 1–2 tidak menyebut operasi persis; hint 3 menyebut dedupe/unpivot/aggregate secara umum, bukan konfigurasi atau urutan node. |
| A-N8 | PASS-WITH-CAVEAT | Dialog reset: copy jelas, `Cancel` fokus default, Esc = Cancel, undo `⌘Z` disebut. Tetapi implementasi prototipe adalah `role="alertdialog"` kustom, bukan native alert seperti klaim G13 (R1-07). |
| A-N9 | PASS | Helper right/full tenang, menjelaskan NULL dan nullability tanpa menakut-nakuti; tidak ada Venn. |
| A-N10 | PASS | `Full` di segmen; `Full outer` di kind line, helper, dan AX value; konsisten. |
| A-N11 | PASS | Kontrol simulasi diberi label “Prototype only” (`simSelect`, checkbox duplicate); kontrol dokumen terpisah dari shell. |
| A-N12 | PASS | Tidak ada klaim screenshot PNG; bukti berupa frame/crop HTML, sesuai batas S2. |
| A-N13 | PASS | Angka C3 konsisten di README (§4), `challenge-content.md` §4.2, dan prototipe (7.197,87 … 7.752,08; 76.458,22); ditandai design data. |
| A-N14 | PASS-WITH-CAVEAT | State inventory tidak memuat state dekoratif; J-13/J-14/J-15 eksplisit merujuk FROZEN, J-16 dicatat “bukan frame”. Caveat: klaim “tidak ada state tanpa bukti” benar untuk GC/J, tetapi bukti interaktif Passed→Check again cacat (R1-03). |

---

## Temuan

### R1-01 — BLOCKER (A-B7): J-01/J-02 menghilangkan Key pairs dan mengubah footer/copy FROZEN

**Severity:** blocking. **Bukti:** WF-04 FROZEN memuat `Join type` 2 opsi, `Key pairs` +
`Add key pair`, hint NULL, 7 stat, footer `Preview join / Run / Apply`
(`docs/design/workspace/wireframes.html:2072–2105`). J-01/J-02 hanya memuat Inputs, Join type
4 opsi, Diagnostics, hint, footer; `Key pairs`/`Add key pair` tidak ada sama sekali, footer
menjadi `Preview join / Apply / Run`, dan copy menjadi `Null keys never match.`
(`addendum/wireframes.html:1400–1435`, `:1488–1522`). Caption J-01 di baris 1432 mengklaim
“key pair” — bertentangan dengan markup.
**Dampak:** baseline inner/left yang menjadi acuan P5-007 tidak dapat dipakai sebagai diff
“hanya 2 opsi bertambah”; implementasi bisa kehilangan editor key pair atau mengubah urutan
aksi tanpa sadar.
**Rekomendasi:** lengkapi J-01/J-02 dengan blok Key pairs + Add key pair persis WF-04, kembalikan
urutan footer `Preview join › Run › Apply`, dan samakan copy `NULL keys never match.` (bold).
Perbaiki juga prototipe `renderJoin()` agar sama. Ulangi diff J-01/J-02 vs WF-04 sebelum FROZEN.

### R1-02 — BLOCKER (A-B12/G3): Start mengganti flow tanpa jalur konfirmasi

**Severity:** blocking. **Bukti:** `startChallenge()` langsung memuat dataset dan mengganti
flow (`prototype.html:587–597`); tidak ada dialog/step konfirmasi Start, dan `Change`
mengosongkan state tanpa memodelkan flow yang dipertahankan. Empty-state copy menyatakan
“Starting one replaces the current flow after confirmation” (`challenge-content.md` §5;
`README.md` G3). Tidak ada frame GC untuk Start-confirmation.
**Dampak:** risiko data-loss yang justru ingin dicegah G3; bukti `[UI]` tidak akan bisa
menunjukkan konfirmasi karena tidak pernah ada di prototipe.
**Rekomendasi:** tambahkan dialog/step “Replace current flow?” (Cancel default, undo disebut)
untuk Start saat flow berisi konten, plus frame/crop dan jalur prototipe; atau nyatakan tegas
bahwa Start hanya berlaku pada flow kosong dan hapus janji konfirmasi dari copy. Pilih satu,
jangan biarkan copy dan perilaku berbeda.

### R1-03 — MAJOR: “Check again” setelah Passed adalah no-op

**Severity:** major (state transition / bukti interaktif). **Bukti:** `checkResult()` hanya
menerima phase `ready|fail|cancelled|changed`, tidak `passed`
(`prototype.html:599–608`). Setelah Passed, tombol `Check again` memanggil handler yang
langsung return; Playwright: pilih simulasi fail lalu klik `Check again` → tetap `Passed`.
**Dampak:** state inventory GC-07 mencantumkan aksi `Check again`, dan `[UI]` P5-006 wajib
membuktikan pass/fail/epoch; prototipe tidak dapat menunjukkan re-check setelah lulus.
**Rekomendasi:** izinkan `passed` pada guard, atau ganti tombol menjadi aksi eksplisit yang
menghapus hasil lama; tambahkan tes walkthrough Passed → Check again → Not yet.

### R1-04 — MAJOR: panah join menangkap seluruh view, bukan hanya selector

**Severity:** major (AX). **Bukti:** `keydown` ArrowLeft/ArrowRight dipasang pada `#joinApp`
(`prototype.html:743–750`); Playwright memfokuskan `Preview join` lalu ArrowRight → kind
berubah `Inner → Left` dan draft menjadi dirty. Pengguna yang menekan panah saat menjelajah
inspector/scroll akan mengubah konfigurasi tanpa niat.
**Rekomendasi:** scope handler ke `.seg4`/fokus di dalam `[role="group"]` selector; jangan
mengubah kind saat fokus di luar selector.

### R1-05 — MINOR: J-05 menampilkan warning many-to-many dengan 0/0 duplicate

**Severity:** minor. **Bukti:** J-05 memakai `Duplicate key groups 0 / 0` tetapi menampilkan
banner “example state” + `Applies to right and full joins too.` (`wireframes.html` J-05;
`state-inventory.md` J-05). Label “example” jujur, tetapi warning tidak mungkin muncul pada
fixture C2; reviewer/owner bisa salah mengira warning ini bagian dari happy path.
**Rekomendasi:** pertahankan label example, tetapi tambahkan kalimat bahwa fixture C2 0/0 dan
warning hanya untuk duplicate di kedua sisi; atau pindahkan ke frame terpisah dengan angka
duplicate contoh yang konsisten.

### R1-06 — MINOR: page wrapper prototipe overflow pada 1280/1100

**Severity:** minor (artefak viewer, bukan produk). **Bukti:** body padding 24 px + app 1280 px
→ `scrollWidth` 1.304 pada viewport 1.280. Pada viewport 1.100×700 dengan app `.min`, app
sendiri 1.100×700 dan footer di dalam frame terlihat (bottom 872 ≤ 873), tetapi halaman
memiliki `scrollWidth` 1.124 dan app mulai di y≈173 sehingga footer baru terlihat setelah
scroll halaman.
**Rekomendasi:** beri `body{padding:0}` atau wrapper `max-width:100%` untuk screenshot
1100×700, atau nyatakan bahwa yang dimaksud “1100×700” adalah frame app, bukan viewport page.

### R1-07 — MINOR: reset memakai dialog kustom, bukan native alert

**Severity:** minor. **Bukti:** `resetFlow()` merender `role="alertdialog"` di `#resetDialog`
(`prototype.html:611–618`), sedangkan README G13/checklist G13 menyebut native alert. Copy,
default Cancel, Esc, dan undo sudah benar.
**Rekomendasi:** selaraskan klaim (“native alert or equivalent modal alert”) atau ubah prototipe
menjadi alert native saat implementasi; jangan mengklaim native kalau buktinya kustom.

### R1-08 — MINOR: `_right`/drop key hanya terbukti sebagai teks

**Severity:** minor. **Bukti:** aturan `_right` dan drop key ada di `join-selector.md`
§2.1/§2.4 dan hint C2, tetapi C2 tidak punya collision nama selain `customer_id` (yang dibuang),
sehingga tidak ada frame yang memperlihatkan `name_right`. A-B8 menuntut `_right`/drop key
“tetap”; secara dokumen benar, secara visual belum.
**Rekomendasi:** tambahkan crop contoh collision nama di P5-007 (bukan harus di addendum ini),
atau catat eksplisit bahwa `_right` hanya diuji di level engine/test P5-007.

---

## Jawaban Q-C1 … Q-J1

| # | Jawaban reviewer | Blocking untuk FROZEN? |
|---|---|---|
| **Q-C1** | C3 memang tidak ada di Phase 0 dan sudah ditandai jujur. Jangan pernah menyebut C3 “Phase 0”. | **Blocking untuk C3**, bukan untuk shell panel. FROZEN boleh mencatat C3 sebagai pending hanya bila owner menerima fixture data-only 12×14 ditambahkan sebelum `[UI]` P5-006; jika tidak, C3 harus di-re-scope. |
| **Q-C2** | Start/Reset mengganti flow + undo + konfirmasi adalah keputusan yang wajar, tetapi konfirmasi Start belum ada di artefak (R1-02). | **Ya** — sampai jalur konfirmasi Start terlihat di prototipe/frame. |
| **Q-C3** | “Selected non-input result + fallback terminal” adil, asal target line dan alasan disabled terlihat. | Tidak; caveat copy/disabled state. |
| **Q-C4** | Flag di header Flow Outline + menu + `⌘⇧G` cukup ditemukan, terutama dengan tooltip; toolbar tidak perlu diubah. | Tidak; caveat discoverability, uji di `[UI]`. |
| **Q-C5** | Urutan right/full harus deterministik; UI harus menampilkan urutan engine, bukan mengarang. | **Blocking untuk P5-007 engine**, bukan untuk kontrak UI; jangan FROZEN-kan janji urutan yang belum ada. |
| **Q-C6** | `Full` di segmen, `Full outer` di kind line/helper/AX sudah konsisten. | Tidak. |
| **Q-C7** | Alert modal untuk Reset yang user-invoked dapat diterima; non-blocking panel tetap terjaga. | Tidak; caveat R1-07 (native vs kustom). |
| **Q-C8** | Nullability cukup di helper + `NULL` di Preview; export mengikuti schema engine. | Tidak. |
| **Q-C9** | Progress session-only dan Learner Mode independen dapat diterima; catat progres hilang saat restart. | Tidak. |
| **Q-C10** | Tidak perlu modal migrasi; notice schema v5 dapat diputuskan di P5-007. | Tidak. |
| **Q-C11** | `Not yet` + `warning-text` + ikon tepat; ini bukan error aplikasi. | Tidak. |
| **Q-C12** | `Matched right = rightRows − unmatchedRightRows` exact dari counter yang ada; tidak perlu field baru. | Tidak. |
| **Q-J1** | `_right` + drop key kanan persis FROZEN W6; tidak ada aturan baru. | Tidak; butuh contoh visual di P5-007 (R1-08). |

---

## Verifikasi yang dijalankan + batasan

**Dijalankan:**

1. `git show --stat 2cb510c` (9 file addendum, +4.549), `git status --porcelain` kosong,
   `git log --oneline -3`. Tidak ada file FROZEN/Sources/Tests yang tersentuh.
2. Recompute Python: C1 `dirty.csv` (20.000/19.024/976, apple 14.336, banana 4.688, NULL date
   6.394, NULL num 1.938, sum 849.040,38); C2 aturan `SnapshotFixture` (400/180/153/247/27,
   inner 153, full 427, 0 duplicate group). C3 dicek sebagai design data, bukan Phase 0.
3. `grep` tipografi/warna: hanya 11/12/13/16/20; hex/rgba hanya blok token; tidak ada
   `--prop-*`/slate/plum; GC-14 neutral `text-secondary`.
4. `tidy -utf8 -qe` pada kedua HTML: **tidak bersih** karena tidy macOS 5.x tidak mengenali
   elemen HTML5 (`header`, `nav`, `aside`, `section`, `figure`, `figcaption`) dan melaporkannya
   sebagai “not recognized”. Tidak ditemukan mismatched/unclosed tag; Chrome memuat keduanya
   dengan 0 `pageerror`. Jadi “no structural errors” terpenuhi secara parser browser, bukan
   secara tidy lawas — ini batasan alat, bukan klaim lulus tidy.
5. Playwright + Chrome `/Applications/Google Chrome.app/Contents/MacOS/Google Chrome`
   (headless, `file://`): buka panel `⌘⇧G`, Start C1, passed, not-yet, cancel, reset
   alert/Cancel/Esc, hints 1–3, collapse, ganti Inner/Left/Right/Full, Tab 20× (tidak trap),
   Esc di dalam/luar, toggle 1280/1100, dark. 0 `pageerror`.
6. 1100×700: app frame 1.100×700, footer inspector di dalam frame terlihat, body tanpa scroll;
   page wrapper overflow 24 px (R1-06).
7. Cek silang `docs/design/p5/review-checklist.md` §7, `docs/design/FROZEN.md` §P5,
   `docs/design/tokens.md` §1/§4, `docs/handoff/P5-next.md` S2, dan baris `TASK-P5-DESIGN-2`
   di `docs/implementation/TASKS.md`.

**Tidak dapat diverifikasi dari artefak (batasan):**

- AX native/VoiceOver, `accessibilityViewIsModal` di SwiftUI, dan kontras alat ukur — addendum
  hanya rencana; bukti wajib saat `[UI]`.
- Validator nyata/engine, schema v5, migrasi/backup, dan `_right` collision di runtime.
- Klik/urutan node sebagai bukti pass: prototipe memakai simulasi “Correct/Incorrect result”,
  bukan validator; ini sesuai batas desain, bukan bukti implementasi.
- Semua angka C1/C2 dihitung dari fixture; C3 tidak dijalankan engine.

---

## Rekomendasi untuk owner visual sign-off

**Belum siap.** Jangan catat entri FROZEN addendum pada `docs/design/FROZEN.md` sampai:

1. **R1-01** diperbaiki: J-01/J-02/prototipe memulihkan Key pairs, urutan footer FROZEN, dan
   copy `NULL keys`; diff vs WF-04 hanya dua opsi selector.
2. **R1-02** diputuskan dan dibuktikan: Start-confirmation untuk flow berisi konten, atau
   batas eksplisit “Start hanya untuk flow kosong” + copy disesuaikan.
3. **R1-03** diperbaiki agar `Check again` setelah Passed berfungsi; walkthrough Passed →
   Check again → Not yet ditambahkan.

Setelah tiga itu, reviewer merekomendasikan **PASS-WITH-CAVEATS** dengan caveat R1-04…R1-08
(scoping panah join, page-wrapper overflow, dialog reset, `_right` visual, J-05 example state)
dan Q-C1/Q-C5 sebagai keputusan owner/P5-007. Owner dapat meng-FROZEN addendum dengan caveat
itu; tanpa perbaikan R1-01/R1-02, reviewer tidak dapat merekomendasikan sign-off.
