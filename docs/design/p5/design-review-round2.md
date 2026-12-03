# P5 Design Spike — Independent Review Round 2

> **Reviewer:** `p5-review2` (agent terpisah; §7 `docs/EXECUTION_PROTOCOL.md`) · **Tanggal:** 2026-12-03
> (Asia/Jakarta) · **Baseline review:** commit `5b2244d` (revisi 1 P5-DESIGN; review round 1 FAIL
> 5B/8M/4M). **Scope:** delta `docs/design/p5/` terhadap round 1 + kontrak `docs/phase-5/p5-001-aggregate.md`,
> `p5-002-unpivot.md`, kode Domain/Execution read-only, `docs/design/tokens.md`, `docs/design/FROZEN.md`.
> **Mode:** read-only. Tidak ada artefak desain, `Sources/`, `Tests/`, `docs/implementation/`,
> `tokens.md`, atau `FROZEN.md` yang diubah. Tidak ada `git add`/commit.
> **Metode:** pembacaan artefak + render/ukur/interaksi headless Chrome (CDP) pada
> `prototype.html`, `wireframes.html`, `state-crops.html`; JS dijalankan dari halaman itu sendiri,
> tanpa server dan tanpa engine. Tidak ada klaim screenshot/estetika subjektif.
> **Status FROZEN:** tidak ada. Review ini tidak menutup FROZEN; itu keputusan owner.

---

## 1. Verdict

**FAIL** — **2 blocking, 2 major, 2 minor masih terbuka** dari R-01…R-17; **11 temuan round 1
tertutup**; **2 temuan baru minor** (R2-01, R2-02).

| Severity | Terbuka | ID |
|---|---:|---|
| **blocking** | **2** | R-03, R-04 |
| **major** | **2** | R-07, R-08 |
| **minor** | **2** | R-14, R-17 |
| **baru (minor)** | **2** | R2-01, R2-02 |

**Kenapa FAIL, bukan PASS-WITH-CAVEATS:** dua temuan blocking round 1 belum benar-benar tertutup.
R-04 masih melanggar C5/FROZEN W3 (role `type/mono` 11 dipakai dan didokumentasikan, padahal
`tokens.md` hanya punya mono 12; counts node wireframe masih 11). R-03 masih membuat klaim state
yang tidak benar: Aggregate Apply tidak menandai downstream stale, Unpivot Apply menulis
“downstream are stale” tetapi Output tetap `idle`, dan **Run pada Aggregate membuka layar Preview**
dengan teks “Nothing has run”. Dua major (R-07 traceability, R-08 angka) juga masih terbuka dan
justru menjadi bukti bahwa klaim “44/44 state” dan “angka sudah direkonsiliasi” di respons tidak
sesuai artefak. Arah desain (Arah A inline coach, staged Preview/Apply, token FROZEN) tetap kuat;
yang gagal adalah evidence dan beberapa kontrak copy/state — bukan konsepnya.

**Tidak ada klaim FROZEN** dan tidak ada card `[UI]` yang boleh dibuka. Q1 tetap keputusan owner
(pending, bukan defect).

---

## 2. Status R-01…R-17

