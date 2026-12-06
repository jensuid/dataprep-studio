# P6 Pivot UI — Independent Review, Round 1

> **Card:** `TASK-P6-009` (Design Spike — Pivot UI addendum)
> **Tanggal review:** 2026-12-06 (Asia/Jakarta)
> **Reviewer:** agent terpisah `p6-pivot-reviewer`; bukan penulis artefak.
> **Mode review:** read-only. Saya tidak mengedit `docs/design/p6/pivot/`, `docs/design/tokens.md`,
> `docs/design/FROZEN.md`, `Sources/`, `Tests/`, atau file lain. Satu-satunya file yang saya tulis
> adalah laporan ini.
> **Baseline:** `HEAD b65016c` (P6-011, schema v8, verify 654/654 menurut card). Saat review,
> working tree juga memuat perubahan status card di `docs/implementation/TASKS.md` dan
> `docs/implementation/STATE.md` yang dibuat di luar sesi review ini, serta
> `docs/design/p6/` yang masih untracked. Saya tidak menyentuh perubahan tersebut.

**Verdict: FAIL.**

Artefak ini jauh di atas rata-rata dalam disiplin scope: engine Pivot tidak diubah, angka frame
dinyatakan fixture, Q1/N-15/P6-005 dipisahkan sebagai proposal, dan layout 1100×700 terukur.
Namun ada **7 blocking finding** yang membuat artefak belum layak owner visual sign-off:
footer `Revert` tidak mengikuti FROZEN, vocabulary status node dikarang, matriks state tidak
konsisten, copy tidak benar-benar verbatim engine, aturan `(empty)` hilang, prototipe
menampilkan kontrol `count(*)`/multi-key yang tidak sesuai klaim, dan output columns dapat
menjadi stale setelah edit.

| Ringkasan | Jumlah |
|---|---:|
| Blocking | 7 |
| Major | 10 |
| Minor | 8 |

---

## 1. Blocking findings

### R1-B1 — `Revert` disabled pada state draft dirty (melanggar B2)

**Bukti**

- `docs/design/p6/pivot/pivot-copy.md:147` — "Revert | disabled saat draft bersih" (implisit:
  harus enabled saat draft kotor).
- FROZEN `docs/design/workspace/state-inventory.md:43-44` — ST-23 (clean): Apply/Revert disabled;
  ST-24 (dirty): **Apply/Revert aktif**.
- Implementasi FROZEN `Sources/WorkspaceUI/WorkspaceInspectorView.swift:620` —
  `.disabled(!model.draftIsDirty)` untuk Revert.
- `docs/design/p6/pivot/wireframes.html:586` (WF-03, banner `Unapplied changes`, dua row key)
  menampilkan tombol `Revert` **disabled**. Hal yang sama di `:678` (WF-04 preview), `:845`
  (WF-06 error), `:937` (WF-07), `:1029` (WF-08). Hanya WF-02/WF-05 (clean) yang benar.
- `docs/design/p6/pivot/prototype.html:444` dan `:588` — `revertBtn` selalu `disabled`; tidak
  ada `addEventListener` untuk Revert sama sekali.

**Mengapa blocking:** footer staged (Revert/Preview/Apply) adalah kontrak FROZEN Workspace.
Menampilkan Revert disabled pada state dirty menghilangkan satu-satunya jalan pulih draft dan
berbeda dari implementasi yang sudah ada. Ini bukan detail kosmetik: state WF-03 adalah state
"configured" utama yang direview owner.

**Fix minimal:** aktifkan `Revert` di semua frame draft-dirty (WF-03/04/06/07/08) dan di
prototipe; hanya disabled saat draft bersih (WF-02, WF-05). Tambahkan handler Revert ke
`revertDraft()` di prototipe.

---

### R1-B2 — Status node `draft` dan `preview` adalah vocabulary baru (melanggar B2)

**Bukti**

