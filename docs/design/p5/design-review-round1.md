# P5 Design Spike — Independent Review Round 1

> **Reviewer:** `p5-review` (agent terpisah; §7 `docs/EXECUTION_PROTOCOL.md`) · **Tanggal:** 2026-12-03
> (Asia/Jakarta) · **Baseline review:** commit `0db84e5` (P5-DESIGN spike, BELUM FROZEN).
> **Scope:** `docs/design/p5/` (README, directions, flow, state-inventory, token-mapping,
> prototype-hooks, a11y-keyboard, review-checklist, `wireframes.html` 15 frame, `prototype.html`
> 4 layar) + kontrak `docs/phase-5/p5-001-aggregate.md`, `p5-002-unpivot.md`, kode Domain/Execution
> read-only, serta baris P5-001/P5-002/P5-DESIGN di `docs/implementation/STATE.md`.
> **Mode:** read-only. Tidak ada artefak desain, `Sources/`, `Tests/`, `tokens.md`, `FROZEN.md`,
> `STATE.md`, atau `TASKS.md` yang diubah. Tidak ada build/test yang dijalankan review ini.
> **Catatan worktree:** perubahan paralel di `Sources/Learning/`, `Tests/LearningTests/`,
> `docs/phase-5/p5-003-learning.md`, `Package.swift`, dan `STATE.md` bukan bagian review ini dan
> tidak disentuh.

---

## 1. Verdict

**FAIL** — **5 blocking, 8 major, 4 minor.**

**Definisi yang dipakai:**

| Severity | Definisi |
|---|---|
| **blocking** | Artefak bertentangan dengan kontrak engine atau rubrik blocking §7.1 (R-B1…R-B9); kalau di-FROZEN-kan, owner akan meratifikasi kontrak/evidence yang salah. Wajib diperbaiki sebelum FROZEN. |
| **major** | Evidence tidak konsisten/tidak terbukti dan akan memaksa rework atau menyesatkan implementasi `[UI]`; arah desain tetap jelas. Wajib diperbaiki sebelum FROZEN. |
| **minor** | Copy/metadata/angka dokumentasi/polish; tidak mengubah perilaku atau kontrak. Boleh diperbaiki dalam revisi yang sama. |

**Blocking:** R-01 (name/value collision = error), R-02 (state coverage 15 state tanpa
frame/layar), R-03 (prototype Apply = Run dan Learner Mode off tidak menyembunyikan card/hint),
R-04 (tipografi di luar token FROZEN), R-05 (kode diagnostik fiktif `aggregate.unknownColumn`).

**Kenapa FAIL, bukan PASS-WITH-CAVEATS:** R-01 adalah konflik kontrak engine, sedangkan R-02,
R-04, dan R-05 adalah kegagalan rubrik blocking §7.1 (R-B1, R-B6, R-B9); R-03 membuat alur staged
dan learning layer tidak sesuai kontraknya sendiri. Arah desain (Arah A inline coach, inspector FROZEN, staged Preview/Apply) tetap
kuat — yang gagal adalah evidence dan beberapa kontrak copy/state, bukan konsepnya.

**Tidak ada klaim FROZEN** dan tidak ada card `[UI]` yang boleh dibuka. Review ini tidak menutup
FROZEN; itu keputusan owner.

---

## 2. Ringkasan temuan

| Severity | Jumlah | ID |
|---|---:|---|
| **blocking** | **5** | R-01, R-02, R-03, R-04, R-05 |
| **major** | **8** | R-06, R-07, R-08, R-09, R-10, R-11, R-12, R-13 |
| **minor** | **4** | R-14, R-15, R-16, R-17 |

---

## 3. Temuan

### 3.1 Blocking

#### R-01 — [blocking] Name/value collision diperlakukan sebagai **error**, padahal engine auto-suffix (`_2`)

**Lokasi:** `review-checklist.md:26` (D12); `wireframes.html:1393-1394` (tujuan WF-12),
`:1478-1481` (field `name` ber-border error + banner info); `flow.md:108` (B23);
`state-inventory.md:62` (ST-27).