| ID | Sev r1 | Status round 2 | Bukti ringkas |
|---|---|---|---|
| R-01 | B | **CLOSED** | D12 = info auto-suffix (`review-checklist.md:26`); WF-12 satu error `avg_total` hilang + satu info `count → count_2`, field `name` tidak lagi `.input err` (`wireframes.html:1393-1481`); flow B23/ST-27 info, bukan error. |
| R-02 | B | **CLOSED** | 15 crop ada dan ID-nya tepat (ST-02/06/10/11/13/19/21/22/25/30/31/33/37/41/44); trigger terlihat (running, cancelled, overflow, bypass, NULL/`""`, Learner off). Klaim global “44/44” di §8 **tidak benar** → R-07. |
| R-03 | B | **OPEN** | Learner off, dismiss/reopen, Learn dinamis, Unpivot Preview/Apply/Run sudah benar. Sisa: Aggregate Apply tidak menandai downstream stale; Unpivot Apply mengklaim downstream stale tetapi Output `idle`; **Run Aggregate = layar Preview** (“Nothing has run”). Detail §3.1. |
| R-04 | B | **OPEN** | `token-mapping.md:30,60,79,82,83` dan `prototype-hooks.md:63` masih `type/mono` 11; `tokens.md:99-103` hanya mono 12; `wireframes.html:126` counts node mono 11 (264 teks mono 11 terukur), sedangkan FROZEN W3 (`FROZEN.md:99`) menetapkan counts mono 12. Detail §3.2. |
| R-05 | B | **CLOSED** | WF-06 memakai `operation.columnNotFound` (`wireframes.html:884`); flow §5.7 memuat `operation.columnNotFound`/`operation.invalidConfiguration` (`flow.md:269-270`); tidak ada `aggregate.unknownColumn` di artefak. |
| R-06 | M | **CLOSED** | Klaim “P5-002 not built” hilang; note menyebut landed `3fa6c7e`, schema v4, 407/407 (`wireframes.html:1790`; `state-inventory.md:115`; `README.md:7-8`). |
| R-07 | M | **OPEN** | Tag/index masih memetakan state ke frame yang tidak menunjukkannya (WF-02→ST-04/17, WF-03→ST-34, WF-05→ST-07/18, WF-06→ST-14, WF-10→ST-23, WF-13→ST-40); ST-14/17/18 tidak punya bukti di artefak mana pun. Flow ID B1–B28 dan duplikat ST-27 sudah benar. Detail §4.1. |
| R-08 | M | **OPEN** | `30 × 4` muncul di 9 frame yang memakai skenario 9×5 (Unpivot) sementara Output `18 × 5`; WF-05 memakai 15 grup tetapi tetap ditag ST-18 (1.240 grup); Apply setelah Preview menurunkan node Unpivot `18 × 5 → 9 × 5`. Detail §4.2. |
| R-09 | M | **CLOSED** | Copy `nullGroupKeys` memakai **baris** (“3 rows have a NULL key”), bukan grup; `nullMeasure` = “NULL for every group” (`flow.md:242-243`; `state-inventory.md:36-38`; WF-05 `wireframes.html:770`); sesuai `AggregateExecutor.swift:255-273`. |
| R-10 | M | **CLOSED** | Target terukur ≥24 (small 24, remove 24×24, hint Dismiss 48,63×24, Learn 24×24); tab punya `aria-controls`/panel `aria-labelledby`; roving tabindex + Arrow/Home/End berfungsi; Learn dinamis (`aria-controls=unCard`, label Unpivot) dan toggle buka/tutup. |
| R-11 | M | **CLOSED** | Keputusan owner tertulis: draft editable, Apply/Preview disabled saat run (ST-06 `state-inventory.md:35`; flow B6 `flow.md:91`); CROP-06 menampilkan running + disabled footer. |
| R-12 | M | **CLOSED** | Empat node terukur **168×72**; badge kanan-atas (top 8–9, right 8–9); proposal ditandai dashed outline + legend, bukan `display:none`. |
| R-13 | M | **CLOSED** | `td.null` memakai `text-secondary` (`wireframes.html:190`; `state-crops.html:90`); CROP-33 terukur `rgb(95,95,100)` mono 12 untuk `NULL` dan `""`; flow/token-mapping/ST-33 diperbarui. |
| R-14 | m | **OPEN** | `a11y-keyboard.md:158-160` masih 6,22/9,64 pada label “tint warning 12%” dan 6,35/6,39 pada label “surface-muted”; hitung ulang WCAG = **5,64/7,64** dan **5,82/5,34**. |
| R-15 | m | **CLOSED** | Footer prototype menyatakan data statis dan tidak ada engine call (`prototype.html:531-533`), header tetap. |
| R-16 | m | **CLOSED** | README D1–D19; checklist merujuk a11y §1–§8; skor 4,30/3,75/2,65 (dihitung ulang dari bobot: cocok); baseline spike vs review dipisah (`wireframes.html:245`). |
| R-17 | m | **OPEN** | WF-09 masih merender **9 baris** (`wireframes.html:1166-1174`) tetapi copy “8 of 12 visible” (`:1176`); container `max-height:190px` (`:1165`), bukan 224/8 baris. |

---

## 3. Blocking yang masih terbuka

### 3.1 R-03 — [blocking, OPEN] Apply/Run prototype masih tidak jujur untuk Aggregate; downstream stale tidak pernah ditampilkan

**Lokasi:** `prototype.html:595-609` (`applyState`), `:621-624` (banner Unpivot), `:764-765`
(Aggregate Apply), `:770` (Unpivot Apply), `:774-779` (`#runBtn`); kontrak `flow.md:90-94`
(B5/B9), `state-inventory.md:34-35` (ST-05/ST-06), D14 `review-checklist.md:28`.

