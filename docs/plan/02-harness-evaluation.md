# Evaluasi Harness ClusterLab & Rekomendasi Adopsi untuk DataPrep Studio

**Input direview:** `clusterLab/docs/EXECUTION_PROTOCOL.md`, `docs/implementation/STATE.md`, `TASKS.md`, `docs/design/` (FROZEN.md, tokens.md, m1/, m2/), `docs/implementation/sessions/`, QA reports (r1/r2/addendum/r2b).

---

## 1. Penilaian umum

Harness ClusterLab adalah yang terbaik yang pernah saya lihat untuk kerja coding-agent: ia menyerang tepat 4 masalah yang Anda sebut — halusinasi (aturan A1–A6), salah arah (sumber kebenaran ganda + decision brief), melebar (card cakupan eksklusif B1–B4), dan burn-out konteks (STATE.md sebagai memori jangka panjang + trigger sesi S1–S6). Buktinya nyata di ledger: klaim klaim berbentuk "pytest 502 passed, commit hash, QA round" — bukan "sudah selesai".

**Yang paling berharga (adopsi penuh):**

| # | Mekanisme ClusterLab | Kenapa kritis untuk repo ini |
|---|---|---|
| 1 | `STATE.md` sebagai memori jangka panjang; konteks sesi dianggap buang | Sinkron dengan masalah Anda soal fresh session: semua keputusan/evidence hidup di file |
| 2 | Loop card tetap READ→PLAN→BUILD→VERIFY→EVIDENCE→HANDOFF + "verify-sebelum-claim" | Menutup celah "agent menyatakan selesai tanpa bukti" |
| 3 | A1 "API di-fit, bukan di-ingat" | Sama persis dengan temuan Phase 0 (spec §14.7; saya sendiri hampir salah asumsi API TabularData — probe dulu baru percaya) |
| 4 | A4 larangan menyetel test + A5 larangan magic number | Standar anti-halusinasi paling sering dilanggar agent |
| 5 | B1 cakupan eksklusif + Backlog | Menampung temuan sampingan tanpa melebar |
| 6 | §7 Anti-self-review: verifikasi milestone di sesi/agent berbeda | Di lingkungan ini diimplementasikan via review di thread/agent terpisah |
| 7 | Register keputusan DEC-BRIEF (agent tak boleh menyetujui keputusan sendiri) | Sudah setengah jalan lewat `docs/plan/decision-log.md` kita |

**Yang perlu diadaptasi (bukan disalin mentah):**

| # | Hal | Adaptasi |
|---|---|---|
| 1 | STATE.md ClusterLab sangat verbose (entri ratusan kata) | Ledger kita: maks ±5 baris per item + link file evidence; detail hidup di laporan, bukan ledger |
| 2 | QA visual 4 round independen (r1/r2/addendum/r2b) | Mahal. Default: **2 round** (QA internal + 1 konfirmasi independen); round tambahan hanya jika ada mayor terbuka |
| 3 | Kontrak TS otomatis (Pydantic→TS parity) | Tidak relevan (native macOS). Padanannya: **kontrak domain = Codable schema + graph validation + golden fixture test**; perubahan schema project → bump schemaVersion + migration |
| 4 | verify.sh dengan 8 pemeriksaan | Padanan: `scripts/verify.sh` = `swift build` + `swift test` + (Phase 2+) benchmark smoke + (UI) build app; dibuat saat eksekusi P1 dimulai |
| 5 | Subagent gelombang paralel | Repo ini satu jalur utama; pipelining cukup di level desain (C7): design spike M(n+1) berjalan saat domain M(n) dieksekusi |

**Yang TIDAK diadopsi:** workflow GitHub Actions milik ClusterLab (repo ini belum punya CI; nanti bisa), dan ukuran card 1–2 jam agent (kita pakai card maks ±1 slice vertikal kecil — spec §14.5 sudah mewajibkan "smallest vertical slice").