**Bukti:** D12 berbunyi “Name/Value default `name`/`value`; kolom bentrok dengan kept columns =
**validation error**”. WF-12 berjudul “Unpivot — validation errors (missing column + name collision)”
dan purpose-nya “Dua error yang memblokir Apply”; field `Name column` memakai `.input err`.
Padahal kontrak engine final: nama `nameColumn`/`valueColumn` yang bentrok dengan nama input
mendapat suffix `_2`, `_3`, …; hanya nama kosong/identik/duplikat yang error
(`Sources/Domain/UnpivotPlan.swift:29-33`, `:177-179`; `docs/phase-5/p5-002-unpivot.md:26`).
`flow.md:108`, `state-inventory.md:62`, dan `TASKS.md:95` sudah benar menyebut info auto-suffix —
jadi artefak saling bertentangan. Contoh WF-12 juga tidak mungkin untuk fixture yang dinyatakan:
input 5 kolom adalah `channel`, `status`, `count`, `sum_total`, `avg_total`; `name` tidak ada di
input, sehingga engine akan tetap memakai `name`, bukan `name_2` (`UnpivotPlan.swift:177-179`).

**Perbaikan yang diminta:** ubah D12 menjadi “bentrok dengan nama input = auto-suffix info, Apply
tetap enabled”; ubah WF-12 menjadi satu error (missing `avg_total`) + satu info collision; hapus
`.input err` dari field `name`; pakai skenario yang benar-benar memiliki kolom `name`/`value`
(atau hapus contoh `name_2`). Selaraskan flow B23/ST-27/copy deck.

#### R-02 — [blocking] State coverage: 15 state tidak punya frame/crop/layar yang cocok; README mengklaim “15 frame semua state”

**Lokasi:** `state-inventory.md:1-6` (klaim setiap state wajib punya bukti),
`:25-94` (ST-01…ST-44); `wireframes.html:270-277` (state index hanya 22 ID; total tag unik
26); `README.md:131` (“15 frame low-fi semua state”); rubrik `review-checklist.md:129` (R-B6).

**Bukti:** State-inventory mendefinisikan 44 state; `wireframes.html` hanya menautkan 26 ID unik,
dan tidak ada frame/crop/layar yang menunjukkan trigger untuk sedikitnya 15 state:
**ST-02** (no input), **ST-06** (running), **ST-10** (overflow), **ST-11** (cancelled),
**ST-13** (empty Group by list), **ST-19** (incomplete measure), **ST-21** (unpivot no input),
**ST-22** (unpivot preview loading), **ST-25** (unpivot running), **ST-30** (unpivot empty input),
**ST-31** (unpivot disabled), **ST-33** (NULL vs `""`), **ST-37** (Learner Mode off),
**ST-41** (new warning replaces hint), **ST-44** (keyboard-only). ST-06 bahkan prioritas P0
(`review-checklist.md:59`) tetapi tidak ada frame running/Cancel/progress. WF-04 diberi tag ST-06
tetapi isinya preview loading, bukan run (`wireframes.html:606`). ST-33 justru diklaim “shown by
WF-12/WF-13” (`prototype.html:498-499`), padahal WF-12 adalah validation error dan WF-13 adalah
dismissed card/hint — tidak ada tabel NULL/empty (`wireframes.html:1392-1488`, `:1489-1581`).
Dengan demikian klaim `README.md:131` (“semua state”) tidak benar dan R-B6 gagal. Inventory memang
menunda bukti ke `[UI]` (`state-inventory.md:3-5`), tetapi rubrik R-B6 menuntut bukti frame/crop
sekarang; jika penundaan itu disengaja, R-B6 harus diubah lewat review eksplisit — bukan
diasumsikan.

**Perbaikan yang diminta:** tambahkan frame/crop nyata untuk 15 state di atas (utamakan P0 ST-06)
atau de-scope state tersebut dari inventory dengan keputusan owner; buat tabel traceability
`ST-xx → frame/layar`; perbaiki klaim README. Jangan memakai tag state pada frame yang tidak
menunjukkan trigger-nya.

#### R-03 — [blocking] Prototype: `Apply` menjalankan `Run`, `Preview` = `Run`, Learner Mode off tidak menyembunyikan card/hint, dan Dismiss tidak menghilangkan card

**Lokasi:** `prototype.html:648-651` (handler `unPreview`/`unApply`), `:478-479` (banner
“Run completed”), `:660-667` (Learner off), `:613-617` (Dismiss), `:237` (default
`aria-pressed="true"`); kontrak `flow.md:33-40`, `:113`, `:136-141`; keputusan
`review-checklist.md:18` (D4), `:28` (D14).