**Bukti interaksi headless (klik nyata pada DOM):**

| Aksi | Harapan (D14/flow B5) | Aktual |
|---|---|---|
| Aggregate Preview → Apply | node Aggregate + **downstream stale**; banner “Applied — run to update” | Aggregate `stale`; Unpivot tetap `draft`; banner tetap “Unapplied changes” (`unBanner`) |
| Unpivot Apply | Unpivot + downstream stale; banner “Applied — run to update” | Unpivot `stale`; banner berbunyi “The step and downstream are stale”, tetapi Output `idle`/`—` (`outBadge=idle`, `outCounts=—`) → klaim banner salah |
| Aggregate Run (`#runBtn` di ag-config) | running → result Aggregate | membuka `panel-ag-preview` dan menampilkan “Preview only · nothing has run”; **Run = Preview** untuk Aggregate |
| Unpivot Preview | Preview only, output `—` | benar (18×5 preview, Output `—`) |
| Unpivot Apply | “Applied — run to update” (bukan Run completed) | benar (banner + stale) |
| Unpivot Run | “Run completed”, 18×5 | benar (Aggregate `ok`, Unpivot/Output 18×5) |

Perbaikan Learner (default off, card/hint disembunyikan, Dismiss menghilangkan card, Learn
membuka lagi, hint dismiss/reopen) sudah benar dan **tidak perlu dikembalikan**. Yang tersisa
adalah transisi Apply/Run: tambahkan state downstream stale yang benar (Aggregate Apply → Unpivot
stale; Unpivot Apply → Output stale) dan jangan memakai layar Preview sebagai hasil Run Aggregate.
Jika Aggregate Run belum punya layar result di golden path, tampilkan running/queued + status yang
jujur atau disable Run pada state itu — jangan menampilkan “Nothing has run” setelah Run.

### 3.2 R-04 — [blocking, OPEN] `type/mono` 11 masih ada di dokumentasi dan counts wireframe; klaim “mono 11 → 12” tidak diterapkan

**Lokasi:** `token-mapping.md:30` (Hints chip), `:60` (type chip), `:79` (type chip),
`:82` (selection count), `:83` (kept columns); `prototype-hooks.md:63` (`UN.columns.count`);
`wireframes.html:126` (`.node .f` mono 11); pembanding `tokens.md:99-103` (hanya `type/mono` 12)
dan `FROZEN.md:99` (W3: “counts mono 12”).

**Bukti:** diff `0db84e5..5b2244d` hanya mengubah baris NULL di `token-mapping.md`; lima baris
`type/mono 11` di atas tidak berubah, dan `prototype-hooks.md:63` juga masih `mono 11`. Render
headless menemukan **264 elemen teks mono 11 px** di 15 frame wireframe, termasuk semua baris
counts node (`7,992 × 12`, `9 × 5`, `18 × 5`). Ukuran produk memang hanya {11,12,13,16} —
jadi tidak ada ukuran 9/10/10,5/15 baru — tetapi role yang diklaim sebagai token FROZEN
(`type/mono 11`) tidak ada di `tokens.md`, dan counts node melanggar FROZEN W3 yang eksplisit
meminta mono 12. Ini persis temuan R-04 round 1 dan belum tertutup.

**Perbaikan:** ganti lima baris `type/mono 11` di `token-mapping.md` dan `prototype-hooks.md:63`
menjadi `type/mono` 12 (atau `type/caption` 11 bila memang caption, bukan mono); ubah
`wireframes.html:126` menjadi `font-size:12px`; pertahankan set ukuran 11/12/13/16. Jangan
menambah role mono baru.

---

## 4. Major yang masih terbuka

### 4.1 R-07 — [major, OPEN] Tag frame/§8 masih mengklaim state yang tidak ditampilkan; tiga state tidak punya bukti

**Lokasi:** state index `wireframes.html:272-278`; tag frame `:377`, `:487`, `:698`, `:801`,
`:1187`, `:1491`; traceability `state-inventory.md:137-160`; klaim “44 state, 44 bukti”
`state-inventory.md:133` dan “44/44” `design-review-round1-response.md:55`.

**Bukti (dibaca + dicek di DOM):**

