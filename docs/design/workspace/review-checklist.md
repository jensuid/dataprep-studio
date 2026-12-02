# Workspace — Review Checklist & Locked Decisions

> **Card:** TASK-P3-DESIGN · Status: **FROZEN 2026-12-02** (owner approves D1–D25 incl. D10/D13).
> Perubahan setelah FROZEN butuh review eksplisit (C5).

---

## 1. Keputusan desain (D1–D25)

| # | Keputusan | Alasan / acuan |
|---|---|---|
| D1 | IA: canvas tengah, Data Sources + Flow Outline kiri, inspector Config/Preview/Diagnostics kanan | §3.1; Arah A |
| D2 | Arah A + outline alternatif penuh + before/after di inspector (bukan drawer) | `directions.md` skor 4.45 |
| D3 | Node card 168×72, left bar 3px, ikon 22, judul 1 baris + ellipsis, summary 1 baris, counts mono 12, status badge sudut | §3.3; FROZEN node card |
| D4 | Edge bezier horizontal, 1.5px; selected/aktif 2px accent; tidak ada label edge | "jangan terlalu banyak badge"; dependency terbaca dari arah |
| D5 | Klik = select; drag node = pindah (tidak stale); pan = drag background; zoom 25–200% + Fit + 100% | §3.1 canvas pan/zoom/fit |
| D6 | Connect: klik output port → klik input port target; Esc batal; invalid → banner alasan; alternatif menu "Connect to…" di outline | §3.3 connection editing; §3.8 keyboard |
| D7 | Add Step menempel pada node terpilih (atau output terakhir); join/union input ke-2 via drag atau picker | alur linear MVP |
| D8 | Config staged: **Preview changes** (tidak commit) / **Apply** (commit → stale) / **Revert**; tidak run per keystroke | §3.4 |
| D9 | Run hanya stale + downstream; Cancel kooperatif antar-node; hasil selesai dipertahankan | §5.5 |
| D10 | Node disabled = **bypass** (output = input pertama) + diagnostic info; WAJIB ratifikasi owner | Spek diam → N1/DEC-BRIEF |
| D11 | Export memakai node terpilih (atau output) dan sheet P2; tidak ada output-node selector lanjutan | §4.8; P4 |
| D12 | Join: key pair per kolom; null key **tidak pernah match**; right key column di-drop bila namanya sama dengan left; collision lain suffix `_right`; `duplicateLeftKeys`/`duplicateRightKeys` = jumlah **key group** dengan >1 baris di sisi itu; warning many-to-many hanya bila satu group >1 di **kedua** sisi | §4.5 |
| D13 | Union: exact name, urutan = input pertama, kolom hilang = NULL, tipe bentrok = error; kolom provenance `_source` = `input_1..n` sesuai urutan input (suffix `_source_2` bila nama sudah ada); WAJIB ratifikasi owner; state digambar di `prototype.html` S-2 | §4.6; N2/DEC-BRIEF |
| D14 | Before/after = ringkasan agregat + sample + label "aggregate summary; cell diff needs lineage"; tidak ada klaim diff | §3.6 |
| D15 | Copy English; istilah engine dipertahankan (`stale`, `bypass`, `NULL`, `sampled`) | D12 Explore |
| D16 | Toolbar: `Flow — Untitled` + `Session only · not saved`; Add Data, Add Step, Run/Cancel, Undo/Redo **disabled (P4)**, Export, toggles | §3.1; N6 |
| D17 | Inspector tabs Config/Preview/Diagnostics; tab Preview memuat before/after + tabel bounded 100 | §3.4/§3.6 |
| D18 | Empty flow: satu primary Add Data; Add Step/Run/Export disabled terlihat | §3.2 |
| D19 | Stale tidak menghapus hasil lama: hasil ditandai "stale — run to update" | kejujuran |
| D20 | Data Sources menampilkan nama, rows×cols, status source (changed/missing bila terdeteksi) | §4.1 |
| D21 | A11y: Flow Outline = alternatif penuh (connect/rename/disable/delete/run-from-here); node label = judul + kind + status + counts; edge diringkas di outline ("inputs: …"); target 24×24; Reduce Motion; AA light/dark | §3.8; A1–A12 Explore |
| D22 | State minimum: ST-01..ST-35 (`state-inventory.md`) wajib ada; screenshot evidence untuk yang relevan | C6 |
| D23 | Prototype memakai fixture `orders.csv` + `customers.csv` (bukan lorem) | C4 |
| D24 | Workspace **session-only**; tidak ada Save affordance; label eksplisit | N4/P4 |
| D25 | Panel collapse ada di 1100×700; canvas minimal 540 px; toolbar tidak terpotong | §3.1 layout |

