# Design Spike — Workspace (P3)

> **Card:** TASK-P3-DESIGN · **Status: FROZEN 2026-12-02** (owner sign-off; D10/D13 diratifikasi). Artefak terkunci; perubahan butuh review owner eksplisit (C5).
> **Basis kontrak:** Spek §3.1–§3.8, §4.4–§4.6, §4.8, §5.5, §5.7; Design Foundation FROZEN
> (`docs/design/tokens.md`, `shell.html`); Explore FROZEN (`docs/design/explore/`); engine P2
> (`p2-engine-gate`) + workspace execution contract (`TASK-P3-001`).
> **Non-goals:** implementasi UI produksi, undo/redo dan project persistence (P4), aggregate/pivot,
> unified Explore↔Prepare shell (needs contract, lihat §6), token baru.

---

## 1. Tujuan spike

Menetapkan **alur, tata letak, state, copy, dan titik wiring** untuk slice Workspace sebelum card
`[UI]` TASK-P3-002 dibuka (C1). Fokus milestone P3:

1. **Canvas flow** — node card (§3.3), edge, pan/zoom/fit, selection, drag, connect; state eksekusi
   per node (idle/queued/running/succeeded/warning/failed/cancelled/stale/disabled).
2. **Inspector** (§3.4) — struktur seragam: title → required config → advanced (collapsed) →
   validation → preview summary → Apply/Revert, dengan staged config (tidak run per keystroke).
3. **MVP operations** (§4.4–§4.6) — filter, select/remove columns, string cleanup, null handling,
   dedupe, type conversion, split column, join (inner/left), union; plus output/pass-through.
4. **Before/after** (§3.6) — ringkasan agregat + sample; tidak menjanjikan cell diff.
5. **Join diagnostics** (§4.5) — angka exact + warning many-to-many; bukan Venn saja.
6. **State inventory** — empty, tidak ada selection, config, preview, diagnostics, running, stale,
   failed, cancelled, disabled, missing input, connect invalid, empty result, window minimum.
7. **Aksesibilitas** — Flow Outline sebagai alternatif penuh canvas (§3.8), keyboard walkthrough,
   label status, target 24×24, light/dark.

## 2. Ringkasan rekomendasi

- **Arah A — canvas-first flow board** (rekomendasi): canvas di tengah sesuai §3.1 "Default: visual
  flow canvas"; sidebar kiri memuat **Data Sources** dan **Flow Outline** (alternatif aksesibel);
  inspector kanan memuat Config / Preview / Diagnostics. Dua arah lain (outline-first, split
  canvas+bottom table) dievaluasi di `directions.md`.
- **Golden path:** `Add Data → input node → Add Step → configure → Preview → Apply → Run →
  before/after → Export`. Detail di `flow.md`.
- **Kejujuran hasil:** preview/apply terpisah; `stale` selalu terlihat; before/after hanya agregat
  bila lineage belum ada; join menampilkan angka + warning row multiplication.
- **Perubahan dari shell P1:** centre region kembali ke canvas (sesuai shell FROZEN); toolbar
  ditambah Add Step / Run / Cancel; Undo/Redo tampil **disabled** dengan copy "planned for P4" —
  tidak ada tombol yang berpura-pura berfungsi.

## 3. Artefak

| File | Isi | Status |
|---|---|---|
| `README.md` | Tujuan, ringkasan, artefak, batas | Review |
| `flow.md` | Problem frame, JTBD, golden path, cabang state, copy deck | Review |
| `directions.md` | 3 arah + trade-off + skor + rekomendasi | Review |
| `wireframes.html` | Low-fi semua layar/state, frame 1280×820 & 1100×700, light+dark | Review |
| `prototype.html` | Hi-fi **golden path** + 3 supporting inspector crops (clean config, union type conflict, outline menu/key map), data dummy fixtures, self-contained | Review |
| `state-inventory.md` | Matriks state per region/komponen + trigger (termasuk ST-36 union) | Review |
| `token-mapping.md` | Elemen → token FROZEN + pemakaian baru tanpa token baru | Review |
| `prototype-hooks.md` | ID/annotation → view, model, engine call | Review |
| `review-checklist.md` | Keputusan D1–D25, copy, prioritas, a11y, needs-contract | Review |
| `design-review-round1.md` | Review UX independen (§7) | Pending |
| `design-review-round1-visual.md` | Review visual/token independen (§7) | Pending |
| `design-review-round1-response.md` | Respons + bukti revisi | Pending |