| State yang diklaim | Frame yang diklaim | Isi frame sebenarnya |
|---|---|---|
| ST-04 Preview clean | WF-02 | Config **dirty** (“Unapplied changes”), tab Config, tanpa tabel preview/`Preview only` → bukan ST-04 |
| ST-17 output name collision | WF-02 | Output columns `channel/status/count/sum_total/avg_total`; tidak ada `sum_total_2`/collision note |
| ST-34 card collapsed | WF-03 | Card **expanded** (What/Why/Before-after/Caution tampil); collapsed hanya ada di WF-02, bukan yang dirujuk |
| ST-07 succeeded (clean) | WF-05 | Badge node `warn` + hint warning; bukan succeeded tanpa warning |
| ST-18 many groups (1.240) | WF-05 | “Sample 5 of 15 groups”; tidak ada `1,240 groups`/`Showing 100 of 1,240` |
| ST-14 unsupported measure | WF-06 | Hanya error kolom `status` hilang; tidak ada `sum(status)`/`min(active)`/“needs a numeric column” |
| ST-23 preview clean Unpivot | WF-10 | Config dirty (“Unapplied changes”), tanpa tabel preview; hanya prototype yang valid |
| ST-40 stale hint | WF-13 | Card/hint **dismissed**; tidak ada hint “This result is stale. Run to update it.” |

**ST-14, ST-17, dan ST-18 tidak punya bukti di artefak mana pun.** `state-inventory.md:162`
bahkan mengakui “ST-14 memakai frame error WF-06 (jenis validasi yang sama)” — itu bukan trigger
ST-14. Dengan demikian klaim “44 state, 44 bukti” dan “44/44” salah; R-B6 masih gagal. Flow ID
B1–B28 dan duplikat ST-27 sudah benar — jangan diubah lagi.

**Perbaikan:** tambahkan crop/frame nyata untuk ST-14 (sum string/min boolean), ST-17
(`sum_total → sum_total_2`), ST-18 (1.240 grup + “Showing 100 of 1.240”); perbaiki tag WF-02 →
ST-04/17 dihapus atau ganti dengan state yang benar; WF-03 → ST-35/38 (ST-34 ke WF-02); WF-05 →
ST-08 (ST-07 ke WF-10; ST-18 ke crop baru); WF-06 → ST-12/32 (ST-14 ke crop baru); WF-10 →
ST-24 saja atau tambah preview; WF-13 → ST-36/39 (ST-40 ke prototype/hint stale yang nyata);
perbarui §8 dan hapus klaim 44/44 sampai benar.

**Rubrik §7.1:** R-B1 **FAIL** (R-04), R-B6 **FAIL** (R-07: ST-14/17/18 tanpa bukti), R-B9
**FAIL** (R-08: `30 × 4` di skenario 9×5); R-B2, R-B3, R-B4, R-B5, R-B7, R-B8 **PASS**
(card/hint in-flow tanpa timer; copy NULL/nama sesuai kontrak; mixed-type eksplisit; keyboard
path ada; tidak ada klaim FROZEN dan `tokens.md`/`FROZEN.md` tidak berubah).

### 4.2 R-08 — [major, OPEN] `30 × 4` di skenario 9×5, dan angka Apply/Diagnostics masih berubah tidak konsisten

**Lokasi/bukti:**

- `wireframes.html` menaruh Unpivot `30 × 4` di frame yang Aggregate-nya `9 × 5` dan Output-nya
  `18 × 5`: WF-01 (`:336`), WF-02 (`:429`), WF-03 (`:539`), WF-04 (`:659`), WF-06 (`:853`),
  WF-07 (`:950`), WF-09 (`:1137`), WF-13 (`:1543`), WF-14 (`:1636`) — 9 frame. Baseline `0db84e5`
  tidak memuat `30 × 4` sama sekali; nilai ini masuk pada revisi. Hanya WF-05 (`:750,:757`) yang
  konsisten karena memakai skenario 15×4 → 30×4.
- WF-05 tetap ditag **ST-18** (1.240 grup) padahal isinya 15 grup (`:698,:775-783`). Ini
  mencampur skenario 9-grup dan 15-grup yang justru dilarang R-08.
- Prototype: setelah Unpivot Preview (`unCounts=18 × 5`) lalu Apply, `applyState` untuk
  `un-config` mengembalikan `unCounts=9 × 5` (`prototype.html:599`) — node turun dari 18×5 ke 9×5
  tanpa penjelasan, lalu Run mengembalikan 18×5.
- Prototype: setelah Run 18×5, membuka Diagnostics mereset canvas menjadi Aggregate `7,992 × 12`
  draft, Unpivot `9 × 5` draft, Output `—` (lihat R2-01).