**Bukti:** `unPreview` dan `unApply` sama-sama memanggil `show('un-result')`; layar 4 selalu
menampilkan “Run completed. 18 rows in 0.4 s.” Karena Apply seharusnya hanya commit → stale, dan
Run terpisah (D14/flow B5), prototype memperlihatkan Apply sebagai run. Preview juga tidak punya
layar preview tersendiri. Learner off hanya `agCard.close(); unCard.close();` — card tetap
terlihat (test: `#unCard` true, `#staleHint` true setelah toggle off), padahal flow B28/D4
menyatakan card + hint hilang dan hanya `Learn` yang tetap. Dismiss hanya `card.classList.remove('open')`;
header card tetap ada (test: `#unCard` true, body false), padahal card dismissed seharusnya hilang
(reopen lewat `Learn`). Default prototype juga `aria-pressed="true"`, sedangkan D4/Q6 default
adalah **off**.

**Perbaikan yang diminta:** implementasikan state golden path secara jujur:
Apply → node + downstream `stale` (jangan tampilkan “Run completed”); Preview → layar preview
`Preview only · nothing has run`; Run terpisah untuk menghasilkan result. Learner off harus
menyembunyikan card + hint (bukan hanya menutup body) sambil mempertahankan `Learn`; Dismiss harus
menghilangkan card dan menyisakan reopen path; default Learner off. Tambahkan satu state
Learner-off ke frame/prototype.

#### R-04 — [blocking] Tipografi memakai ukuran di luar token FROZEN, dan `token-mapping.md` sendiri menulis `type/mono 11`

**Lokasi:** `tokens.md:95-105` (hanya `type/title` 16, `type/section` 13, `type/body` 13,
`type/caption` 11, `type/mono` 12); `token-mapping.md:30`, `:60`, `:79`, `:82`, `:83`
(`type/mono` 11); `prototype.html:75` (toolbar 13), `:101` (node title 12), `:167` (section 10),
`:170` (mono 11), `:184` (KPI mono **13**); `wireframes.html:162` (section 12), `:164` (help 10.5),
`:185` (tabel 10.5).

**Bukti:** `tokens.md` hanya mendefinisikan satu role mono (12). Token-mapping justru
mendokumentasikan `type/mono 11` untuk chip hint, tipe kolom, selection count, dan kept columns —
nilai yang tidak ada di `tokens.md`. Prototype memakai 9/10/11/12/13/15 px; wireframes juga
memakai 10,5/11/12 px untuk teks produk. Angka KPI prototype memakai mono 13 (bukan 12), title
toolbar 13 (bukan 16), section 10 (bukan 13). Ini melanggar C5 (“tipografi … kontrak visual”) dan
R-B1 (“tidak ada ukuran baru yang dipakai sebagai FROZEN”); klaim “All frames use FROZEN tokens”
(`wireframes.html:243`) tidak benar untuk tipografi.

**Perbaikan yang diminta:** gunakan hanya role di `tokens.md` (`title 16`, `section 13`,
`body 13`, `caption 11`, `mono 12`) di wireframe/prototype/token-mapping; angka selalu mono 12;
perbaiki `type/mono 11` menjadi 12. Jika ukuran baru memang dibutuhkan, ajukan review token
eksplisit (C5) — jangan dicampur sebagai FROZEN.

#### R-05 — [blocking] Kode diagnostik fiktif `aggregate.unknownColumn` (bukan kode engine)

**Lokasi:** `wireframes.html:884`; kontrak engine `Sources/Execution/ExecutionEngine.swift:932`
(`columnNotFound` → `operation.columnNotFound`), `:933` (`invalidConfiguration` →
`operation.invalidConfiguration`); `flow.md:270` sudah memakai `operation.columnNotFound` untuk
unpivot.

**Bukti:** WF-06 menampilkan kode `aggregate.unknownColumn` untuk kolom `status` yang hilang.
Kode itu tidak ada di engine; `AggregatePlan`/`AggregateExecutor` melempar
`ExecutionError.columnNotFound` (`AggregatePlan.swift:59-60`, `AggregateExecutor.swift:163-166`),
yang dipetakan engine menjadi `operation.columnNotFound`. Menampilkan kode karangan di frame
“Diagnostics” akan disalin ke `[UI]` dan merusak dukungan/pencarian kode.

**Perbaikan yang diminta:** ganti dengan `operation.columnNotFound`; tambahkan kode
`operation.invalidConfiguration`/`operation.columnNotFound` ke daftar kode aggregate di flow §5.7;
pastikan semua kode di frame berasal dari `ExecutionEngine.issueCode`/executor, bukan
dikarang.

---

### 3.2 Major

#### R-06 — [major] Artefak menyatakan “P5-002 not built” padahal P5-002 sudah landed