Cara review: buka `wireframes.html` (semua state, toggle tema/frame), lalu `prototype.html`
(golden path), baca `review-checklist.md` §1–§6, dan verifikasi klaim di `state-inventory.md`.

## 4. Batas & basis

- **Dibaca/dipakai:** `docs/EXECUTION_PROTOCOL.md` §4a; `docs/design/README.md`, `tokens.md`,
  `FROZEN.md`, `shell.html`; Explore FROZEN + `token-mapping.md`; Spek §3–§5.
- **Token:** hanya token FROZEN. Tidak ada warna/tipografi/spasi baru. Node-type/status style
  berasal dari `tokens.md` §2–§3.
- **Tidak diubah:** `Sources/`, `Tests/`, `docs/implementation/`, `docs/plan/`, `Package.swift`,
  `tokens.md`, `shell.html`, FROZEN Explore.
- **Data dummy:** `orders.csv` (8.000 baris, 12 kolom) + `customers.csv` (180 baris) +
  `returns_2025.csv` (5.500 baris) dari `SnapshotFixture` — bukan lorem ipsum (C4).
- **Tidak dijalankan:** build/test (slice berjalan di card terpisah).

## 5. Risiko desain yang disengaja

| Risiko | Mitigasi |
|---|---|
| Canvas mengalahkan aksesibilitas | Flow Outline selalu ada, aksi lengkap via keyboard/menu; node/edge diringkas sebagai teks |
| Inspector 320 px sempit untuk tabel preview | preview bounded 5–6 kolom + horizontal scroll; detail sel ada di tab Preview; tidak ada nested scroll |
| Banyak state eksekusi di node card | hanya 1 badge status + 1 warning icon + counts; detail di inspector (§3.3 "not too many badges") |
| Staged config membingungkan | tiga tombol jelas: Preview changes (tidak commit), Apply (commit → stale), Revert; banner "unsaved changes" |
| Before/after tanpa lineage | label eksplisit "aggregate summary — row-level diff needs lineage"; sample affected rows dari preview view, bukan klaim diff |
| Join 2 input di canvas menyulitkan | port input ke-2 terlihat pada node join; connect via canvas **atau** picker "Right input" di inspector |

## 6. Needs-contract (bukan diklaim ada)

| ID | Gap | Dampak | Status |
|---|---|---|---|
| N1 | Semantik node **disabled** tidak diatur Spek | slice memilih **bypass** (output = input pertama) + diagnostic; butuh ratifikasi owner | **DEC-BRIEF** |
| N2 | Union **provenance column** tidak punya nama di Spek | slice memakai `_source` dengan nilai `input_1..n` sesuai urutan input (suffix `_source_2` bila nama sudah ada); butuh ratifikasi | **DEC-BRIEF** |
| N3 | Cache/signature eksekusi belum punya kontrak persistensi | cache in-memory per node config+upstream; cukup untuk session slice | Needs contract P4 |
| N4 | Project save/open + panel sizes persist | P3 = session only; label toolbar eksplisit | P4 |
| N5 | Unified Explore↔Prepare shell | slice = Workspace default; Explore tetap dapat dijalankan (`--explore`) | P4 |
| N6 | Undo/redo | tombol disabled + copy "planned for P4" | P4 |
| N7 | Row lineage / cell diff | before/after agregat saja + label | Future |
| N8 | Error diagnostics sebagai sumber D6 export | export tetap memakai warning P2; tidak ada "Export anyway" | P4 |

## 7. Langkah berikut

1. Review UX + visual di sesi/agent berbeda (§7) → `design-review-round1*.md`.
2. Respons + revisi → `design-review-round1-response.md`.
3. Owner visual review 1280×820 & 1100×700 (light+dark) → FROZEN dicatat di `docs/design/FROZEN.md`.
4. Card `[UI]` TASK-P3-002 dibuka hanya setelah FROZEN (C1).
