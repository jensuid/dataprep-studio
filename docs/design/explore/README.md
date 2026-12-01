# Design Spike — Explore (P2)

> **Card:** TASK-P2-DESIGN · **Status: FROZEN 2026-12-02** (owner visual sign-off light+dark 1280×820 & 1100×700).
> Riwayat: r1 FAIL → revisi 1 → r2/r3 PASS-WITH-CAVEATS. Caveat terkunci (D6 conditional, F-21 native
> evidence `[UI]`, R3-01 minor, a11y evidence `[UI]`) tercatat di `docs/design/FROZEN.md`.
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
  `evicted`. Pemetaan report: `rowsRead` = “read”, `rowsImported` = “loaded”, `rowsSkipped` = “skipped”,
  `rowsQuarantined` = “quarantined”, `rowsOmitted` = “not loaded”.
- **Prinsip kejujuran:** partial import, sampled stats, dan estimasi memori selalu diberi label eksplisit;
  tidak ada angka yang diklaim *exact* bila basisnya sample (gate B-02).

## 3. Artefak

| File | Isi | Status |
|---|---|---|
| `README.md` | Tujuan, ringkasan, daftar artefak, status | Revision 2 |
| `flow.md` | Problem frame, JTBD, golden path import→preview→profile→export, cabang error/empty/cancel/evicted | Revision 2 |
| `wireframes.html` | Low-fi semua layar/overlay + state error/limitasi; token Foundation, light+dark; frame 1100 & 1280 | Revision 2 |
| `directions.md` | 3 arah desain, trade-off, skor, rekomendasi | Revision 2 |
| `state-inventory.md` | Matriks state per layar + sample vs full profile | Revision 2 |
| `token-mapping.md` | Pemetaan elemen → token existing + catatan kontras N-15 | Revision 2 |
| `prototype-hooks.md` | ID/annotation + engine call untuk wiring SwiftUI | Revision 2 |
| `review-checklist.md` | Keputusan owner (decided), copy, prioritas state, a11y, gap "needs contract" | **Revision 2 — FROZEN pending sign-off** |
| `design-review-round1-response.md` | Respons r1 (historis) | Revision 1 |
| `design-review-round2-response.md` | Respons R2-01..R2-12 → status + bukti | Revision 2 |

Cara review r2: buka `wireframes.html` (toggle tema di kanan atas), baca `design-review-round1-response.md`, lalu verifikasi F-01..F-17 dan ukuran frame/sheet di W10 §10.6.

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
| M-09 deferral | Histogram bin & type confidence belum ada di engine | Top values hanya dirender bila `topDistribution != nil` (string/low-cardinality); `total` distinct >20 → `nil`. Histogram tidak dirender. | Needs contract |
| M-07 deferral | Import config belum dipersist ke `*.dataprep` | Reopen project belum dijanjikan di Explore; hanya replay dalam sesi | Needs contract |
| M-06 deferral | Preflight = estimasi, bukan jaminan RAM | Copy memakai "estimate", bukan "fits"; benchmark 1M row → P6 | Known issue |
| DEC-BRIEF-9 | `pin` = kontrak "currently in use" | Dataset aktif di Explore wajib di-pin; UI menampilkan pin state | Wajib wiring |
| DEC-BRIEF-13 | Quoted = literal | Import sheet menjelaskan `"NA"` ≠ null; preview menampilkan hasilnya | Copy decision |

Gap kontrak lengkap (histogram, confidence, diagnostics evidence, export preflight, relink) didaftar di
`review-checklist.md` §6 sebagai **needs contract** — bukan diklaim ada. N-21/N-22 sudah **fixed** oleh REM-4.

## 6. Langkah berikut

1. R2 review memverifikasi F-01..F-17 dan bukti ukuran; minor F-18..F-27 boleh menyusul sebelum `[UI]` bila dicatat.
2. Jika r2 PASS → owner visual review 1280×820 + 1100×700 → FROZEN dicatat di `docs/design/FROZEN.md`.
3. Card `[UI]` TASK-P2-005 tetap **BLOCKED** sampai FROZEN; REM-4 sudah selesai (`6bbdc59`).