## 2. Copy (final)

Copy deck lengkap di `flow.md` §5. Kunci: `Preview changes`, `Apply`, `Revert`,
`Unapplied changes`, `Needs 2 inputs`, `stale — run to update`,
`NULL keys never match`, `Aggregate summary. Cell-level diff needs stable row lineage (not in this build).`,
`Session only · not saved`, `Undo arrives in P4`.

## 3. Prioritas state (untuk `[UI]`)

| Prioritas | State | Alasan |
|---|---|---|
| P0 | ST-01, 02, 04, 05, 07, 08, 09, 12, 23, 24, 26, 27, 29, 30, 33 | golden path + kegagalan inti + join |
| P1 | ST-03, 06, 10, 13, 16, 17, 19, 21, 25, 28, 31, 32, 34 | kejujuran + keyboard + tema |
| P2 | ST-11, 14, 15, 18, 20, 22, 35 | polish/edge (tetap diimplementasi, bukti boleh selektif) |

## 4. Aksesibilitas (A1–A12, wajib bukti saat `[UI]`)

| # | Kontrak |
|---|---|
| A1 | Semua aksi punya jalur keyboard (toolbar shortcuts, outline menu, inspector Tab order) |
| A2 | Focus ring 2px accent terlihat di light+dark; posisi fokus dipertahankan saat tab berganti |
| A3 | Node card & outline row: accessibilityLabel = `"<Title>, <kind>, <status>, <rows> rows, <cols> columns"` |
| A4 | Canvas punya accessibilityLabel ringkas; detail lewat outline (bukan mengekspos semua node sebagai satu elemen) |
| A5 | Status tidak warna-saja (ikon + teks); warning icon punya label |
| A6 | Target klik ≥24×24 (port boleh 24 dengan visual 8) |
| A7 | Kontras teks AA di light+dark (token FROZEN); status chip memakai `*-text` |
| A8 | Reduce Motion: tanpa animasi edge/run (offset/scale instan) |
| A9 | Focus order: toolbar → sidebar (sources → outline) → canvas → inspector. Arrow up/down moves outline/canvas selection; Enter configures; Shift+F10 opens the row menu (Configure, Run from here, Rename, Duplicate, Disable, Connect to…, Delete); Esc cancels connect/selection. Key map drawn in `prototype.html` S-3 |
| A10 | VoiceOver: perubahan status diumumkan (`Running 2 of 4`, `Step failed`), bukan hanya visual |
| A11 | Preview table: header bisa dibaca, sel null/empty/invalid punya label berbeda |
| A12 | Tidak ada time-limited hint; diagnostic bisa dibuka ulang di tab Diagnostics |

## 5. Needs-contract (blokir FROZEN?)

| ID | Isu | Keputusan |
|---|---|---|
| N1 | Disabled = bypass | **D10** dipakai di slice; minta ratifikasi owner saat FROZEN |
| N2 | Union `_source` | **D13** dipakai; minta ratifikasi owner saat FROZEN |
| N3 | Cache signature | implementasi in-memory; tidak mengubah UI; P4 |
| N4 | Save/open | P4; label session-only |
| N5 | Unified shell | P4; Explore via `--explore` |
| N6 | Undo/redo | P4; tombol disabled |
| N7 | Row lineage/diff | future; copy jujur |
| N8 | Error diagnostics untuk export | P4 |

**Kesimpulan:** tidak ada blocker desain yang belum diputuskan; N1/N2 butuh satu kalimat
ratifikasi owner bersamaan dengan FROZEN.

## 6. Bukti yang harus dihasilkan `[UI]`

1. Screenshot 1280×820 + 1100×700 light+dark untuk ST P0 (minimum 12 PNG).
2. Keyboard-only walkthrough: Add Data → Add Step → config → Preview → Apply → Run → Export.
3. Light/dark contrast check untuk chip status + banner.
4. Test: graph edit/stale, preview-not-commit, apply-not-run, cancel, connect invalid, join diagnostics.
5. `scripts/verify.sh` hijau + source file tidak berubah saat export.
