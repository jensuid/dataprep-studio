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