**Lokasi:** `wireframes.html:1789-1790` (“actual engine behaviour for Unpivot (P5-002 not built)”);
`state-inventory.md:114` (“Unpivot belum punya engine (P5-002)”); pembanding `README.md:7,164`,
`docs/phase-5/p5-002-unpivot.md:1-3`, `STATE.md:69-70` (unpivot + schema v4, verify 407/407).

**Bukti:** Baseline review `0db84e5` sudah memuat P5-002 (`3fa6c7e`); README dan STATE menyatakan
engine, schema v4, dan 407/407. Dua artefak masih menyatakan engine belum ada. Ini bukan sekadar
copy: ia membuat state inventory/`[UI]` berasumsi kontrak unpivot belum final dan bertentangan
dengan Q4/Q5/Q11 yang sudah diselaraskan.

**Perbaikan yang diminta:** hapus klaim “P5-002 not built”; ganti dengan status final
“P5-002 landed at `3fa6c7e`, schema v4, verify 407/407”; perbarui catatan state inventory agar
tidak menyebut proposal yang belum direkonsiliasi.

#### R-07 — [major] State index/frame tags dan ID transisi flow tidak konsisten (mis-map, duplikat, shift)

**Lokasi:** `wireframes.html:270-277` (state index), tag frame `:376`, `:606`, `:697`, `:801`,
`:1187`, `:1394`; `flow.md:84-113` (kolom State ID).

**Bukti (contoh):**
- WF-02 ditag `ST-04/ST-05/ST-17`, tetapi WF-02 adalah Config **dirty** (“Unapplied changes”), bukan
  preview clean (ST-04), bukan applied→stale (ST-05), dan tidak menampilkan collision `sum_total_2`
  (ST-17) — tabel output hanya `sum_total` (`wireframes.html:467-473`).
- WF-06 ditag `ST-12/ST-14`, tetapi isinya kolom Group by hilang (ST-12), bukan
  `sum(status)`/`min(boolean)` (ST-14).
- WF-10 ditag `ST-23/ST-24`, tetapi Config **dirty** (`:1263`), bukan preview clean (ST-23) atau
  applied→stale (ST-24).
- WF-12 ditag `ST-27/ST-28`; ST-27 adalah collision info, tetapi frame menyebutnya error (R-01).
- Flow B9→ST-09, B10→ST-10, B13→ST-13, B16→ST-16, B17→ST-17, B18→ST-18, B19→ST-19,
  B21→ST-21, B22→ST-22, B24→ST-24, B25→ST-25, B26→ST-26, B28→ST-28 tidak cocok dengan definisi
  ST-09…ST-44 di `state-inventory.md`; B23 dan B27 sama-sama memakai ST-27.

**Perbaikan yang diminta:** buat satu tabel pemetaan `trigger → ST → frame/layar`; perbaiki tag
frame dan kolom State ID flow; hilangkan duplikat ST-27; jangan menandai frame dengan state yang
tidak ia tunjukkan.

#### R-08 — [major] Angka/state antar-frame dan prototype saling bertentangan

**Lokasi/bukti:**
- `wireframes.html:741-743` node Aggregate “9 × 5”, tetapi `:783` KPI “12 → 4” dan `:780` banner
  “avg_total is NULL in 2 groups”, sementara Measures di `:777-778` hanya `count` + `sum_total`
  (tidak ada `avg_total`); purpose `:697` menyebut Group by `channel+discount` / 15 grup, node
  masih “Group by channel, status” / 9 × 5.
- `wireframes.html:1035-1036` node disabled masih “9 × 5”, tetapi `:1073-1074` output bypass
  “7,992 × 12” — bypass harus output = input.
- `prototype.html:269` node Unpivot tetap “9 × 5” (tidak pernah diperbarui JS), sedangkan
  `:597` output node menjadi “18 × 5” setelah result; `:586` menandai Aggregate tetap `stale`
  sementara `:479` menampilkan “Run completed” untuk Unpivot — hasil sukses dari upstream stale
  tanpa penjelasan.
- `prototype.html:242` sidebar “7,992 of 8,000 rows”, tetapi `:244` Flow Outline “8,000 × 12”
  dan node input “7,992 × 12” (`:255`).
- Diagnostics prototype `:515,:519` menampilkan `aggregate.emptyInput` dan `unpivot.mixedTypes`
  pada golden path yang justru 9 grup dan “decimal — no mixed types” (`:459`).

