# DataPrep Studio — Proses Desain UI/UX

> **Status:** DRAFT — menunggu ratifikasi owner (bersama `docs/EXECUTION_PROTOCOL.md`).
> Sumber kebenaran ganda: **Spek** = perilaku/kontrak; **`docs/design/`** = visual/tata-letak/alur. Konflik → DEC-BRIEF.

## Prinsip

1. **Tidak ada implementasi UI tanpa desain yang di-review.** Card `[UI]` hanya dibuka setelah design spike milestone terkait `FROZEN`.
2. **Anti big-design-up-front:** spike hanya untuk layar milestone aktif; prototype hi-fi = golden path saja.
3. **Kontrak visual terkunci:** Design Foundation berubah hanya lewat review eksplisit.
4. **Review oleh mata yang berbeda:** UX/visual review dieksekusi di sesi/agent berbeda dari pembuat; owner melakukan visual review sebelum FROZEN.

## Peta design deliverable per milestone kode

| Milestone | Design deliverable | Gate |
|---|---|---|
| P1 (foundation, tanpa UI) | **Design Foundation** — `tokens.md` (warna semantik light+dark, tipografi SF + monospaced digits, spacing, radius, node-type color/icon mapping, chart palette, state tokens) + `shell.html` (hi-fi 4-region workspace per Spek §3.1, data dummy realistis) | FROZEN sebelum card UI pertama mana pun |
| P2 (engine + Explore) | **Spike Explore** — flow.md (import → preview → profile → export), wireframe low-fi per layar/overlay (import dialog lengkap §4.2, preview paginated, kolom profile, dialog export), prototype hi-fi golden path | FROZEN sebelum card `[UI]` Explore |
| P3 (canvas + transformasi) | **Spike Workspace** — canvas, node cards (§3.3), inspector (§3.4), before/after (§3.6), join diagnostics (§4.5), empty/warning/error states | FROZEN sebelum card `[UI]` Workspace |
| P4 (reliability & UX pass) | QA visual + aksesibilitas (bukan spike baru) — checklist keyboard-only, VoiceOver label, light/dark | Gate P4 |

## Format Design Spike (per milestone)

```
docs/design/p{n}/
  flow.md           ← flow map layar milestone (siapa masuk/keluar, state per layar)
  wireframes/       ← low-fi semua layar (struktur & hierarki; grey-box)
  prototype.html    ← hi-fi golden path SAJA (self-contained, data dummy realistis C4)
  review-ux.md      ← heuristic walkthrough + temuan + revisi
  review-visual.md  ← konsistensi tokens + estetika + revisi
  FROZEN.md         ← tanggal freeze + daftar layar final + keputusan owner terkunci
```

Gate: review UX + visual di **sesi berbeda** dari pembuat → owner visual review → FROZEN → card `[UI]` dibuka.

## Sinkronisasi plan kode ↔ UI/UX

Satu board (`docs/implementation/TASKS.md`), dua jalur per milestone:
- **B** = domain/backend card.
- **D** = design card (foundation/spike/review/fix).
- Card `[UI]` jalur B bergantung pada `FROZEN` card D terkait (C1).
- Pipelining (C7): card D milestone P(n+1) boleh berjalan saat card B P(n) dieksekusi.

## Perbedaan disengaja dari ClusterLab

- Tipografi & komponen: pakai **AppKit/SwiftUI native** (SF Symbols, system fonts) sesuai Spek §3.7 — bukan font/komponen web.
- Prototype hi-fi tetap **HTML self-contained** (mudah direview owner di browser) tapi token-nya meniru token SwiftUI yang akan dipakai, supaya implementasi setia pada prototype.
- QA visual native macOS = screenshot via window capture pada dua tema; checklist keyboard-only tetap.