**Perbaikan:** turunkan semua count dari satu model skenario per frame. Untuk frame 9-grup
(channel×status, 9×5, unpivot 2 kolom): Unpivot/Output harus `18 × 5`. Untuk frame 15-grup
(channel×discount, 15×4): `30 × 4` boleh, tetapi jangan dicampur dengan ST-18/1.240. Pertahankan
node count terakhir saat Apply (atau beri label “last result” yang jelas); jangan reset ke bentuk
input. Diagnostik harus mempertahankan status node saat ini.

---

## 5. Minor yang masih terbuka

### 5.1 R-14 — [minor, OPEN] Angka kontras masih dipasangkan ke permukaan yang salah

`a11y-keyboard.md:158` menulis `warning-text` pada tint warning 12% = 6,22/9,64, padahal 6,22/9,64
adalah `warning-text` di atas **surface**. Komposit 12% tint (dihitung ulang dengan WCAG 2.1)
= **5,64 light / 7,64 dark**. Baris `:160` menulis `text-secondary` pada `surface-muted` =
6,35/6,39, padahal itu nilai di atas surface; komposit muted = **5,82 / 5,34**. Semua masih
≥4,5 AA, tetapi label “terukur” tetap salah. Perbaiki angka atau pisahkan baris “diukur pada
surface” vs “tint/muted”.

### 5.2 R-17 — [minor, OPEN] WF-09 masih 9 baris, bukan 8

`wireframes.html:1166-1174` merender `order_id`, `customer_id`, `total`, `status`, `discount`,
`items`, `note`, `city`, `channel` = **9 baris**; copy `:1176` “8 of 12 visible”; container
`:1165` `max-height:190px` (bukan 224 px/8 baris). Perbaiki salah satu: tampilkan tepat 8 baris
dan `max-height:224px`, atau ubah copy menjadi “9 of 12 visible” dan jelaskan batas visualnya.

---

## 6. Temuan baru

### R2-01 — [minor] Diagnostics mereset count/badge canvas setelah run sukses

**Lokasi:** `prototype.html:591-593` (default `aggCounts/unCounts/outCounts`), `:657-685`
(`show()` memanggil `applyState()` dengan `current='diagnostics'` sehingga jatuh ke default).

**Bukti:** setelah Unpivot Run (`resultBanner` “Run completed”, Unpivot/Output 18×5), klik tab
Diagnostics → canvas menampilkan Aggregate `7,992 × 12` `draft`, Unpivot `9 × 5` `draft`, Output
`—` `idle`; tab Diagnostics sendiri benar (“No issues for this step”, tanpa kode palsu). Jadi
membuka tab read-only mengubah kebenaran state yang terlihat. **Perbaikan:** pertahankan status
node terakhir saat `current='diagnostics'` (jangan memakai default draft), atau render canvas
dari state model yang sama.

### R2-02 — [minor] “Hints (1)” tetap terlihat saat Learner Mode off dan klik-nya menyalakan Learner Mode

**Lokasi:** `prototype.html:414` (chip `#hintReopen` di body, bukan header), `:750-760`
(`hintReopen` men-set `learnerOn = true`), `:638-653` (`updateLearningUI` tidak menyembunyikan
chip saat learner off).

**Bukti:** dengan Learner off + hint sudah di-Dismiss, `#hintReopen` terlihat (“Hints (1) · show”);
klik → `aria-pressed` berubah `false → true`, card Aggregate/Unpivot muncul. Flow §4.2/ST-39
menempatkan `Hints (n)` di header dan D4/Q6 menyatakan toggle Learner Mode adalah kontrol
toolbar; reopen hint tidak boleh mengubah mode global. **Perbaikan:** tampilkan hint tanpa
menyalakan Learner Mode (mis. flag hint-sementara), dan pindahkan chip ke header sesuai flow.

---

## 7. Yang sudah tertutup — jangan dikembalikan