**Perbaikan yang diminta:** turunkan semua count/badge/kolom dari model yang sama; pilih satu
skenario per frame (9-grup golden path **atau** 15-grup channel×discount, jangan campur); perbaiki
node Unpivot ke 18 × 5; jangan menandai Aggregate stale saat run Unpivot sukses; samakan
7,992 vs 8,000; buat Diagnostics hanya memuat diagnostic yang relevan dengan state aktif.

#### R-09 — [major] Copy diagnostic NULL tidak sesuai semantik engine (`nullGroupKeys` menghitung baris, `nullMeasure` hanya bila semua grup NULL)

**Lokasi:** `flow.md:242-243`; `state-inventory.md:36-37`; pembanding `AggregateExecutor.swift:255-273`,
`docs/phase-5/p5-001-aggregate.md:25,33`.

**Bukti:** Engine `aggregate.nullGroupKeys` memakai `nullKeyRows` dan berbunyi “\(nullKeyRows)
row(s) have a NULL value…” — yaitu **baris**, bukan “3 groups” seperti flow/state/WF-05
(`wireframes.html:559-560`, `:770`, `:779`). `aggregate.nullMeasure` hanya dipancarkan bila
`accumulators.allSatisfy { finalValue() == nil }`, dengan pesan “Measure 'X' is NULL for every
group…”; flow/ST-09 justru menulis “avg_total is NULL in 2 groups” (seolah per-group partial NULL).
Ini membuat warning yang dilihat analis tidak cocok dengan yang dihasilkan engine.

**Perbaikan yang diminta:** pakai wording engine (“N rows have a NULL key”; “measure is NULL for
every group”) atau ajukan kontrak engine baru untuk per-group null count; perbaiki
flow §5.5/§5.4, ST-08/ST-09, WF-05.

#### R-10 — [major] Target a11y <24 px dan pola ARIA tab/Learn belum lengkap

**Lokasi:** `prototype.html:173` (`.rowline .x` 20×20), `:160` (hint button padding 0 2 px),
`:55-58` (`.btn.small` height 22), `:293-296` (tab tanpa `aria-controls`), panel
`:300,372,408,477,510` (tanpa `aria-labelledby`), `:287` (`learnBtn` `aria-controls="conceptCard"`,
title selalu “Learn about Aggregate”); `a11y-keyboard.md:16` (target ≥24), `:71-99` (key map),
`:170-178` (target).

**Bukti:** Pengukuran Chrome headless: `.btn.small` 22 px tinggi; `.rowline .x` 20×20; hint
`Dismiss` 62,66×21 px. `a11y-keyboard.md:16` menjanjikan target ≥24×24. Tablist memakai
`role="tab"`/`aria-selected` tetapi tidak punya `aria-controls`, panel tidak punya
`aria-labelledby`, dan tidak ada roving tabindex/arrow/Home/End seperti pola WAI-ARIA (P1 N-16).
`learnBtn` selalu mengontrol `conceptCard`, sehingga pada layar Unpivot `aria-controls` menunjuk
card Aggregate; title-nya juga “Learn about Aggregate” pada Unpivot. Test: klik `Learn` dua kali
di layar Unpivot tidak menutup card (`aria-expanded` tetap true).

**Perbaikan yang diminta:** naikkan hit area ke ≥24 (atau dokumentasikan padding hit area dan
verifikasi); tambahkan `aria-controls`/`aria-labelledby`, roving tabindex, arrow/Home/End pada
tablist; buat `Learn` dinamis per node (controls + label) dan bisa toggle buka/tutup; tambahkan
test keyboard yang sesuai `a11y-keyboard.md`.

#### R-11 — [major] ST-06 masih berisi pertanyaan perilaku yang belum diputuskan

**Lokasi:** `state-inventory.md:34` (ST-06).

**Bukti:** ST-06 menulis “inspector read-only selama run? (edit tetap boleh, Apply ditunda)” —
tanda tanya di dalam state matrix. Akibatnya trigger→tampilan→aksi untuk running tidak konsisten,
padahal ST-06 prioritas P0 dan `flow.md:90-91` hanya menyebut running/queued + Cancel. Tidak ada
frame running untuk memutuskan apakah field bisa diedit saat run.

**Perbaikan yang diminta:** putuskan satu perilaku (mis. edit tetap boleh, Apply/Preview disabled
selama run) dan tulis di ST-06 + flow B6 + `[UI]` evidence; gambar frame running/Cancel/progress.

#### R-12 — [major] Anatomi node FROZEN tidak dipertahankan di prototype (168×72, badge kanan-atas)