- `docs/design/p6/pivot/wireframes.html:362,466,552` — badge node `draft`; `:638,897,989` —
  badge node `preview`. `state-inventory.md:55` (PV-02 "node `draft`") dan `:57` (PV-04 "node
  badge `preview`") mengunci status itu sebagai state.
- `docs/design/p6/pivot/a11y-keyboard.md:116` — value outline: status
  (`draft`, `preview`, `ok`, `stale`, `error`).
- FROZEN `docs/design/tokens.md:79` — vocabulary state node **berasal dari
  `NodeExecutionStatus`** dan "tidak ada yang dikarang". `Sources/Domain/Models.swift:329-339`
  hanya punya `idle, queued, running, succeeded, succeededWithWarnings, failed, cancelled,
  stale, disabled`; `Sources/WorkspaceUI/NodeStyle.swift:130-147` tidak punya `draft`/`preview`.
- P5 FROZEN memakai `idle`/`stale`/`succeeded` pada node (lihat `docs/design/p5/wireframes.html`
  badge `idle`/`stale`), bukan `draft`/`preview`.

**Mengapa blocking:** P6-010 tidak bisa mengimplementasikan `draft`/`preview` tanpa menambah
status/token baru, yang justru dilarang addendum ini dan FROZEN. Ini juga mengubah makna badge
node: "draft" bukan status eksekusi, dan "preview" bukan hasil run.

**Fix minimal:** gunakan `idle` untuk node yang belum dijalankan, `stale` setelah Apply, dan
pindahkan informasi "Not previewed"/"Preview only" ke banner/summary inspector — bukan status
node. Jika owner memang ingin status baru, itu amendment FROZEN terpisah, bukan bagian addendum
ini.

---

### R1-B3 — Matriks state tidak konsisten dan sebagian state tanpa bukti (melanggar B3)

**Bukti**

- `docs/design/p6/pivot/README.md:64` dan `review-checklist.md:57` meminta "PV-01…PV-28",
  tetapi `state-inventory.md` tidak mendefinisikan `PV-28` dan justru memakai keluarga
  `PV-R*`, `PV-C*`, `PV-V*`, `PV-O*`, `PV-P*`, `PV-D*`, `PV-L*`, `PV-X*`.
- ID yang direferensikan tetapi tidak punya baris state:
  - `PV-06/07/08` — `wireframes.html:309-311,769,854,946`; inventory tidak punya baris ini.
  - `PV-09` — `state-inventory.md:41` ("details ← PV-09"); tidak ada baris.
  - `PV-20` — `state-inventory.md:35` ("banner … ← PV-03..06, PV-20"); tidak ada baris.
  - `PV-11/PV-12` — `wireframes.html:1125`; inventory tidak punya baris (README memakai
    `PV11`/`PV12` sebagai keputusan, bukan state).
- State yang hanya "copy only" tanpa frame/crop/prototype/reference FROZEN:
  - `PV-O6` (cell-count error) — `state-inventory.md:79`;
  - `PV-P4` (empty string header `(empty)`) — `:93`;
  - `PV-C2` — `:63` (reference D2, bukan FROZEN/frame);
  - `PV-L3` — `:110` ("WF-04 varian") padahal WF-04 adalah preview, bukan applied/stale.
- `PV-V2` — `:65` mengklaim bukti **prototype**, tetapi prototipe tidak menampilkan `All rows`
  (lihat R1-B6).
- `wireframes.html:1038` menyebut CROP-PV1 "five honest states", sedangkan index di `:313`
  menyebut "(4 states)".

**Mengapa blocking:** B3 meminta setiap state punya trigger nyata + bukti; di sini audiens tidak
bisa mencocokkan frame ke state karena ID yang dipakai frame tidak ada di inventory. Ini bukan
sekadar penomoran: dua state kritis (empty-string header dan cell-count error) tidak punya
artefak sama sekali.

**Fix minimal:** satu skema ID kanonik; petakan WF-06→`PV-O5`, WF-07→`PV-L10`, WF-08→`PV-L9`;
hapus/definisikan `PV-09`, `PV-20`, `PV-28`; tambah crop atau explicit FROZEN reference untuk
`PV-O6`/`PV-P4`; perbaiki bukti `PV-V2`; tambah frame stale yang nyata (bukan "varian").

---

### R1-B4 — Copy tidak verbatim terhadap string engine yang benar-benar muncul (melanggar B4)

**Bukti**

1. **Prefix wrapper.** `Sources/Execution/ExecutionModels.swift:297-298`:
   `case .invalidConfiguration(let message): return "Invalid operation configuration: \(message)"`.
   `Sources/WorkspaceUI/WorkspaceModel.swift:2064` menyimpan
   `self.previewError = error.localizedDescription`. Semua error limit/`noPivotValues`/
   `unsupportedType` dari `PivotExecutor` dibungkus `ExecutionError.invalidConfiguration`
   (`Sources/Execution/PivotExecutor.swift:52-58`), jadi UI akan menampilkan
   `Invalid operation configuration: The pivot column has …`, bukan kalimat di
   `pivot-copy.md:178-180`.
2. **Angka tanpa pemisah ribuan.** `Sources/Domain/PivotPlan.swift:88-96` memakai interpolasi
   `Int` mentah: `\(count)`, `\(rows)`, `\(columns)`, `PivotPlan.maximumColumnCount` (= `1000`).
   `PivotExecutor.swift:239-274` juga memakai `\(nullPivotRows)`, `\(output.rowCount)`,
   `\(output.columnCount)`. Copy deck menulis `7,992`, `1,000`, `100,000,000`
   (`pivot-copy.md:178-193`). Tidak ada adapter pemformat angka yang ditentukan; "verbatim"
   berarti angka aktual adalah `7992`/`1000`/`100000000`.
3. **Label fungsi.** `PivotPlan.swift:83` memakai `function.displayName.capitalized`, sehingga
   pesan adalah `Min cannot aggregate …` / `Max cannot aggregate …`. Copy deck menulis
   `{Minimum}` / `{Maximum}` (`pivot-copy.md:114`). `displayName` untuk `.min`/`.max` adalah
   `"min"`/`"max"` (`Sources/Domain/Models.swift:167-176`), bukan `Minimum`/`Maximum`.
4. **Source/code error salah.** `PivotExecutor` melempar `ExecutionError.invalidConfiguration`
   untuk `tooManyColumns`, `tooManyCells`, dan `noPivotValues`. Jalur run mencatatnya sebagai
   code `operation.invalidConfiguration` (`Sources/Execution/ExecutionEngine.swift:704,
   958-970`), bukan `pivot.*`. Tabel `pivot-copy.md:174-183` memberi source
   `PivotPlanError.*` dan Diagnostics dideskripsikan sebagai `pivot.*`; keduanya tidak cocok
   untuk error limit saat preview/run.
5. `invalidValueColumn` non-countStar memakai `function.displayName` lowercase
   (`PivotPlan.swift:75`), sedangkan copy memakai placeholder `{function}`
   (`pivot-copy.md:113`) yang di UI adalah label `Sum`/`Average` berhuruf besar.

**Mengapa blocking:** B4 adalah pemeriksaan langsung "copy sesuai engine nyata". Keempat
perbedaan di atas akan muncul sebagai string yang berbeda dari copy deck; P6-010 tidak bisa
"verbatim" tanpa aturan presentasi tambahan yang tidak ada di addendum.

**Fix minimal:** tambahkan tabel presentasi error (source → string yang ditampilkan):
strip prefix `"Invalid operation configuration: "` di presenter; tentukan apakah angka
diformat dengan `Formatters.count` (dan tulis test string persis) atau copy diubah ke angka
mentah; ubah label `Minimum`/`Maximum` menjadi `Min`/`Max` atau sebaliknya; tambahkan
`operation.invalidConfiguration` ke peta Diagnostics. Jangan mengklaim "verbatim engine" tanpa
salah satu keputusan itu.

---

### R1-B5 — Aturan nama `(empty)` tidak ada di copy deck dan tidak berbukti (melanggar B4)

**Bukti**

- `Sources/Domain/PivotPlan.swift:251-253` — `columnBaseName(forDisplayText:)` memetakan string
  kosong menjadi `(empty)`; `PivotExecutor.swift:200-206` memakai nama itu untuk header kolom
  turunan.
- `docs/design/p6/pivot/state-inventory.md:93` (PV-P4) mengklaim "header `(empty)`; …
  **`(empty)` di copy deck**".
- Kenyataannya `docs/design/p6/pivot/pivot-copy.md` tidak memuat `(empty)` sama sekali
  (hanya `empty input`, `empty string cell ""`, dan `empty-name error`). Frame/crop/prototype
  juga tidak menampilkannya.
- `pivot-copy.md:164` hanya mendefinisikan cell string kosong `""`; tidak membedakan header
  `(empty)` dari nilai cell kosong.

**Mengapa blocking:** `(empty)` adalah kontrak nama kolom engine (D7), termasuk varian
`(empty)_2` saat tabrakan. Tanpa copy dan bukti, P6-010 akan mengarang label atau salah
menampilkan header kosong. Ini juga membuat klaim bukti PV-P4 false.

**Fix minimal:** tambahkan baris copy `(empty)` (header, accessible name, varian `(empty)_2`),
tambahkan fixture/crop yang menunjukkan nilai pivot string kosong, dan perbaiki klaim
`state-inventory.md:93`.

---

### R1-B6 — `count(*)` dan multi-key bukan seperti yang diklaim; Preview multi-key adalah kontrol palsu (melanggar B5)

**Bukti**

- **count(*).** `pivot-copy.md:110` dan `state-inventory.md:65` (PV-V2): value field
  **diganti static text `All rows`** dan picker hilang. FROZEN Aggregate melakukan ini dengan
  Picker disabled berisi `Text("All rows")` (`Sources/WorkspaceUI/OperationEditorView.swift:
  673-681`). Prototipe P6 tidak: `prototype.html:705` hanya
  `$('valueSelect').disabled = !needsValue();`; select tetap terlihat dengan nilai
  `total · decimal` (`:442-444`), helper berubah (`:707`). Jadi bukti PV-V2 tidak menunjukkan
  state yang diklaim.
- **Multi-key.** `prototype.html:525` — `makePreview()` mengembalikan `null` bila
  `state.rows.length > 1`; `:716` — tombol Preview hanya mengumumkan "Multi-key preview is not
  simulated…" lewat live region, tanpa banner visual; tetapi `:587` tetap meng-enable
  `Preview changes` untuk konfigurasi 2+ key. Ini kontrol yang terlihat aktif tetapi tidak
  melakukan apa pun.
- **Revert** juga termasuk kontrol mati (lihat R1-B1).

**Mengapa blocking:** B5 secara eksplisit meminta value column hilang saat `count(*)` dan tidak
ada kontrol palsu. State PV-R2 ("Banyak row key 1..n") adalah inti Pivot; prototipe tidak
menyediakan jalur preview yang dijanjikan.

**Fix minimal:** render `All rows` sebagai teks statis (bukan select disabled) dan sembunyikan
picker; implementasikan preview multi-key di prototipe, atau disable Preview dengan banner
visible + label "design simulation" (bukan hanya live region). Tambahkan bukti untuk PV-V2.

---

### R1-B7 — Output columns dapat stale setelah edit, dan angka wide saling bertentangan (melanggar B6)

**Bukti**

- **Stale preview.** `Sources/WorkspaceUI/WorkspaceModel.swift:1957-1965` (`updateDraft`)
  menaikkan epoch, membatalkan task, dan menghapus `previewError`, tetapi **tidak** menghapus
  `previewOutcome`. `WorkspaceInspectorView.swift:467-472` (`currentPreview`) mengembalikan
  `previewOutcome` bila `nodeID` cocok, tanpa membandingkan draft. Jadi setelah preview sukses,
  mengganti pivot column/measure/value membuat tabel output columns lama tetap berpotensi
  tampil. Addendum tidak punya state "preview stale setelah edit" dan tidak menentukan
  invalidasi; prototipe menyembunyikannya karena handler-nya menghapus `state.preview`
  (`prototype.html:798,803,807`).
- **Angka wide.** `wireframes.html:1061` menulis "… 55 more columns" untuk total 58 kolom dengan
  1 key + 3 nilai tampil; jumlah yang benar adalah 54 (atau 53 bila 4 derived tampil). Prototipe
  menghitung dinamis `58 - 1 - 4 = 53` (`prototype.html:579`). Dua artefak yang sama-sama
  diklaim bukti saling bertentangan.
- **Node summary.** `wireframes.html:811` (WF-06) menampilkan node `Rows: region · Columns:
  status`, padahal konfigurasi frame adalah pivot column `order_id` (`:769`). Ini bukti error
  yang salah.

**Mengapa blocking:** Inti addendum adalah "output columns bergantung data"; B6 meminta output
columns jujur. Menampilkan daftar kolom dari preview lama setelah konfigurasi berubah adalah
persis ketidakjujuran yang dicegah B6, dan angka wide yang berbeda antar-artefak membuat fixture
tidak dapat dipercaya.

**Fix minimal:** tambahkan state `PV-O10` "preview stale setelah edit" dengan trigger edit
setelah preview; hapus atau tandai `previewOutcome` (mis. `previewEpoch`/draft snapshot) dan
tampilkan "Preview out of date — preview again"; perbaiki hitungan wide di crop dan node summary
WF-06; tambahkan bukti untuk state stale.

---

## 2. Major findings

### R1-M1 — Jalur keyboard reorder Rows tidak nyata; target chip < 24 px

`docs/design/p6/pivot/wireframes.html:583` dan `a11y-keyboard.md:61-62` menyatakan
"Keyboard path: Step actions menu FROZEN". Namun FROZEN `docs/design/workspace/prototype-hooks.md:51`
(S-05) hanya mendefinisikan Step/outline context menu: Rename / Duplicate / Disable / Delete /
Run from here / Connect to… — **tidak ada reorder kolom**. FROZEN P5 justru punya pola yang
benar untuk daftar: `docs/design/p5/a11y-keyboard.md:79-82` (`⌘↑`/`⌘↓` pada listbox Group by).
Selain itu `.chip .x` di `wireframes.html:174-176` tidak punya target 24×24; a11y §1.5
menjanjikan ≥24×24. Ini membuat drag-only reorder dipresentasikan sebagai keyboard-accessible
melalui menu yang tidak ada.

**Fix:** gunakan pola P5 (listbox + `⌘↑`/`⌘↓` + Backspace) atau nyatakan eksplisit bahwa
reorder v1 drag-only dan bukan a11y path; tambahkan target 24×24 pada remove chip. Bukti
keyboard wajib di P6-010.

### R1-M2 — Q-P5 "Apply tanpa preview" tidak punya state kegagalan Run

Q-P5/PV5 mengizinkan Apply sebelum preview (`pivot-copy.md:149`), sehingga limit keras
(`tooManyColumns`/`tooManyCells`) dan `noPivotValues` baru muncul saat Run. Addendum hanya
mendefinisikan banner error untuk preview/plan (`pivot-copy.md:174-183`); tidak ada state
"Apply sukses → Run gagal" dan tidak ada kode Diagnostics yang diharapkan. Jalur run menghasilkan
code `operation.invalidConfiguration` (`ExecutionEngine.swift:958-970`), bukan `pivot.*`.
Prototipe juga tidak konsisten: setelah Apply tanpa preview, `renderNodes` (`prototype.html:
592-606`) tidak memberi badge `stale` karena kondisinya membutuhkan `state.preview`, sedangkan
`renderBanner` (`:675`) sudah menampilkan "Applied — run to update".

**Fix:** definisikan state Run-failure (node `failed`, Diagnostics `operation.invalidConfiguration`,
banner yang sesuai, Apply/Preview setelahnya) dan perbaiki state prototipe Apply-tanpa-preview.

### R1-M3 — N-15 benar secara hitungan, tetapi tidak reconcile klaim FROZEN 4,93

`token-recommendations.md:58-61` mengukur current dark idle selected = **3,86:1** (benar;
saya hitung ulang `#A8A8AD` pada `#334A62` = 3,86). Namun `tokens.md:56` dan `FROZEN.md:9`
sudah mengklaim "chip idle 5,21/4,93 … semua ≥4,5 AA", sementara `FROZEN.md:5` mencatat caveat
residual 3,86. Angka 4,93 adalah chip di atas surface, bukan di atas baris terpilih. Addendum
tidak menyebut konflik ini; Q-P3 akan terlihat seperti menentang FROZEN, padahal yang perlu
dikoreksi adalah **klaim prosa** FROZEN/tokens, bukan nilai token.

**Fix:** di §2.1 tulis eksplisit "4,93 = chip di atas surface; 3,86 = residual selected-row yang
dicatat FROZEN:5"; amendment Q-P3 mengoreksi klaim `tokens.md:56`/`FROZEN:9` + menambah aturan
opaque. Nilai token tetap tidak berubah.

### R1-M4 — P6-005 menambah baris hint dan `· sampled` pada meta `lineLimit(1)`

`explore-distinct-addendum.md:31-32` menambah hint caption `Run Full profile for the exact count.`
dan `:50-52` menambah `.help`/hint di detail; §"tanpa layout" (`:5,7,55`) menjadi tidak akurat.
`Sources/ExploreUI/InspectorView.swift:335-337` membangun meta line, `:301-305` memakai
`.lineLimit(1)`; menambahkan `· sampled` pada `distinct ≥ 3,412` berisiko terpotong di inspector
320 px (CROP-PV3 dirender 640 px, jadi bukan bukti). Meta line juga sudah punya
`missing 0 (sample)`, sehingga `· sampled` duplikatif.

**Fix:** jadikan hint tooltip-only, atau terima satu caption line secara eksplisit dan ukur
snapshot 320 px; pertimbangkan `distinct ≥ 3,412` tanpa `· sampled` di meta (basis sample sudah
terlihat dari `(sample)`), atau izinkan wrap. Perbarui klaim "copy-only/no layout".

### R1-M5 — WF-03 menampilkan dua banner yang saling bertentangan (`Unapplied changes` + `Ready`)

`wireframes.html:572` menampilkan warning **Unapplied changes**; `:584` menampilkan info
**Ready — Rows, column and measure are valid**. FROZEN `WorkspaceInspectorView.validationBanner`
hanya punya satu banner: dirty → Unapplied, clean → Ready. "Ready" juga tidak ada di copy deck
§3. State WF-03 adalah state configured utama; dua banner ini membingungkan status draft.

**Fix:** satu banner; hapus "Ready" saat draft dirty. Jika dua slot memang disengaja, jelaskan
perbedaan semantiknya dan tambahkan copy-nya.

### R1-M6 — Prototipe punya state machine Apply/Preview/Run/Revert yang salah

`prototype.html:798,803,807,793,552` menghapus `state.preview`/`state.run` saat edit, tetapi
**tidak** menghapus `state.applied`; `applyBtn.disabled` (`:587`) menyertakan `state.applied`,
sehingga setelah Apply lalu edit, Apply tetap disabled dan banner tetap "Applied" (`:675`).
`preview()` (`:717`) mengeset `state.applied = false`, sehingga preview setelah Apply
"membatalkan" Apply. `run()` (`:740`) mengeset `state.applied = true`, sehingga Run sebelum
Apply tampak meng-apply. `revertBtn` tidak punya handler. `run()` pada wide tetap mengumumkan
4 kolom (`:742`).

**Fix:** satu state machine eksplisit: `savedDraft` vs `draft`; preview tidak mengubah applied;
edit setelah apply → dirty; Revert mengembalikan saved; Run hanya pada applied. Perbaiki
announcement wide.

### R1-M7 — CROP-PV1: caption C/D tertukar dan hitungan "55 more" salah

`wireframes.html:1076-1077` menulis "C memakai suffix engine (`_2`) + warning … D memakai warning
wide"; kenyataannya C = wide, D = renamed. `:1061` menulis "55 more columns" untuk 58 kolom
dengan 4 baris tampil; prototipe menghitung 53 (`prototype.html:579`). Ini bukti yang dipakai
untuk PV-O4/PV-O3 dan harus benar.

**Fix:** tukar caption C/D; hitung ulang hidden columns dengan definisi yang sama di crop dan
prototipe (key + derived), atau hapus angka dan gunakan "… more columns" tanpa angka.

### R1-M8 — WF-06 dan CROP-PV2 memakai fixture yang tidak mungkin terjadi

- `wireframes.html:811` node summary "Rows: region · Columns: status" untuk frame yang
  konfigurasinya `order_id` (`:769`).
- `wireframes.html:1084-1090` menampilkan Diagnostics `nullPivot`, `nullKeys`, `renamed`,
  `wide`, dan `emptyInput` sekaligus. `PivotExecutor` untuk 0 baris langsung return
  `pivot.emptyInput` dan tidak memproses null/renamed/wide; kombinasi ini tidak mungkin.
- `:1086` menulis `1 row(s)` NULL key, sedangkan state PV-D2/PV-D1 tidak menetapkan angka itu.

**Fix:** pisahkan crop per run; gunakan `order_id` di node summary; samakan angka counts dengan
fixture yang dinyatakan.

### R1-M9 — Q1 fallback `tablecells` bertentangan dengan alasan penolakan

`token-recommendations.md:22` memilih `square.grid.3x3` dengan fallback `tablecells`; tetapi
`:39` menolak "Pivot memakai `tablecells` (ikon Select/Remove)" karena dua NodeKind berikon sama.
FROZEN `tokens.md:38` memang memakai `tablecells` untuk `selectColumns`; `NodeStyle.swift:76-79`
saat ini juga memakai `tablecells` untuk Pivot. Fallback ini akan melanggar aturan yang
dinyatakan sendiri.

**Fix:** pilih fallback yang berbeda (mis. `square.grid.2x2` bila tersedia) atau terima
duplikasi secara eksplisit dengan aturan label; verifikasi A1 sebelum Q1 disetujui.

### R1-M10 — Q-P1 memilih preview-based tanpa biaya/budget preview yang terukur

`README.md:44` dan PV3 benar bahwa `previewChanges()` mengembalikan result schema tanpa API
baru. Namun `WorkspaceModel.previewChanges()` mengeksekusi **seluruh** operasi
(`Sources/WorkspaceUI/WorkspaceModel.swift:2045`) dan menyimpan hasil penuh; untuk pivot 1M
baris, output dapat mencapai puluhan juta cell sebelum limit 100 jt. Addendum menyebut Cancel,
tetapi tidak memberi perkiraan biaya, batas preview, atau fallback bila preview terasa lambat.
Q-P1 owner decision jadi "ya" tanpa angka risiko.

**Fix:** tambahkan rencana pengukuran preview (1M × kolom representatif), batas/indikator
progress yang jelas, dan fallback (mis. engine scan API) sebagai kondisi; jangan mengklaim
"nol kontrak" tanpa biaya.

---

## 3. Minor findings

1. **R1-m1 — Tipografi 10 px.** `wireframes.html:244` dan `prototype.html:212` memakai
   `font-size:10px` untuk badge "NEW" di menu. FROZEN P5-D7 (`FROZEN.md:137`) hanya
   11/12/13/16; badge ini bukan produk (sebaiknya dihapus/dipindah keluar frame atau 11 px).
2. **R1-m2 — Alias `--node-pivot`.** `wireframes.html:236` mendefinisikan
   `--node-pivot: var(--ds-text-secondary)` dan memakainya untuk Aggregate/Unpivot di menu
   (`:382-383`). Nilainya netral (bukan token baru), tetapi nama alias menyesatkan dan tidak ada
   di tokens; ganti dengan `--ds-text-secondary` langsung.
3. **R1-m3 — Urutan opsi Measure.** `pivot-copy.md:107` memulai dengan `Sum`, sedangkan FROZEN
   Aggregate memakai `AggregateFunction.allCases` (`OperationEditorView.swift:664`:
   `countStar`, `count`, `countDistinct`, `sum`, …). Samakan urutan atau nyatakan urutan Pivot
   disengaja.
4. **R1-m4 — `pivot.emptyInput` ditempatkan di tabel "Warnings".** `pivot-copy.md:193` memberi
   anotasi `(info)` tetapi tabel §7.2 berjudul warning dan menyatakan Apply enabled; severity
   engine adalah `.info` (`PivotExecutor.swift:89-95`). Pisahkan baris info.
5. **R1-m5 — AX guardrail tidak menyebut cell limit.** `a11y-keyboard.md:125` value
   "Warns above 50 columns; fails above 1,000" menghilangkan 10 jt/100 jt cell; tambahkan agar
   setara dengan copy.
6. **R1-m6 — "five states" vs "4 states".** `wireframes.html:1038` vs `:313`; pilih satu
   (A–E = 5).
7. **R1-m7 — N-15 crop memakai style idle untuk ok/warn dan tidak menampilkan error.**
   `wireframes.html:1137-1138` memakai `.st-idle-current` untuk ketiga chip dan hanya
   idle/ok/warn pada baris proposed; Q-P3 memutuskan **semua** status. Tambahkan error dan
   label rasio yang eksplisit (dark/light).
8. **R1-m8 — `README.md:47` "terurut per tipe".** Engine mengurutkan **berdasarkan nilai**
   (D2), bukan tipe; copy deck dan state PV-O2 sudah benar. Perbaiki kata "per tipe" agar tidak
   menyesatkan.

---

## 4. Q1 / N-15 / P6-005 — penilaian

### Q1 (PV11) — measured, tetapi belum bersih untuk owner

Angka kontras **benar** (saya hitung ulang WCAG 2.1 sRGB):

| Warna | Light vs `#FFFFFF` | Dark vs `#262626` |
|---|---:|---:|
| Aggregate `#4F6D8C` / `#8FB0CC` | 5,39 | 6,67 |
| Unpivot `#9A4D8F` / `#C98BBF` | 5,48 | 5,71 |
| Pivot `#5C7C6B` / `#93BFA7` | 4,61 | 7,39 |
| Calculated `#5F5F64` / `#A8A8AD` | 6,35 | 6,39 |

Semua ≥3:1 non-teks; hue tidak bertabrakan dengan 11 NodeKind FROZEN. Q1 dipisahkan sebagai
proposal; `tokens.md`/`FROZEN.md` tidak diubah. **Catatan:** fallback ikon `tablecells` (R1-M9)
dan ketidakjelasan "calc netral" (belum ada UI calculated field) harus dibereskan sebelum
Q-P2; nilai warna sendiri dapat diterima.

### N-15 (PV12) — hitungan benar, framing FROZEN salah

Hitungan current/proposed yang saya verifikasi:

- current dark selected: `#A8A8AD` pada `#334A62` = **3,86:1**; current light = 4,52:1.
- proposed opaque `surface-elevated`: `text-secondary` 5,90 dark / 6,35 light; success 8,84/6,60;
  warning 8,89/6,22; error 6,34/6,00. Semua ≥4,5.
- `#203B56` (selected dark) dan `#334A62` (chip composite) benar.

Q1/N-15 tidak menyentuh file FROZEN; Q-P2/Q-P3 eksplisit sebagai keputusan owner. **Tetapi**
`tokens.md:56`/`FROZEN.md:9` sudah mengklaim 5,21/4,93 untuk chip idle dan "semua ≥4,5"; angka
itu untuk chip di atas surface, bukan selected row. Addendum harus menyebut dan mengoreksi klaim
itu (R1-M3). Tanpa itu owner tidak bisa menilai apakah Q-P3 menutup caveat atau menciptakan
kontradiksi baru.

### P6-005 (PV13) — benar secara copy, tetapi bukan "tanpa layout"

- `≥` hanya untuk `statLabel.isSampled`; full profile tidak berubah; low-cardinality sampled
  tetap `≥5`; `rowsScanned`/`rowsTotal` dari `ProfileBasis`; accessible value "at least".
  Ini sesuai DEC-BRIEF-27 R3.
- **Masalah:** hint caption baru (`explore-distinct-addendum.md:31-32`) dan `· sampled` pada
  meta `lineLimit(1)` (`InspectorView.swift:301-305,335-337`) mengubah layout/truncation.
  Klaim "tanpa layout, token, kontrol, atau alur baru" (`:5,7`) tidak akurat.
- Rekomendasi: setujui `≥` dan tooltip, tetapi jadikan hint tooltip-only atau minta owner
  menyetujui satu caption line; uji snapshot 320 px sebelum FROZEN.

---

## 5. Owner questions Q-P1…Q-P5

| # | Rekomendasi spike | Cukup untuk sign-off? | Alasan |
|---|---|---|---|
| Q-P1 | Preview changes, tanpa engine API | **Belum** | Benar bahwa `previewChanges` mengembalikan schema, tetapi biaya eksekusi penuh, adapter error (prefix/angka), dan fallback belum didefinisikan (R1-B4, R1-M10). |
| Q-P2 | Q1 slate/plum/sage + calc netral | **Belum** | Angka benar dan terpisah, tetapi fallback `tablecells` bertentangan (R1-M9); perubahan `tokens.md` + FROZEN harus eksplisit. |
| Q-P3 | N-15 chip opaque semua status | **Belum** | Hitungan benar, tetapi klaim FROZEN/tokens 4,93 belum direconcile (R1-M3); putuskan semua status vs idle saja dan koreksi prosa FROZEN. |
| Q-P4 | `≥N · sampled` + tooltip | **Belum** | Copy benar, tetapi hint baru dan `· sampled` mengubah layout/truncation (R1-M4); pilih tooltip-only atau setujui caption line. |
| Q-P5 | Apply tanpa preview | **Belum** | Konsisten dengan staged pattern, tetapi state Run-failure dan prototipe Apply/edit belum ada (R1-M2, R1-M6); tanpa itu user bisa meng-apply pivot yang gagal dan tidak tahu di mana error muncul. |

Rekomendasi keseluruhan: **jangan owner sign-off round 1**. Remediasi blocking R1-B1…R1-B7
lebih dulu; Q1/N-15/P6-005 dapat diratifikasi bersamaan setelah koreksi teks dan bukti.

---

## 6. Yang addendum ini **benar** tidak klaim

- Tidak mengklaim bukti native AX/VoiceOver/snapshot; `a11y-keyboard.md` menyebut dirinya
  rencana dan bukti wajib di P6-010; README menyatakan semua angka fixture.
- Tidak mengklaim hasil engine nyata; prototipe menyebut "design simulation — no engine call".
- Tidak mengubah `tokens.md`/`FROZEN.md`; Q1/N-15/P6-005 adalah proposal; `git status` tidak
  menunjukkan perubahan pada file FROZEN.
- Tidak mengubah `Operation`/`PivotPlan`/schema; tidak menambah engine API scan nilai unik.
- Tidak mengklaim multi-measure, sort picker, top-N "Other", totals/subtotals, cross-tab total,
  out-of-core.
- Tidak membuka P6-010; status tetap DRAFT.

**Pengecualian yang harus dicatat:** addendum **mengklaim** "copy verbatim engine" dan
"tanpa layout" untuk P6-005. Keduanya tidak terbukti (R1-B4/R1-B5, R1-M4).

---

## 7. Files yang saya baca / perintah yang saya jalankan

**Dibaca (read-only):**

- `docs/design/p6/pivot/README.md`
- `docs/design/p6/pivot/pivot-copy.md`
- `docs/design/p6/pivot/state-inventory.md`
- `docs/design/p6/pivot/wireframes.html`
- `docs/design/p6/pivot/prototype.html`
- `docs/design/p6/pivot/a11y-keyboard.md`
- `docs/design/p6/pivot/token-recommendations.md`
- `docs/design/p6/pivot/explore-distinct-addendum.md`
- `docs/design/p6/pivot/review-checklist.md`
- `docs/design/FROZEN.md`, `docs/design/tokens.md`
- `docs/design/workspace/state-inventory.md`, `docs/design/workspace/prototype-hooks.md`,
  `docs/design/workspace/flow.md`
- `docs/design/p5/flow.md`, `docs/design/p5/a11y-keyboard.md`, `docs/design/p5/wireframes.html`
- `docs/implementation/TASKS.md`, `docs/implementation/STATE.md` (status card; tidak diubah)
- `Sources/Domain/PivotPlan.swift`, `Sources/Execution/PivotExecutor.swift`,
  `Sources/Execution/ExecutionModels.swift`, `Sources/Execution/ExecutionEngine.swift`
- `Sources/WorkspaceUI/WorkspaceModel.swift`, `WorkspaceInspectorView.swift`,
  `OperationDraft.swift`, `OperationEditorView.swift`, `NodeStyle.swift`
- `Sources/ExploreUI/Formatting.swift`, `Sources/ExploreUI/InspectorView.swift`
- `Sources/DataEngine/DataEngineModels.swift`, `Sources/Domain/Models.swift`,
  `Sources/Domain/AggregatePlan.swift`

**Dijalankan (read-only / analisis):**

- `git status --short`, `git diff --stat`, `git log --oneline -5`, `git rev-parse --short HEAD`
- `grep`/`read` pada file di atas; ekstraksi CSS/hex/font-size dengan Python
- skrip Python WCAG 2.1 relative luminance untuk Q1, N-15, chip composite, dan banner
- headless Chrome `--headless=new --dump-dom` pada `prototype.html` dengan
  `--user-data-dir=/tmp/p6-review-chrome` (memuat DOM awal; tidak mengubah repo)
- tidak menjalankan `git add`, `git commit`, formatter, atau code generator

**Reviewer tidak mengubah artefak.** Tidak ada perubahan pada `docs/design/p6/pivot/`,
`docs/design/tokens.md`, `docs/design/FROZEN.md`, `Sources/`, `Tests/`, atau file lain;
satu-satunya file yang dibuat adalah laporan ini.