| ID | Bukti penutupan |
|---|---|
| R-01 | D12 info `_2`; WF-12 satu error + satu info; field `name` tidak error; flow B23/ST-27 konsisten. |
| R-02 | 15 crop nyata (ID tepat) + trigger; README tidak lagi mengklaim “15 frame semua state”. |
| R-05 | `operation.columnNotFound` di WF-06/WF-12; flow §5.7 memuat kode engine; tidak ada kode fiktif. |
| R-06 | Status P5-002 landed (`3fa6c7e`, schema v4, 407/407) di wireframes/state-inventory/README. |
| R-09 | NULL group = baris; `nullMeasure` = setiap grup; copy flow/state/WF-05/a11y selaras. |
| R-10 | Target ≥24 terukur; tablist ARIA + roving tabindex + Arrow/Home/End; Learn dinamis + toggle. |
| R-11 | Keputusan edit-saat-run tertulis di ST-06/flow B6 + CROP-06. |
| R-12 | Node 168×72 (4/4), badge kanan-atas, proposal dashed + legend. |
| R-13 | NULL secondary (wireframe/crop/flow/token-mapping); terukur `rgb(95,95,100)`. |
| R-15 | Footer prototype menyatakan static/no engine call. |
| R-16 | D1–D19, §1–§8, skor 4,30/3,75/2,65, baseline spike vs review. |

---

## 8. Pengukuran headless Chrome (bukti)

Viewport 1400×1200 untuk prototype/wireframes; WF-14 juga diukur pada frame 1100×700.
Chrome `--headless=new`, CDP, klik/`KeyboardEvent` di DOM.

| Objek | Hasil |
|---|---|
| Node prototype (4) | `168,00 × 72,00` semua; `.nodes` gap 10 → 4×168 + 3×10 = 702 dalam canvas 720 |
| Badge node | top 8–9 px, right 8–9 px (kanan-atas) |
| `.btn.small` | tinggi **24** (Add Data/Add Step/Run/Undo/Redo/Export/Learner) |
| `.rowline .x` (remove) | **24 × 24** |
| Hint `Dismiss` | **48,63 × 24** |
| Learn / tabs | Learn 24×24; tab ≥24 tinggi (padding 7) |
| Font prototype | `{16:2, 11:106, 13:52, 12:130}` — semua ∈ {16,13,12,11} |
| Font wireframes (15 frame) | `{16:30, 11:719, 13:537, 12:21}` — semua ∈ set; **tetapi** 264 teks mono 11 (R-04) |
| Font state-crops | `{12:60, 13:50, 11:87}` — semua ∈ set |
| WF-14 | frame **1100×700**; toolbar `scrollWidth=clientWidth=1098`; body 508/508; footer berakhir −1 px di dalam frame; tidak ada teks ter-clip |
| 15 frame 1280×820 | toolbar/main `scrollWidth=clientWidth`; frame 1278×818 client; tidak ada horizontal clipping |
| Prototype app | kotak app **1280×820**, `appScroll 1278×818`; halaman memakai padding 24 px sehingga dokumen 1304 px pada viewport 1280 (scroll halaman, bukan clipping internal app) |
| WF-09 | 9 rowline ber-checkbox di DOM; copy “8 of 12 visible” (R-17) |
| state-crops | 15 section `crop-02…crop-44`; node 168×72; `td.null` secondary mono 12 |

Catatan: pengukuran halaman prototype pada viewport 1280 menghasilkan scroll horizontal 24 px
karena padding halaman (bukan overflow di dalam app 1280×820). Tidak dihitung sebagai temuan
desain; jika owner ingin screenshot pas 1280×820, padding halaman perlu dikurangi.

---

## 9. Uji interaksi prototype (klik headless)

| # | Aksi | Hasil aktual | Status |
|---|---|---|---|
| 1 | Muat prototype | Learner `aria-pressed=false`; card/hint tersembunyi; note “Learner Mode is off” | PASS |
| 2 | Toggle Learner on | card collapsed Aggregate muncul (28 px) | PASS |
| 3 | Pindah ke Unpivot | Learn `aria-controls=unCard`, label “Learn about Unpivot”; hint stale muncul saat learner on | PASS |
| 4 | Learn buka/tutup | buka → `aria-expanded=true`; klik lagi → body collapse, header card tetap (learner on) | PASS |
| 5 | Dismiss card | card hilang; klik Learn → card muncul lagi | PASS |
| 6 | Dismiss hint | hint hilang; “Hints (1)” muncul | PASS (lokasi/mode: R2-02) |
| 7 | Reopen hint | hint kembali | PASS (menyalakan Learner: R2-02) |
| 8 | Aggregate Preview | panel preview, “Preview only · nothing has run”, 7.992→9 / 12→5 | PASS |
| 9 | Aggregate Apply | Aggregate `stale`; **Unpivot tetap `draft`**, banner “Unapplied changes” | FAIL (R-03) |
| 10 | Unpivot Preview | “Preview only · nothing has run”; Unpivot 18×5 preview; Output `—` | PASS |
| 11 | Unpivot Apply | “Applied — run to update”; Unpivot `stale`; **Output tetap `idle`/`—`** meski banner bilang downstream stale | FAIL (R-03) |
| 12 | Unpivot Run | “Run completed”; Aggregate/Unpivot/Output 18×5 | PASS |
| 13 | Aggregate Run (dari config) | membuka layar Preview, “Nothing has run” | FAIL (R-03) |
| 14 | Diagnostics golden path | “No issues for this step”; tidak ada `aggregate.emptyInput`/`unpivot.mixedTypes` palsu | PASS |
| 15 | Diagnostics setelah Run | canvas reset ke draft (`7,992×12`, `9×5`, `—`) | FAIL (R2-01) |
| 16 | Tab keyboard | ArrowRight → tab Preview + panel preview; End → Diagnostics; Home → Config; roving tabindex benar | PASS |