**Lokasi:** `prototype.html:95-98` (flex+gap, node 168), `:104` (badge `bottom:7px`),
`:109-110` (`.proposal{display:none}`); pembanding `FROZEN.md:99` (W3: 168×72, badge sudut
kanan-atas) dan `wireframes.html:127` (badge `top:6px`).

**Bukti:** Di render 1280×820, canvas 720 px memuat 4 node dengan `gap:34px`; flex-shrink membuat
tiga node menjadi **149,34×71,89 px** (node input/unpivot/output), sedangkan node terpilih
168×73,89. FROZEN W3 menetapkan 168×72. Badge prototype berada di **kanan-bawah** (`bottom:7px`),
bukan kanan-atas seperti FROZEN/wireframe. Marker `.proposal` didefinisikan tetapi `display:none`,
sehingga node memakai warna proposal tanpa penanda lokal (hanya header/footer halaman).

**Perbaikan yang diminta:** perbaiki layout agar semua node 168×72 (kurangi gap/atur canvas),
pindahkan badge ke kanan-atas, dan tampilkan penanda proposal pada node (atau hapus kelas yang
tidak dipakai) agar Q1 tetap terlihat PENDING.

#### R-13 — [major] `text-tertiary` dipakai untuk nilai NULL yang bermakna (di luar AA dan aturan token)

**Lokasi:** `tokens.md:52` (tertiary hanya placeholder/disabled/dekoratif, di luar klaim AA);
`wireframes.html:190` (`.tbl td.null{color:var(--ds-text-tertiary)}`); `flow.md:260`
(“NULL = mono tertiary + ikon minus”); `state-inventory.md:68` (ST-33).

**Bukti:** NULL adalah nilai data yang bermakna, bukan placeholder/disabled. Token FROZEN
menyatakan metadata bermakna memakai `text-secondary`; `text-tertiary` light hanya 2,87:1 dan
tidak memenuhi AA. `td.empty` sudah memakai `text-secondary`, tetapi `td.null` memakai tertiary —
inkonsisten dan a11y tidak aman.

**Perbaikan yang diminta:** pakai `text-secondary` (+ ikon minus/teks `NULL`) untuk sel NULL;
perbarui flow §5.6, token-mapping §5, ST-33, dan wireframe; ukur ulang kontras.

---

### 3.3 Minor

#### R-14 — [minor] Angka kontras di `a11y-keyboard.md` §6 tidak sesuai pasangan permukaan yang diklaim

**Lokasi:** `a11y-keyboard.md:158-161`; `tokens.md:48,50`.

**Bukti:** `warning-text` di atas tint warning 12% dihitung ulang WCAG 2.1 = **5,64 light / 7,64
dark**, bukan 6,22/9,64; `text-secondary` di atas `surface-muted` = **5,82 / 5,34**, bukan
6,35/6,39. Nilai token 6,22/9,64 dan 6,35 adalah untuk permukaan surface, bukan tint/muted. Semua
masih ≥4,5 AA, tetapi klaim “terukur” tidak tepat dan bisa menyesatkan `[UI]`.

**Perbaikan yang diminta:** tulis pasangan permukaan + nilai komposit yang benar, atau ubah tabel
menjadi “diukur pada surface” dan tambahkan baris tint/muted terpisah.

#### R-15 — [minor] Footer prototype tidak menyatakan data statis, padahal README mengklaim footer

**Lokasi:** `README.md:177` (“Footer prototipe menyebut … not an engine run”); `prototype.html:530-533`
(footer hanya PENDING FROZEN); pernyataan statis ada di header `:209`.

**Bukti:** Kalimat “Static design data only; no engine call is made by this file” hanya ada di
header halaman, bukan footer. Footer justru hanya memuat “Node colours/icons … proposals pending
owner”. Klaim README tidak terpenuhi; risiko pembaca menganggap angka sebagai engine run.

**Perbaikan yang diminta:** tambahkan kalimat statis yang diminta di footer prototype (dan
pertahankan header), atau koreksi README jika header dianggap cukup.

#### R-16 — [minor] Metadata/traceability drift: D1–D18 vs D1–D19, A1–A16 tanpa daftar, total skor, baseline

**Lokasi:** `README.md:137` (D1–D18) vs `review-checklist.md:11` (D1–D19);
`review-checklist.md:67` (A1–A16) vs `a11y-keyboard.md:1-8` (tidak ada ID A1–A16);
`directions.md:115` (total 4.30/3.70/2.45); `wireframes.html:245` (baseline 7bb0af9) vs task
`0db84e5`; `README.md:6-7`.

