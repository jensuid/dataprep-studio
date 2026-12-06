# FROZEN — Design Foundation (P1)

**Tanggal freeze:** 2026-11-29 (sesi eksekusi TASK-P1-005) · **Re-freeze (remediasi gate r1):** 2026-11-30 — TASK-P1-005b · **Re-freeze #3 (final, remediasi gate r3):** 2026-11-30 — TASK-P1-005c; **C5/DEC-BRIEF-7 (nilai N-15) diratifikasi owner; tag `p1-gate` menunggu gate round 4 PASS**.

## Re-freeze #3, 2026-11-30 (gate round 3: N-14/N-15/N-16/N-18 — TASK-P1-005c)

Perubahan N-15 menerapkan opsi rekomendasi reviewer independen (gate-report-round3.md §5). **Ratifikasi owner C5 / DEC-BRIEF-7: DIRATIFIKASI** (lihat decision-log.md). Gate round 4 PASS 2026-12-01 (`docs/phase-1/gate-report-round4.md`); owner mengonfirmasi independensi §7; tag `p1-gate` dibuat. Caveat N-15 residual (dark idle chip pada baris terpilih, 3.86:1, state tidak tampil) dicatat di backlog.

1. **N-15 — nilai token** (klaim AA kini mencakup kontras terkomposit di atas tint/seleksi, bukan hanya di atas surface): `text-secondary` light `#6E6E73 → #5F5F64`; `success-text` light `#1F7A32 → #1A6B2B`; `accent-text` dark `#409CFF → #5CB0FF`. Hasil terkomposit (light/dark): chip OK terpilih 5.06/5.46 · chip idle 5.21/4.93 · metadata baris terpilih 5.44/4.89 · tab aktif 4.97/5.02 — semua ≥ 4.5 AA.
2. **N-16 — latar chip/tag dari token**: semua `rgba(…)` hard-code di `shell.html` (`.st-ok/.st-warn/.st-idle`, `.tag.*`) diganti `color-mix(in srgb, var(--ds-*) N%, transparent)` (FROZEN #1 kini benar-benar tanpa hard-code warna).
3. **N-14 — toolbar**: chip prototype disembunyikan `@media (max-width:1375px)` (konten toolbar dengan chip butuh ±1376 px); `.theme-toggle` `flex: 0 0 auto` (tidak ikut menyusut). Penyempitan panel 200/280 tetap `≤1180px`. Target terukur round 4: `document.scrollWidth == innerWidth` dan theme-toggle penuh pada 1100/1181/1280/1366/1440.
4. **N-16 — ARIA**: tab ber-`id` + `role="tabpanel"` + `aria-labelledby`; roving tabindex (aktif 0, lain −1); Home/End di tablist; baris terpilih diekspos `aria-current="true"`.
5. **N-18 — collapse gabungan**: `.app.collapsed-sidebar.collapsed-inspector .main` → kedua track panel `minmax(0,0)`; canvas memakai lebar penuh (1100 px pada 1100×700).
6. Implementasi SwiftUI wajib memakai nilai token baru (`*` di tokens.md §1) — implementasi view TIDAK meng-hard-code warna apa pun.

## Re-freeze #2, 2026-11-30 (gate round 2: sisa M-3/M-4/M-5 → N-5/N-6/N-7)

Koreksi atas re-freeze pertama yang klaimnya belum tuntas (gate round 2):
1. **N-5** — toolbar overflow di 1100×700 diperbaiki & DIUKUR: chip prototype disembunyikan + gap 8px di ≤1180px (bug: urutan rule media setelah dasar `.toolbar` — diperbaiki via `.app .toolbar`); terukur `scrollWidth == clientWidth == 1100`, elemen terakhir berakhir di x=1084. Inspector kini punya tombol collapse sendiri (`aria-expanded`).
2. **N-6** — pemakaian token dikoreksi: status sebagai teks memakai `success-text`, label putih pada toggle/pager memakai `accent-control`, hint panel/label sumbu/canvas hint memakai `text-secondary` (5.07:1); `text-tertiary` kini benar-benar hanya untuk placeholder/disabled. Nilai token sendiri sudah diverifikasi reviewer round 2 (cocok).
3. **N-7** — baris Data Sources / Flow Outline kini `<button>` (fokus keyboard); tablist mendapat `aria-controls` + navigasi panah kiri/kanan (WAI-ARIA).
4. Klaim re-freeze pertama yang tidak akurat ("Diverifikasi 1280 & 1100" tanpa ukur toolbar) dikoreksi oleh laporan ini.

## Re-freeze 2026-11-30 (TASK-P1-005b — temuan gate round 1 M-3/M-4/M-5, owner setuju DEC opsi A)

1. **M-3** — layout adaptif 1100×700: `minmax(0,1fr)` clamp (grid tak bisa didorong konten melebihi viewport), sidebar collapse via tombol toolbar, media query ≤1180px menyempitkan sidebar 200px/inspector 280px, canvas scroll internal. Diverifikasi 1280 & 1100, collapse & expand.
2. **M-4** — kontras dikoreksi & DIUKUR: token baru `accent-text` (5.80/5.35:1), `accent-control` (label putih 5.59/5.13:1), `success-text`/`warning-text`/`error-text`; klaim AA mentah dicabut; `text-tertiary` didokumentasikan di-luar AA (placeholder/disabled saja).
3. **M-5** — tab inspector = `<button role="tab">` fokus keyboard + ARIA; focus ring global `:focus-visible` (2px accent, offset 1px).
4. Nilai token berubah → implementasi SwiftUI WAJIB memakai nilai baru dari tokens.md (accent sebagai teks ≠ accent sebagai kontrol).
**Keputusan owner:** "Secara umum setuju, cuma text label di node overflow mesti di fix" — revisi diterapkan (label node block + ellipsis, node card 168px, ikon 22px, dot status dipindah ke badge sudut kanan-atas; diverifikasi light + dark) → **FROZEN**.
**Bukti commit:** draft `141000e`, revisi label + freeze tercantum di git log berikutnya.

## Deliverable final (terkunci)

| File | Isi |
|---|---|
| `docs/design/tokens.md` | Semua token visual: warna semantik light/dark, node-type color+icon mapping (11 NodeKind), state tokens (`NodeExecutionStatus`), tipografi, spacing/radius, kontrol/fokus/seleksi, chart palette, aturan kontras & aksesibilitas, pemetaan ke SwiftUI |
| `docs/design/shell.html` | Prototype hi-fi 4-region workspace (Spek §3.1): toolbar, sidebar, canvas, inspector (tab Config/Preview/Profile), light+dark, data dummy realistis |

## Keputusan yang terkunci (berlaku untuk semua card [UI] berikutnya)

1. Semua warna/tipografi/spasi dari `tokens.md` — tidak ada hard-code warna di view (Spek §3.7).
2. Node card: garis kiri 3px warna tipe + ikon tint + label; status = badge dot sudut kanan-atas; label teks block + ellipsis (tidak pernah menimpa indikator).
3. Satu aksen (biru sistem); warna node semantik dan tidak pernah satu-satunya pembawa makna.
4. Light + dark didukung dari awal; dark bukan satu-satunya tema.
5. Angka/jumlah/durasi memakai monospaced digits.
6. SF Symbol names pada tokens.md diverifikasi saat implementasi P3 (aturan A1 — nama di-fit, bukan diingat).

## Perubahan selanjutnya

Kontrak visual terkunci. Perubahan apa pun pada token memerlukan review eksplisit owner + entri baru di file ini (tanggal + alasan).

---

## P2 Explore — FROZEN 2026-12-02 (owner visual sign-off)

Owner menyetujui rekomendasi Design Spike Explore (`docs/design/explore/`, commit `2ee7966`). Keputusan yang dikunci:

| # | Keputusan |
|---|---|
| D1 | IA Explore: central preview + inspector Profile/Diagnostics (adaptasi §3.1 untuk P2) |
| D2 | Arah **A — table-first, profile in inspector**, dengan sinkronisasi seleksi kolom→profile dan live sample di import sheet |
| D3 | Import satu sheet + **live preview draft** (draft handle dipin selama sheet terbuka) |
| D4 | Batas preview awal **5.000 baris**, selalu berlabel partial |
| D5 | Draft handle diganti handle baru saat full load; draft dihapus setelah full sukses, dipertahankan bila full gagal |
| D6 | Export: warning selalu; bila ada diagnostic `severity == .error` minta konfirmasi “Export anyway” (engine tidak memblokir) |
| D7 | Source changed/missing: **Re-import saja**; relink tidak ditampilkan (belum ada kontrak) |
| D8 | Tabel preview **tanpa zebra**; header `surface-muted`, pemisah `border`, hover/seleksi `accent-muted` |
| D9 | Tombol destruktif: outline `error-text` + tint 12% + ikon (bukan filled red) |
| D10 | Chip `sampled`: netral (`text-secondary`, ikon `~`), bukan warning |
| D11 | Path/format string memakai `type/mono` 12 |
| D12 | Bahasa UI: **Inggris** (istilah engine dipertahankan) |
| Copy | Copy deck §4 disetujui seperti diusulkan |
| Prioritas | P0/P1/P2 §5 disetujui; needs-contract §6 diterima non-blocking (N6 sudah selesai di REM-4) |
| A11y | Rencana A1–A12 diterima; bukti implementasi wajib saat `[UI]` |

**Status: FROZEN — owner visual sign-off 2026-12-02.** Riwayat review: r1 FAIL (6 blocking) → revisi 1 → r2 PASS-WITH-CAVEATS → revisi 2 → r3 PASS-WITH-CAVEATS. Tidak ada blocker desain tersisa.

**Caveat yang dikunci saat FROZEN:**
- **D6 conditional/future:** “Export anyway” hanya dirender sebagai mock contractual; tidak boleh diimplementasikan di `[UI]` sampai engine memiliki sumber diagnostic `severity == .error`. D6 bukan acceptance criterion P2.
- **F-21:** kontrak a11y (role dialog/grid, aria-modal/labelledby, aria-selected/rowindex) selesai; bukti native sheet/grid/VoiceOver/focus menunggu `[UI]`/P4.
- **R3-01 (minor):** `aria-current` pada kolom profile terpilih masih ada padahal kontrak “hanya source aktif”; perbaiki/verifikasi saat `[UI]`.
- **A11y A1–A12:** rencana disetujui; bukti implementasi (keyboard, VoiceOver, target 24×24, Reduce Motion) wajib saat `[UI]`.

**Artefak terkunci:** `docs/design/explore/` (revisi 2, commit `b398cbc`) + review r1–r3. **Card `[UI]` TASK-P2-005 dibuka** setelah entri ini; perubahan visual setelah FROZEN memerlukan review owner eksplisit (C5).

---

## P3 Workspace — FROZEN 2026-12-02 (owner visual sign-off + D10/D13 ratification)

Owner menyetujui Design Spike Workspace (`docs/design/workspace/`) setelah dua review independen
(UX + visual/token) PASS-WITH-CAVEATS dan respons revisi `design-review-round1-response.md`.
**Caveat yang dikunci saat FROZEN:**

| # | Keputusan |
|---|---|
| W1 | IA Workspace: canvas tengah; Data Sources + Flow Outline kiri; inspector Config/Preview/Diagnostics kanan (Arah A). |
| W2 | Staged config: Preview changes (tidak commit) / Apply (commit → stale) / Revert; tidak run per keystroke; Run hanya stale + downstream. |
| W3 | Node card 168×72: surface + 3px type bar + ikon + label; status badge sudut kanan-atas + ikon peringatan; counts mono 12. |
| W4 | Flow Outline = alternatif aksesibel penuh (keyboard/menu baris; focus order + key map S-3). |
| W5 | Before/after = ringkasan agregat + sample + label lineage; tidak ada klaim cell diff. |
| W6 | Join: null key tidak match; duplicate key **groups** per sisi; warning many-to-many hanya bila group >1 di kedua sisi; `_right` collision; diagnostik exact. |
| W7 | Cancel kooperatif antar-node: node in-flight selesai, tanpa partial result; hasil selesai dipertahankan. |
| W8 | **D10 (ratifikasi owner): node disabled = bypass** — output = input pertama, status `disabled`, diagnostic `disabled.bypass`. |
| W9 | **D13 (ratifikasi owner): union menambah `_source` = `input_1..n`** sesuai urutan input, suffix `_source_2` bila nama sudah ada; tipe bentrok = error. |
| W10 | Session-only; Undo/Redo disabled (P4); save/open, unified Explore shell, row lineage → P4/future. |

**Artefak terkunci:** `docs/design/workspace/` (README, flow, directions, wireframes 12 frame,
prototype + S-1/S-2/S-3, state-inventory, token-mapping, prototype-hooks, review-checklist,
design-review-round1*.md, response). Perubahan visual setelah FROZEN memerlukan review owner eksplisit
(C5). Simbol SF `union` yang terverifikasi adalah `arrow.triangle.branch` (A1; nama di tokens.md tidak
ada di macOS 13).

**Card `[UI]` TASK-P3-002 dibuka** setelah entri ini; bukti implementasi wajib (screenshot, keyboard,
kontras, test).

---

## P5 Learning + Aggregate/Unpivot — FROZEN 2026-12-03 (owner visual sign-off)

Owner menyetujui Design Spike P5 (`docs/design/p5/`) setelah **empat review independen §7**:
r1 FAIL (5B/8M/4M) → revisi 1 → r2 FAIL (2B/2M/2m) → revisi 2 → r3 FAIL (1B/2M/1m+3m) → revisi 3 →
**r4 PASS-WITH-CAVEATS (0 blocking / 0 major; R4-01/02/03 minor dokumentasi ditutup)**.
Laporan: `design-review-round1..4.md`; respons: `design-review-round1-response.md`.
**Keputusan owner:** FROZEN disetujui; **Q1 warna/ikon node = NETRAL SEMENTARA** (proposal belum diratifikasi).

### Kontrak yang dikunci

| # | Keputusan |
|---|---|
| P5-D1 | Aggregate inspector: Group by → Measures → Output columns → null semantics → validation → footer; staged Preview/Apply/Revert; output naming/suffix mengikuti P5-001. |
| P5-D2 | Unpivot inspector: Columns to rows → Kept columns → Name/Value → value type → output count; kolom tak terpilih dipertahankan; `name` = provenance, tanpa `_source`; tipe bentrok → **string + warning** `unpivot.mixedTypes`, Apply enabled. |
| P5-D3 | **Q1 NETRAL:** node Aggregate/Unpivot memakai `text-secondary` + label/ikon netral sampai owner memutuskan warna; proposal slate/plum di `token-mapping.md` §6 tetap **PENDING**, `tokens.md` tidak diubah. |
| P5-D4 | Learner layer: concept card/hint in-flow (bukan modal/overlay); Learner Mode default **OFF**; dismiss session-only (Q6/Q7); card/hint tidak pernah mengubah operation. |
| P5-D5 | Running: draft editable, **Apply/Preview disabled** sampai run selesai/cancel (keputusan owner 2026-12-03; menggantikan pertanyaan lama ST-06). |
| P5-D6 | A11y: target ≥24×24; tablist ARIA + roving tabindex; Learn dinamis per node; Esc mengembalikan fokus; `Hints (1)` hanya untuk node yang punya hint. |
| P5-D7 | Tipografi token: title 16, section/body 13, caption 11, mono 12 — tidak ada ukuran produk baru; node card 168×72, badge kanan-atas. |
| P5-D8 | Angka/preview: data statis dari fixture di prototipe; 15 frame + 18 crop + traceability ST-01…ST-44; apply mempertahankan hasil preview lama dengan label stale. |

**Caveat yang dikunci saat FROZEN:**
- Q1 (warna/ikon node) **belum diratifikasi** — implementasi `[UI]` wajib netral + label; perubahan token setelah ini butuh review owner eksplisit (C5).
- Bukti implementasi (AX/VoiceOver native, snapshot [UI] 1280×820 + 1100×700 light/dark) tetap wajib di card `[UI]`; FROZEN ini adalah kontrak desain, bukan bukti implementasi.
- Q4 (mixed-type string + warning) dan Q5 (`name` = provenance) mengikuti engine P5-002 yang sudah landed; Q6/Q7 (Learner OFF, dismiss session) diratifikasi bersama FROZEN.

**Artefak terkunci:** `docs/design/p5/` (README, directions, flow, state-inventory, token-mapping,
prototype-hooks, a11y-keyboard, review-checklist, `wireframes.html` 15 frame, `state-crops.html`
18 crop, `prototype.html`, laporan review r1–r4 + response).

**Card `[UI]` TASK-P5-004 dan TASK-P5-005 dibuka** setelah entri ini; bukti implementasi wajib
(snapshot, keyboard, AX, `verify.sh` hijau). Perubahan visual setelah FROZEN memerlukan review owner (C5).

---

## P5 Addendum — Guided Challenges + Right/Full join — FROZEN 2026-12-04 (owner visual sign-off)

Owner menyetujui addendum `TASK-P5-DESIGN-2` setelah **review independen §7**:
r1 **FAIL** (2 blocker: A-B7 baseline join, A-B12 Start confirmation; 1 major) → remediasi r1
(`c7c4fa0`) → r2 **PASS-WITH-CAVEATS** → delta check **PASS** (`46921b8`).
Laporan: `docs/design/p5/addendum/design-review-round1.md`, `design-review-round2.md`,
`design-review-round2-delta.md`; respons: `design-review-round1-response.md`,
`design-review-round2-response.md`.
**Owner decision 2026-12-04:** FROZEN disetujui dengan caveat; Q-C1 diselesaikan sebagai
**fixture data-only sebelum `[UI]` P5-006**, bukan perubahan engine/`Operation`.

### Kontrak yang dikunci

| # | Keputusan |
|---|---|
| P5-A1 | Guided Challenges = **panel tray bawah in-flow**, 32 px collapsed / expanded ≤40% window, bukan overlay/modal; entry flag di header Flow Outline + menu `Learn ▸ Guided challenges…` (`⌘⇧G`); toolbar tidak berubah. |
| P5-A2 | Satu challenge aktif; `Start`/`Next`/`Reset` mengganti flow sebagai **satu langkah undo** dan memakai dialog konfirmasi `Replace the current flow?` / `Reset this challenge?`; tidak ada auto-start/auto-run. |
| P5-A3 | Validator menilai **hasil output** (`ExecutionTable` + column specs), bukan urutan node/klik; target node non-input terpilih/terminal; snapshot epoch; state `empty/loading/ready/running/passed/not-yet/cancelled/result-changed/load-error`; hints 3 tingkat, reset. |
| P5-A4 | Tiga challenge: C1 `dirty.csv` (19.024 baris hasil dedupe; 6.394 NULL date; 1.938 NULL amount; sum 849.040,38), C2 `orders_400` + `customers` (400/153/247/27; inner 153; full 427), C3 `monthly_expenses` (design data/pending, 12×14 → 144 → 12×3; total 76.458,22). |
| P5-A5 | Join selector = segmented **`Inner / Left / Right / Full`**; **inner/left label, copy, 7 stats, key pairs, footer, missing-input/disabled/running tidak berubah**. Right/full menambah copy nullability + 8 stats (Matched left/right), output 180/427 pada fixture C2, `_right`/drop key dan warning many-to-many tetap FROZEN W6. |
| P5-A6 | Right/full persisted → **schema v5** (P5-007), migrasi/backup di sesi coding; addendum hanya kontrak UI/copy, bukan migrasi. |
| P5-A7 | **Q1 tetap NETRAL:** node Aggregate/Unpivot pada frame challenge memakai bar/ikon `text-secondary` + label; tidak ada `--prop-*`/warna proposal; `tokens.md` tidak diubah. |
| P5-A8 | Tipografi FROZEN 11/12/13/16 (20 hanya judul dokumen HTML); target ≥24×24; status check `Not yet` = warning + ikon + teks, bukan error. |

### Caveat yang dikunci saat FROZEN

- **Q-C1 (owner 2026-12-04):** fixture C3 belum ada di Phase 0. **Wajib menambah `monthly_expenses.csv` 12×14 data-only sebelum `[UI]` P5-006**; sampai itu C3 berstatus `Dataset pending` dan `Start`/`Next` ke C3 disabled. Tidak mengubah `Operation`/engine.
- **Q-C5:** urutan output right/full deterministik (left-driven lalu right-only) tetap **keputusan P5-007 engine**; addendum tidak mengunci urutan yang belum diimplementasikan. UI menampilkan urutan engine.
- **Q-C7/Q-C8/Q-C12/Q-J1:** alert native di `[UI]` (mock `alertdialog` di prototipe; native wajib menahan Tab + mengembalikan fokus); nullability di helper + `NULL` Preview; `Matched right` diturunkan exact; `_right` visual diuji di P5-007.
- **Mock/prototype:** viewer page menambahkan header di atas frame; “1100×700” adalah ukuran frame app, bukan viewport halaman. Tidak ada klaim AX/VoiceOver native atau validator nyata; bukti wajib di `[UI]`.
- **Q1** tetap netral sementara; perubahan token/warna node setelah ini memerlukan review owner eksplisit (C5).

**Artefak terkunci:** `docs/design/p5/addendum/` — README, `challenge-content.md`,
`join-selector.md`, `flow-copy.md`, `wireframes.html` (22 frame + 9 crop),
`prototype.html`, `state-inventory.md`, `a11y-keyboard.md`, `review-checklist.md`,
laporan review r1/r2/delta + respons.

**Card `[UI]` TASK-P5-006 (Guided Challenges) dan TASK-P5-007 (Right/Full join) dibuka secara
desain** setelah entri ini; coding tetap sesi terpisah. C3 hanya boleh diimplementasikan setelah
fixture data-only Q-C1 ditambahkan. Bukti implementasi (snapshot, keyboard, AX, `verify.sh`)
wajib.

---

## P5 Addendum JSON — Import/export chrome JSON — FROZEN 2026-12-05 (owner visual sign-off)

Owner menyetujui addendum `TASK-P5-008-UI-DESIGN` setelah **review independen §7**:
r1 **FAIL** (2 blocking: A-B7 sample `event_id` di dalam Int64, A-B2 duplikasi field di
baseline CSV prototype; 4 major: note per-kolom meluap terukur 16 px, copy export null
kontradiktif engine, copy `jsonRowNotObject` tidak persis engine, group `Decoding` tak
terdokumentasi) → remediasi → r2 **PASS** (semua temuan tertutup; diff CSS tetap nol;
note terukur 332×15; varian CSV Encoding ×1 persis FROZEN).
Laporan: `docs/design/p5/addendum-json-review-round1.md`, `addendum-json-review-round2.md`.
**Owner decision 2026-12-05 — DEC-BRIEF-24:** Q-J1 = **3 opsi encoding** (UTF-8 default ·
UTF-16 · UTF-32; engine honour `config.encoding`, salah pilih gagal clean
`unsupportedEncoding`); Q-J2 = **chip counted + note per-kolom, keduanya** (pola report
FROZEN + warn-mark; tanpa kind banner baru).

### Kontrak yang dikunci

| # | Keputusan |
|---|---|
| P5-J1 | Import mengikuti **ekstensi file** (`.json` → title `Import JSON`, chip `JSON`); tanpa dropdown format manual; section CSV-only (Parsing, Numbers, Missing values) **disembunyikan dari DOM** — bukan disabled. |
| P5-J2 | Missing values → **banner info tetap**: hanya JSON `null`/key absen = null; `""` tetap `""`; teks `NA` tetap `NA`. |
| P5-J3 | **Structure group** = copy statis tanpa kontrol (`Top level: array of objects`; nested → compact JSON text; banner key order/duplicate last-wins). `NestedValuePolicy` satu case — tidak ada picker. |
| P5-J4 | Encoding picker **3 opsi** (DEC-BRIEF-24); Dates tetap (format + locale) dengan hint all-values-parse; keduanya dalam group `Decoding` (JSON saja; CSV/TSV memakai group FROZEN — Encoding di Parsing, dates di Numbers & dates). |
| P5-J5 | Malformed rows radio FROZEN + hint `Applies to array items that are not objects.`; error dokumen memakai copy persis `Formatting.swift` (`invalidJSON`, `jsonTopLevelNotArray`, `jsonRowNotObject`). |
| P5-J6 | Warning JSON = **note per-kolom di bawah nama kolom + glyph ⚠ (kolom glyph grid FROZEN 16 px tidak diubah) + chip counted di report** (DEC-BRIEF-24); tanpa kind banner baru; angka frame = data desain, card `[UI]` wajib memakai `ImportReport` nyata. |
| P5-J7 | Export: segmented **`CSV · JSON`** menggantikan chip statis di section Format; CSV default; JSON **tanpa opsi** (semantik DEC-BRIEF-22 sebagai copy; UTF-8; ISO-8601; non-finite menolak dengan error); destination default ikut ekstensi `.json`, yang diketik pengguna tidak ditimpa diam-diam. |
| P5-J8 | Overwrite 2-step, source protection, artifact panel **FROZEN tidak berubah**; tidak ada entry point JSON lain (menu/drag-drop/toolbar). |
| P5-J9 | Sheet 920×668 / 720×660, dua kolom, footer, preview limit 5.000, staged preview — **FROZEN Explore tidak berubah**; varian CSV/TSV dirujuk FROZEN, tidak digambar ulang; tanpa token/warna/ukuran baru (diff CSS nol). |

### Caveat yang dikunci saat FROZEN

- **Bukti native belum ada:** AX tree, snapshot light/dark, keyboard walkthrough, dan
  announcement terverifikasi adalah **kewajiban card `[UI]` JSON** (rubrik §4;
  `a11y-keyboard.md` §7). FROZEN ini mengunci desain, bukan bukti implementasi.
- **Copy `[UI]` = `json-copy.md` verbatim** (termasuk §2.8 banner error); parafrase
  memerlukan review owner.
- **Q1 tetap netral** — addendum tidak menyentuh warna/ikon node; `tokens.md` tidak diubah.
- **Non-goals terkunci:** JSON Lines/streaming, nested relational/flattening, policy nested
  kedua, schema v7, entry point JSON di luar dua sheet, duplicate-key handling sebagai fitur.
- Open question **tidak ada** yang tersisa (Q-J1/Q-J2 ditutup DEC-BRIEF-24).

**Artefak terkunci:** `docs/design/p5/addendum-json/` — README, `json-copy.md`,
`state-inventory.md`, `wireframes.html` (6 frame + 2 crop), `prototype.html`,
`a11y-keyboard.md`, `review-checklist.md`; laporan review r1/r2 di
`docs/design/p5/addendum-json-review-round{1,2}.md`.

**Card `[UI]` JSON dibuka secara desain** setelah entri ini; coding tetap sesi terpisah.
Bukti implementasi (AX tree native kedua sheet varian JSON + snapshot light/dark, regression
varian CSV diff-nol, test chrome format detection/section visibility/destination
ekstensi/announcement/focus order, `verify.sh` hijau ≥517/517) wajib sebelum DONE.

---

## P6 Pivot UI — FROZEN 2026-12-06 (owner visual sign-off + DEC-BRIEF-29)

Owner memberikan **visual sign-off 2026-12-06** untuk addendum Pivot (`TASK-P6-009`):
`docs/design/p6/pivot/` (9 artefak). Sebelumnya review independen §7 oleh agent terpisah/read-only:
**r1 FAIL** (7 blocking / 10 major / 8 minor, `docs/design/p6/pivot-review-round1.md`) → remediasi →
**r2 PASS-WITH-CAVEATS** (2 major, `pivot-review-round2-delta.md`) → perbaikan → **r3 PASS**
(0 terbuka, `docs/design/p6/pivot-review-round3-final.md`). Reviewer tidak mengubah artefak.

**Keputusan owner 2026-12-06 — DEC-BRIEF-29:** Q-P1…Q-P5 sesuai rekomendasi; **Q1 node palette
DIRATIFIKASI** (menggantikan P5-D3 "netral sementara" untuk Aggregate/Unpivot); **N-15 ditutup**;
**P6-005 copy** disetujui. `tokens.md` dan `shell.html` diperbarui pada sesi FROZEN ini.

### Kontrak yang dikunci

| # | Keputusan |
|---|---|
| PV1 | Add Step grup **Reshape** = `Aggregate · Unpivot · Pivot`; label `Pivot`, ikon `square.grid.3x3` (bukan `tablecells`). |
| PV2 | Inspector urutan **Rows (1..n)** → **Columns from** → **Values** → **Output columns** → NULL disclosure → validasi → footer; tabs Config/Preview/Diagnostics FROZEN. |
| PV3 | Kolom turunan memakai **`Preview changes`** yang ada (eksekusi operasi penuh) — **tanpa engine API scan baru**; Q-P1. |
| PV4 | Preview eksplisit; tidak ada auto-preview per keystroke (FROZEN W2/P5-D5). |
| PV5 | **Apply diizinkan setelah validasi struktural** walau belum preview; hint "Preview to reveal"; Apply hanya menandai stale. |
| PV6 | Kolom turunan mengikuti urutan engine (**sorted by value**, per tipe kolom); tanpa sort manual v1. |
| PV7 | Tepat **satu measure**; `count(*)` = teks statis `All rows` (picker diganti, bukan disabled select). |
| PV8 | Guardrail: warning **>50 kolom / >10 jt cell** (Apply enabled); error **>1.000 kolom / >100 jt cell** (Apply disabled). |
| PV9 | NULL: key NULL baris sendiri; pivot NULL dibuang + count; cell kosong NULL; disclosure + Diagnostics, bukan banner per baris. |
| PV10 | Nama bentrok → suffix `_2` + marker + warning `pivot.renamedColumns`; bukan error. |
| PV14 | Output columns = daftar nama/tipe (bukan matriks data); matriks di tab Preview. |
| PV15 | 1100×700: inspector 280/sidebar 200, tabel scroll, footer tetap; tanpa panel baru. |
| PV16 | **Preview basi setelah edit**: outcome dibuang/ditandai, banner "Preview out of date", tabel lama tidak tampil; P6-010 wajib invalidasi. |
| PV17 | **Run gagal** (limit ditemukan saat Run) = node `failed`, banner, Diagnostics `operation.invalidConfiguration`. |
| PV18 | Error engine melewati **presentation adapter** §7.4 (strip `Invalid operation configuration: `, group angka, map `Min`→`Minimum`); test string persis; bila tidak diimplementasikan, tampilkan raw string. |
| PV19 | Reorder Rows = tombol **Move up/down** + `⌘↑`/`⌘↓` (pola P5 Group by), target ≥24×24; Remove target ≥24×24. |
| Q1 | **Aggregate** slate `#4F6D8C`/`#8FB0CC`; **Unpivot** plum `#9A4D8F`/`#C98BBF`; **Pivot** sage `#5C7C6B`/`#93BFA7`; **calculated field** netral `text-secondary` (belum ada UI). Semua ≥3:1 non-teks; ikon+label tetap penanda utama. |
| N-15 | **Semua chip status** memakai latar **opaque `surface-elevated` + border** (bukan tint translusen). Idle selected: 3,86 → **5,90** dark; 4,52 → **6,35** light. Nilai token tidak berubah; prosa 4,93 (surface) vs 3,86 (selected) direkonsiliasi di `tokens.md` §1. |
| P6-005 | `distinct` sampled: meta `distinct ≥N` (tanpa `· sampled`), detail `≥N · sampled`, tooltip `Lower bound from a sample of N of M rows`; full profile tidak berubah; **tanpa caption/hint line** baru. |

### Perubahan visual yang menyertai FROZEN

- `docs/design/tokens.md` §2: baris `aggregate`/`unpivot`/`pivot` (slate/plum/sage) +
  `calculatedField` netral; ikon tetap wajib diverifikasi A1 saat implementasi.
- `docs/design/shell.html`: token `--ds-node-aggregate/unpivot/pivot` (light/dark) dan aturan
  `.st-ok/.st-warn/.st-idle/.st-err` opaque `surface-elevated` + border.
- Implementasi `NodeStyle.swift`/chip SwiftUI mengikuti token ini di **P6-010** (bukan di sesi desain).

### Caveat yang dikunci saat FROZEN

- **Bukti native belum ada:** AX tree, snapshot light/dark 1280×820 + 1100×700, keyboard
  walkthrough, announcement, dan regresi FROZEN adalah **kewajiban `TASK-P6-010`**; FROZEN ini
  mengunci desain, bukan bukti implementasi.
- **Copy `[UI]` = `pivot-copy.md`** setelah presentation adapter §7.4; parafrase butuh review owner.
- **Preview cost:** `Preview changes` mengeksekusi operasi penuh; P6-010 wajib progress + Cancel,
  mengukur 1M, dan mengusulkan fallback engine scan API bila preview > target interaktif.
- **Q1 ikon:** `square.grid.3x3` wajib diverifikasi di macOS 13 (A1); bila tidak ada, ajukan
  alternatif — jangan fallback ke `tablecells` (dipakai Select/Remove).
- **Calculated field tetap netral** sampai design card UI-nya; Q1 tidak memberi warna ke node itu.
- **Non-goals terkunci:** multi-measure, top-N "Other", sort manual kolom, totals/subtotals,
  out-of-core, engine API scan nilai unik, perubahan `Operation`/schema.
- **N-15** menutup caveat P1 (3,86 selected-row); amendment ini tidak mengubah nilai token apa pun.

**Artefak terkunci:** `docs/design/p6/pivot/` — README, `pivot-copy.md`, `state-inventory.md`,
`wireframes.html` (8 frame + 4 crop), `prototype.html` (9 skenario), `a11y-keyboard.md`,
`token-recommendations.md`, `explore-distinct-addendum.md`, `review-checklist.md`; laporan review
r1/r2/r3 di `docs/design/p6/`.

**Card `[UI]` `TASK-P6-010` (Pivot) dibuka** setelah entri ini; coding sesi terpisah. Bukti
implementasi (AX tree native, snapshot light/dark + 1100, test model/UI, `verify.sh` hijau
≥654/654, save/open schema v8) wajib sebelum DONE.