---

## 10. Sampling traceability (termasuk ST-06 & ST-33)

| State | Bukti yang diklaim | Isi bukti | Verdict |
|---|---|---|---|
| ST-06 running (P0) | CROP-06 | strip “Running 2 of 4 · Aggregate”, Apply/Preview disabled, info draft editable, “Cancel” (teks mono, bukan kontrol) | **PASS** (crop menunjukkan trigger; Cancel tidak digambar sebagai target) |
| ST-33 NULL vs `""` | CROP-33 | tabel `channel/metric/value`; `NULL` dan `""` dirender mono secondary 12, tidak disamakan | **PASS** |
| ST-04 preview clean | WF-02 | Config dirty; tab Config; “Unapplied changes”; tanpa preview/`Preview only` | **FAIL** (prototype punya preview, tetapi §8 tidak merujuknya) |
| ST-14 unsupported measure | WF-06 | hanya error `Column "status" is not in the input schema`; tidak ada sum string/min boolean | **FAIL** (tidak ada bukti di artefak) |
| ST-17 collision Aggregate | WF-02 | output `sum_total` saja; tidak ada `sum_total_2` | **FAIL** (tidak ada bukti di artefak) |
| ST-18 many groups | WF-05 | 15 grup, sample 5 of 15; tidak ada 1.240/100 of 1.240 | **FAIL** (tidak ada bukti di artefak) |
| ST-34 card collapsed | WF-03 | card expanded (5 bagian); collapsed ada di WF-02, bukan WF-03 | **MIS-MAP** |

Kesimpulan: 15 crop yang diminta R-02 memang ada dan valid; tetapi klaim traceability 44/44 tidak
boleh dipertahankan. R-07 tetap open.

---

## 11. Kontrak engine (P5-001/P5-002) — PASS

- **Aggregate:** urutan kolom Group by lalu measure; nama `count`, `sum_total`, `avg_total`;
  `9 × 5` (channel, status, count, sum_total, avg_total); total count 7.992 = jumlah 9 grup;
  NULL group key dihitung sebagai grup; `count(*)` vs `count(column)`; `sum/avg/min/max` NULL =
  NULL (bukan 0); overflow `aggregate.overflow`; empty input 0→0. Copy form/flow sesuai
  `p5-001-aggregate.md` §2.
- **Unpivot:** output `9 → 18 rows`, `5 → 5 columns`; kept `channel`, `status`, `count`; `name`
  = provenance, **tanpa** `_source`; tipe bentrok `integer + decimal` → string + warning
  `unpivot.mixedTypes`, Apply **enabled**; NULL dan `""` tidak disamakan; kolom hilang =
  `operation.columnNotFound`; nama bentrok = suffix `_2` (contoh WF-12 `count → count_2`).
  Sesuai `p5-002-unpivot.md` §2 dan `UnpivotPlan.swift:29-33,177-179`.
- **Kode diagnostik:** `operation.columnNotFound`/`operation.invalidConfiguration` benar-benar
  dipetakan `ExecutionEngine.issueCode` (`ExecutionEngine.swift:930-933`); tidak ada kode
  karangan di artefak.
- **Angka fixture:** 7.992 = 1.599+1.599+534+533+1.597+533+533+532+532; konsisten.

Satu-satunya pelanggaran kontrak angka adalah `30 × 4` (R-08) dan `18×5 → 9×5` saat Apply.

---

## 12. Token / C5

- **Hex:** semua hex di `prototype.html`, `wireframes.html`, `state-crops.html` ada di
  `tokens.md` §1–§2 atau proposal Q1 (`#4F6D8C/#8FB0CC`, `#9A4D8F/#C98BBF`). Tidak ada hex baru.
