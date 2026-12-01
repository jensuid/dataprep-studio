# Design Spike — Explore (P2)

> **Card:** TASK-P2-DESIGN · **Status: KEPUTUSAN OWNER DIRATIFIKASI; REVIEW UX/VISUAL R1 FAIL — REVISI DIPERLUKAN; FROZEN BELUM.**
> Artefak ini disiapkan untuk review owner. Tidak ada status FROZEN yang diklaim di sini;
> FROZEN hanya lewat review eksplisit owner (`docs/design/FROZEN.md`).
> **Basis kontrak:** engine P2 `p2-engine-gate` (verify 204/204, 2026-12-01; REM-4 `6bbdc59`) + Design Foundation FROZEN (`tokens.md`, `shell.html`).

---

## 1. Tujuan spike

Menetapkan **alur, tata letak, state, copy, dan titik wiring** untuk slice Explore sebelum card `[UI]`
dibuka (C1). Fokus milestone P2:

1. **Import** CSV/TSV dengan dialog lengkap §4.2 dan perilaku malformed/partial yang jujur.
2. **Preview** bounded yang membedakan null / empty / invalid dan menandai sort sebagai *preview-only*.
3. **Profile** quick vs full dengan label basis `exact`/`sampled`, progress, dan cancel.
4. **Export** CSV dengan estimasi, warning, proteksi source, dan konfirmasi overwrite.
5. **State inventory** untuk empty/loading/partial/warning/error/cancel, termasuk evicted + reload dan
   source changed/missing — semuanya tercermin dari kontrak engine yang ada, bukan fitur yang dikarang.

**Non-goals:** implementasi UI produksi, perubahan token/Foundation (butuh DEC-BRIEF terpisah), workflow
canvas/transformasi (P3), chart library, persistence project (`*.dataprep` replay), benchmark 1M row.

## 2. Ringkasan

- **Arah yang direkomendasikan:** **A — Table-first, profile in inspector**, dengan dua pinjaman dari
  arah C: seleksi kolom di grid menyinkronkan fokus profile, dan import sheet memakai *live sample*
  (preview import sungguhan, bukan mock). Alasan utama: fidelity ke §3.1/FROZEN shell dan lebar grid
  tetap layak pada window minimum 1100 px. Lihat `directions.md`.
- **Golden path:** `Add Data → Import sheet (preview dulu) → Load full file → Preview grid → Profile
  quick/full → Export sheet → artifact`. Detail di `flow.md`.
- **Prinsip copy:** istilah engine dipakai apa adanya — `sampled`, `invalid`, `preview-only`, `pinned`,
  `evicted`, `Rows read / imported / skipped / quarantined / omitted`.
- **Prinsip kejujuran:** partial import, sampled stats, dan estimasi memori selalu diberi label eksplisit;
  tidak ada angka yang diklaim *exact* bila basisnya sample (gate B-02).

## 3. Artefak

| File | Isi | Status |
|---|---|---|
| `README.md` | Tujuan, ringkasan, daftar artefak, status | Reviewable |
| `flow.md` | Problem frame, JTBD, golden path import→preview→profile→export, cabang error/empty/cancel/evicted | Reviewable |
| `wireframes.html` | Low-fi semua layar/overlay + state error/limitasi; token Foundation, light+dark | Reviewable |
| `directions.md` | 3 arah desain, trade-off, skor, rekomendasi | Reviewable |
| `state-inventory.md` | Matriks state per layar + sample vs full profile | Reviewable |
| `token-mapping.md` | Pemetaan elemen → token existing + catatan kontras N-15 | Reviewable |
| `prototype-hooks.md` | ID/annotation + engine call untuk wiring SwiftUI | Reviewable |
| `review-checklist.md` | Keputusan owner, copy, prioritas state, a11y, gap "needs contract" | **Menunggu owner** |

Cara review: buka `wireframes.html` di browser (toggle tema di kanan atas), baca `flow.md` dan
`directions.md` berurutan, lalu isi keputusan di `review-checklist.md`.

## 4. Basis & batas

- **Dibaca dan dipakai:** `docs/EXECUTION_PROTOCOL.md` §4a; `docs/design/README.md`, `tokens.md`,
  `FROZEN.md`, `shell.html`; Spek §3.1–§3.7, §4.2, §4.3, §4.8, §7.1, §5.3, §6.4;
  `docs/implementation/STATE.md`/`TASKS.md`; `docs/phase-2/gate-report-round1.md`..`round4.md`;
  kontrak engine `Sources/DataEngine/*.swift` (read-only).
- **Token:** hanya token FROZEN di `tokens.md`. Tidak ada token baru. Tidak ada hard-code warna baru di
  wireframe selain nilai token yang sama.
- **Tidak diubah:** `Sources/`, `Tests/`, `docs/implementation/`, `docs/plan/`, `docs/phase-2/`,
  `Package.swift`, `docs/design/FROZEN.md`, `tokens.md`, `shell.html`.
- **Tidak dijalankan:** `swift build`/`swift test` (build dipakai subagent lain).

## 5. Known issues & gap (ringkas)

| ID | Isu | Dampak desain | Status |
|---|---|---|---|
| N-15 residual | Dark idle chip di atas baris terpilih 3.86:1; light 4.51:1 (borderline) | Explore **tidak menempatkan chip `idle` di baris terpilih**; status dataset tidak memakai `idle` | Known issue, backlog P1 |
| N-22 | Export default tidak mewarisi `encoding`/`quoteCharacter` | **Fixed `6bbdc59`** — default mewarisi config; sheet menampilkan nilai efektif dan boleh override encoding | Selesai (REM-4) |
| N-21 | Separator numerik newline/quote diterima export | **Fixed `6bbdc59`** — validator menolak newline/delimiter/quote | Selesai (REM-4) |
| M-09 deferral | Histogram bin & type confidence belum ada di engine | Profile menampilkan **top values** (kontrak ada); histogram tidak dirender | Needs contract |
| M-07 deferral | Import config belum dipersist ke `*.dataprep` | Reopen project belum dijanjikan di Explore; hanya replay dalam sesi | Needs contract |
| M-06 deferral | Preflight = estimasi, bukan jaminan RAM | Copy memakai "estimate", bukan "fits"; benchmark 1M row → P6 | Known issue |
| DEC-BRIEF-9 | `pin` = kontrak "currently in use" | Dataset aktif di Explore wajib di-pin; UI menampilkan pin state | Wajib wiring |
| DEC-BRIEF-13 | Quoted = literal | Import sheet menjelaskan `"NA"` ≠ null; preview menampilkan hasilnya | Copy decision |

Gap kontrak lengkap (histogram, confidence, diagnostics evidence, export preflight, relink, quote export)
didaftar di `review-checklist.md` §6 sebagai **needs contract** — bukan diklaim ada.

## 6. Langkah berikut

1. Review owner: putuskan arah (D1–D2), setujui copy (`review-checklist.md` §4), prioritas state (§5), dan a11y (§7).
2. Revisi artefak → review UX/visual di sesi berbeda (protokol §4a/C6).
3. FROZEN hanya setelah keputusan tercatat; card `[UI]` TASK-P2-005 baru boleh dibuka setelah
   **TASK-P2-REM-4** selesai (DEC-BRIEF-15).