## 2. Jawaban atas pertanyaan #1 — aturan eksekusi & kapan fresh session

Diadaptasi 1:1 dari ClusterLab §5 karena sudah terbukti di sana (lihat draft protokol §5). Ringkasnya:

**Mulai sesi baru jika (cukup SATU):** gate phase lulus + commit; pindah domain card; tanda konteks jenuh (repetitif/lupa keputusan); debug loop ≥3 gagal di akar masalah sama; perubahan **schema project/persistence** (selalu konteks bersih); perpindahan mode implementasi ↔ review.

**Tetap di sesi sama:** di tengah card (card tidak di-abandon demi hemat konteks); debug iterasi 1–2; verifikasi pasca-edit; card berurutan di domain sama.

**Protokol handoff wajib** sebelum menutup sesi: verify → commit → update STATE.md (Selesai&Terbukti / Sedang-di-Tengah / Keputusan-Tertunda / Backlog / Card berikutnya). **Protokol awal sesi baru:** baca STATE.md + TASKS.md + bagian spec yang relevan SAJA — bukan seluruh spek.

## 3. Jawaban atas pertanyaan #2 — fase desain UI/UX sebelum implementasi

Diadopsi model ClusterLab §4a (C1–C7), dipetakan ke milestone DPS:

| Milestone kode | Design deliverable | Gate |
|---|---|---|
| P1 (foundation, tanpa UI) | **Design Foundation**: `tokens.md` (warna semantik, tipografi SF, spacing, node-type color/icon, chart palette) + `shell.html` hi-fi (4 region workspace, spec §3.1) | FROZEN sebelum card UI pertama mana pun |
| P2 (engine + Explore) | **Design Spike Explore**: flow.md, wireframe low-fi (import dialog, preview, profile), prototype hi-fi golden path | FROZEN sebelum card `[UI]` Explore |
| P3 (canvas + transformasi) | **Design Spike Workspace**: canvas, node cards, inspector, before/after, join diagnostics | FROZEN sebelum card `[UI]` Workspace |
| P4 (reliability/UX pass) | QA visual + aksesibilitas (bukan spike baru) | Gate visual P4 |

Aturan kunci yang diadopsi: **sumber kebenaran ganda** (spec = perilaku/kontrak; `docs/design/` = visual/layout/alur; konflik → decision brief, bukan improvisasi); **C1** card UI tak boleh dibuka sebelum spike milestone itu FROZEN; **C4** prototype pakai data dummy realistis (dari fixture Phase 0, bukan lorem-ipsum); **C6** gate visual QA dengan screenshot vs prototype + keyboard-only walkthrough; **C7** pipelining desain tidak memblokir domain.

**Sinkronisasi plan kode ↔ UI/UX:** satu board `TASKS.md` dua jalur (B = backend/domain, D = design) per milestone, dengan dependensi eksplisit card D → card [UI] via status FROZEN. Desain tidak pernah "menabrak" implementasi karena keduanya merujuk file yang sama dan di-update di loop yang sama.

## 4. Gap yang harus ditutup di repo ini sebelum eksekusi

1. **Repo belum git** (clusterLab punya .git + commit hash sebagai evidence). → `git init` + commit baseline harus jadi card pertama eksekusi.
2. Belum ada `scripts/verify.sh` → dibuat di card pertama P1 (build + test; berkembang tiap phase).
3. Belum ada `docs/implementation/STATE.md` + `TASKS.md` → skeleton dibuat (sudah, lihat deliverable).

## 5. Draft deliverable

- `docs/EXECUTION_PROTOCOL.md` — protokol normatif DPS (adaptasi).
- `docs/design/README.md` — proses desain + peta spike per milestone.
- `docs/implementation/STATE.md` + `TASKS.md` — skeleton ledger & board P1.
- `docs/plan/decision-log.md` — diupdate (adopsi protokol menunggu konfirmasi).