- **`tokens.md`/`FROZEN.md`:** tidak berubah pada `5b2244d` (diff kosong; commit terakhir
  keduanya `31ee50e`, P3 FROZEN). Tidak disentuh review ini.
- **Q1:** masih proposal PENDING (token-mapping §6, legend prototype, README Q1) — **pending
  owner, bukan defect**.
- **C5 tipografi:** **FAIL** karena `type/mono 11` masih didokumentasikan/dipakai (R-04); FROZEN
  W3 counts mono 12 belum dipenuhi wireframe.
- **Q4/Q5/Q11:** sudah diimplementasikan engine P5-002; tinggal ratifikasi owner — pending, bukan
  defect.

---

## 13. Required before FROZEN

1. **R-04** — normalisasi typography: `token-mapping.md` dan `prototype-hooks.md` mono 11 → 12;
   `wireframes.html:126` counts 12; pertahankan set {11,12,13,16}.
2. **R-03** — perbaiki state machine: Aggregate Apply → Unpivot stale + banner “Applied — run to
   update”; Unpivot Apply → Output stale (bukan `idle`); Aggregate Run tidak boleh membuka
   Preview.
3. **R-07** — tambah bukti nyata ST-14/17/18 dan perbaiki tag WF-02/03/05/06/10/13; perbarui §8;
   hapus klaim 44/44 sampai tabelnya benar.
4. **R-08** — `30 × 4` → `18 × 5` di frame 9-grup; satu skenario per frame; pertahankan count
   saat Apply; jangan reset canvas di Diagnostics (R2-01).
5. **R-14** — angka kontras 5,64/7,64 dan 5,82/5,34 pada pasangan yang benar.
6. **R-17** — 8 baris/224 px atau copy “9 of 12”.
7. **R2-01/R2-02** — state canvas saat Diagnostics; reopen hint tanpa menyalakan Learner Mode +
   pindahkan chip ke header.

Setelah itu review round 3 cukup memverifikasi delta, 15 crop/traceability, pengukuran
1280×820/1100×700, dan interaction path. **FROZEN tetap keputusan owner**; review ini tidak
menutupnya.

---

## 14. Pending owner (bukan defect)

| # | Isu | Status |
|---|---|---|
| Q1 | Warna/ikon node aggregate/unpivot | **PENDING**; semua artefak menandai proposal; jangan FROZEN sebelum owner setuju. |
| Q4 | Ratifikasi copy mixed-types | Pending owner; engine P5-002 sudah sesuai. |
| Q5 | Provenance `_source` | Pending owner; artefak sudah menyatakan tidak ada `_source`. |
| Q11 | Ratifikasi kode diagnostik unpivot | Pending owner; `unpivot.mixedTypes` sesuai engine. |

Tidak ada Q1/Q4/Q5/Q11 yang dinilai sebagai defect.

---

## 15. Independensi & bukti metode

- Review oleh agent terpisah (`p5-review2`), bukan pembuat artefak; tidak ada self-review.
- Dibaca/diinspeksi: 13 file `docs/design/p5/` sebelum laporan ini (README, directions —
  termasuk tabel skor/keputusan, flow, state-inventory, token-mapping, prototype-hooks,
  a11y-keyboard, review-checklist, `wireframes.html`, `prototype.html`, `state-crops.html`,
  response round 1, laporan round 1), `docs/EXECUTION_PROTOCOL.md` §4a/C1/C5/C6/C7 + §7,
  `docs/design/tokens.md`, `FROZEN.md`, `p5-001-aggregate.md`, `p5-002-unpivot.md`,
  `UnpivotPlan.swift`, `AggregateExecutor.swift`, `ExecutionEngine.swift`.
- Headless Chrome dipakai hanya untuk mengukur box/target/font, clipping WF-14/1280, dan
  menjalankan interaksi klik/keyboard; tidak ada screenshot/estetika subjektif yang diklaim.
- Temuan baru hanya jika nyata (R2-01/R2-02); temuan yang sudah tertutup tidak diulang.

**Konfirmasi file:** satu-satunya file yang ditulis review ini adalah
`docs/design/p5/design-review-round2.md` (baru). Tidak ada `git add`/commit; tidak ada perubahan
pada artefak desain lain, `Sources/`, `Tests/`, `docs/implementation/`, `docs/design/tokens.md`,
atau `docs/design/FROZEN.md`.