**Bukti:** README menghitung D1–D18, tetapi review-checklist berisi D1–D19. Review checklist
merujuk “A1–A16” tetapi a11y-keyboard tidak mendefinisikan ID tersebut (hanya bagian 1–8 dan
menyebut A1–A12 Explore/Workspace). Total skor B dihitung ulang = 3,75 (bukan 3,70), C = 2,65
(bukan 2,45); hanya A = 4,30 yang benar. Baseline artefak 7bb0af9 adalah titik mulai spike, bukan
commit review 0db84e5.

**Perbaikan yang diminta:** sinkronkan nomor D/A; hitung ulang skor atau tunjukkan bobot yang
dipakai; perjelas baseline review vs baseline spike. Tidak mengubah keputusan desain.

#### R-17 — [minor] WF-09: teks “8 of 12 visible” tetapi daftar menampilkan 9 baris

**Lokasi:** `wireframes.html:1164-1176`; aturan `token-mapping.md:78` (maks. 8 baris).

**Bukti:** Daftar memuat `order_id`, `customer_id`, `total`, `status`, `discount`, `items`,
`note`, `city`, `channel` = 9 baris, sementara catatan `:1176` berbunyi “8 of 12 visible” dan
desain menyatakan maksimal 8 baris. Ini ambigu untuk implementasi list scroll.

**Perbaikan yang diminta:** tampilkan tepat 8 baris (atau ubah copy “9 of 12 visible”) dan
pastikan tinggi maksimum 224 px/8 baris konsisten.

---

## 4. Rubrik §7.1 (R-B1…R-B9)

| ID | Status | Bukti |
|---|---|---|
| R-B1 — token/warna/ukuran baru tidak dipakai sebagai FROZEN | **FAIL** | R-04 (mono 11/10/13, title 13, section 10/12), R-12 (node 149×72, badge bawah) |
| R-B2 — card/hint bukan modal/focus trap | **PASS** | In-flow; tidak ada `role=dialog`/`aria-modal`; card/hint berada di body inspector (`prototype.html:304-322`, `:417-435`) |
| R-B3 — hint tidak hilang karena waktu dan bisa reopen | **PASS** | Tidak ada timer; dismiss/reopen di `prototype.html:634-641`; badge/Diagnostics tetap |
| R-B4 — null semantics & output naming sesuai P5-001 | **PASS dengan catatan** | Copy count/sum/avg/min/max & NULL group benar (`flow.md:196`); naming `count`/`sum_total`/`_2` benar; wording diagnostic salah di R-09 |
| R-B5 — tipe bentrok Unpivot eksplisit, tidak lossy | **PASS** | `flow.md:216-217`, WF-11 `wireframes.html:1366-1384`, `prototype.html:429`; warning `unpivot.mixedTypes` + Apply enabled |
| R-B6 — setiap state punya trigger + frame/crop | **FAIL** | R-02, R-07, R-11 |
| R-B7 — semua aksi P0 punya keyboard path + label | **PASS dengan catatan** | Path dokumen lengkap (`a11y-keyboard.md:71-99`); target/ARIA belum (R-10) |
| R-B8 — tidak ada klaim FROZEN/perubahan token | **PASS** | README/status `NOT FROZEN`; tidak ada perubahan pada file artefak P5 yang sudah ada, `tokens.md`, atau `FROZEN.md`; satu-satunya tambahan adalah laporan review ini |
| R-B9 — angka prototype dari fixture dan konsisten | **FAIL** | R-08 (9×5 vs 15/12→4, 8.000 vs 7.992, node Unpivot 9×5 vs 18×5, Aggregate stale saat run sukses) |

---

## 5. Yang sudah benar (jangan dikembalikan)

- **Token warna:** semua hex di root `wireframes.html`/`prototype.html` cocok dengan `tokens.md`
  §1–§2; tidak ada hex di luar deklarasi token; `--prop-agg`/`--prop-unp` dipakai untuk proposal dan
  halaman/legend menyebut PENDING; `tokens.md`/`FROZEN.md` tidak berubah.
- **Kontrak Aggregate:** urutan output Group by lalu measure, `count(*) → count`, nama
  `<prefix>_<column>`, suffix `_2`, tipe hasil, NULL group key, count(*) vs count(column),
  sum/avg/min/max NULL tanpa nilai — semuanya sesuai `p5-001-aggregate.md` dan
  `AggregatePlan.swift`.
- **Kontrak Unpivot:** output `5 → 5` sudah benar (kept `count` dipertahankan), `name` = provenance
  tanpa `_source`, tipe bentrok → string + warning, Apply enabled — sesuai `p5-002-unpivot.md`
  dan `UnpivotPlan.swift`.
- **Learning layer:** card/hint in-flow, bukan modal/overlay/focus trap; hint tidak memblokir
  Apply/Preview/Run; dismiss hint tidak menghapus diagnostic; tidak ada timer; detail tetap di
  Diagnostics (`prototype.html:510-525`).
- **Prototype dasar:** 4 layar golden path bisa dinavigasi lewat nav; theme toggle bekerja;
  concept card bisa dibuka; hint dismiss/reopen bekerja; Aggregate Preview→Apply berjalan;
  HTML self-contained tanpa CDN/font eksternal.
- **1100×700 + dark:** frame WF-14 benar-benar 1100×700; diukur `tb.scrollWidth == clientWidth`
  (1098), footer terlihat, body 509/509 tanpa clipping. WF-15 memakai token dark; prototype
  theme toggle mengubah seluruh app.
- **Status:** tidak ada klaim FROZEN; `[UI]` P5-004/P5-005 tetap tertutup (C1); tidak ada klaim
  build/test palsu — 407/407 sesuai `docs/phase-5/p5-002-unpivot.md` dan STATE.
- **Tidak ada file yang direferensikan tapi hilang** di artefak P5 saat ini; semua file di
  `README.md:126-137` ada. (File review visual/response adalah langkah gate berikutnya, bukan
  deliverable yang diklaim sudah ada.)

---

## 6. Required before FROZEN

1. **R-01** — perbaiki D12/WF-12: collision = auto-suffix info, bukan error.
2. **R-02 + R-07** — lengkapi frame/crop untuk 15 state yang hilang; perbaiki state index,
   tag frame, dan ID transisi flow; jangan klaim “15 frame semua state”.
3. **R-03** — implementasikan Apply ≠ Run, Preview ≠ Run, Learner off menyembunyikan card + hint,
   Dismiss menghilangkan card, default Learner off.
4. **R-04 + R-12** — kembalikan tipografi ke token FROZEN dan node card ke 168×72 + badge
   kanan-atas.
5. **R-05 + R-06** — ganti `aggregate.unknownColumn` dengan `operation.columnNotFound`; hapus
   klaim “P5-002 not built”.
6. **R-08 + R-09** — rekonsiliasi angka/fixture dan wording diagnostic NULL dengan engine.
7. **R-10 + R-11 + R-13** — target ≥24, ARIA tab/Learn, keputusan edit-saat-run, NULL memakai
   `text-secondary`.
8. **R-14…R-17** — koreksi kontras/metadata/angka minor.

Setelah itu, review round berikutnya cukup memverifikasi delta + jalankan ulang pengukuran
1100×700/1280×820 dan keyboard path. **FROZEN tetap keputusan owner**; review ini tidak menutupnya.

---

## 7. Independensi & bukti metode

- Review dilakukan oleh agent terpisah (`p5-review`), bukan pembuat artefak; tidak ada self-review.
- File dibaca: seluruh `docs/design/p5/` (10 file), `docs/EXECUTION_PROTOCOL.md` §4a/§7,
  `docs/design/README.md`, `FROZEN.md`, `tokens.md`, `docs/phase-5/p5-001-aggregate.md`,
  `p5-002-unpivot.md`, `AggregatePlan.swift`, `UnpivotPlan.swift`, `AggregateExecutor.swift`,
  `UnpivotExecutor.swift`, `STATE.md`.
- Render headless Chrome dipakai hanya untuk mengukur box/interaksi (frame 1100×700/1280×820,
  toolbar/body/footer overflow, ukuran target, perilaku toggle/dismiss/Apply); tidak ada
  screenshot/estetika subjektif yang diklaim, dan tidak ada file yang diubah oleh render.
- Temuan diberi ID R-01…R-17; setiap temuan menyebut file + baris/frame dan perbaikan yang
  diminta. Tidak ada perbaikan yang diterapkan oleh reviewer.

**Konfirmasi file:** satu-satunya file yang ditulis review ini adalah
`docs/design/p5/design-review-round1.md` (baru). Tidak ada `git add`/commit; tidak ada perubahan
pada artefak desain lain, `Sources/`, `Tests/`, `docs/implementation/STATE.md`/`TASKS.md`,
`docs/design/tokens.md`, atau `docs/design/FROZEN.md`.
