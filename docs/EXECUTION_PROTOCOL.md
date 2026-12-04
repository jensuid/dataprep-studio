# DataPrep Studio — Protokol Eksekusi Implementasi

> **Status:** **RATIFIED — owner 2026-12-04** (DEC-BRIEF-23). Dokumen ini MENGATUR semua sesi coding agent yang bekerja pada repo ini. Lapisan additif AIF (verifier adversarial untuk card high-risk, audit spec vs DoD A1, disiplin SPEC-CHANGE/traceability untuk slice baru) berlaku di atas protokol ini — tidak menggantikan loop, verify.sh, atau konvensi Task Card.
> **Acuan teknis:** `docs/plan/01-implementation-plan.md` + `DataPrep_Studio_Improved_Software_Specification_v2.md` (selanjutnya "Spek").
> **Prinsip emas:** `docs/implementation/STATE.md` adalah memori jangka panjang; konteks sesi adalah memori jangka pendek yang selalu dianggap buang. Semua yang penting hidup di file, tidak pernah hanya di percakapan.
> **Asal:** adaptasi dari protokol teruji ClusterLab (lihat `docs/plan/02-harness-evaluation.md`).

---

## 1. Unit Kerja: Task Card

Satuan eksekusi = **1 Task Card** (board: `docs/implementation/TASKS.md`):

- Ukuran: satu slice vertikal kecil (spec §14.5); diperkirakan > 1–2 jam kerja agent → pecah.
- Setiap card memuat: ID, acuan Spek (§/REQ), **cakupan eksklusif**, daftar **di-luar-cakupan**, kriteria selesai.

## 2. Loop Eksekusi per Card (fixed — tidak boleh dilewati)

```
1. READ     → baca bagian Spek yang relevan (kutip §/REQ) + STATE.md
2. PLAN     → rencana 5–10 baris di jawaban, SEBELUM menyentuh kode
3. BUILD    → kontrak/domain dulu → adapter → UI (sesuai urutan fase)
4. VERIFY   → jalur resmi TUNGGAL: bash scripts/verify.sh
5. EVIDENCE → catat hasil (test lulus/gagal, keputusan) ke STATE.md
6. HANDOFF  → commit (pesan menyebut P*/TASK-*) → card berikutnya atau tutup sesi
```

**Aturan verify-sebelum-claim:** agent TIDAK BOLEH menyatakan selesai tanpa output `scripts/verify.sh` yang nyata di konteks sesi.

## 3. Aturan Anti-Halusinasi (mengikat)

| # | Aturan | Implementasi |
|---|---|---|
| A1 | **API di-fit, bukan di-ingat** | Sebelum memakai API framework (TabularData, SwiftUI, AppKit), cek dari SDK terpasang: swiftinterface dump, compile-probe, atau `swift test`. Pelajaran Phase 0: `JoinKind.right` ada di enum tapi TRAP saat runtime. |
| A2 | **Sumber kebenaran tunggal** | Jika kode vs Spek bertentangan → berhenti, tulis DEC-BRIEF di STATE.md (§8), JANGAN pilih diam-diam. |
| A3 | **Test sebagai oracle perilaku** | Oracle: fixture deterministik `spikes/fixtures` + reference count dari spike Phase 0 + unit test spec §12. Bukan intuisi. |
| A4 | **Larangan menyetel test** | Mengubah/menguatkan assertion agar hijau = pelanggaran, kecuali test terbukti salah terhadap Spek (wajib dijelaskan di STATE.md). |
| A5 | **Tidak ada magic number baru** | Konstanta (threshold, debounce, ukuran cache) merujuk Spek (§4/§5/§9) atau baseline terukur `docs/phase-0/`. Belum ada → DEC-BRIEF, bukan angka karangan. |
| A6 | **Dependency baru = ADR** | Tidak ada dependency SPM/framework tanpa justifikasi + entri `docs/plan/decision-log.md` + persetujuan owner. |

## 4. Aturan Anti-Mebar (Scope Control)

| # | Aturan |
|---|---|
| B1 | Cakupan card **eksklusif**. Temuan di luar cakupan (bug lain, UI jelek, ide refactor) → `Backlog` di STATE.md, jangan dikerjakan. |
| B2 | Urutan dikunci: P1 → P2 → P3 → P4 (→ P5). Tidak melompat "karena kebetulan mudah". |
| B3 | Refactor hanya saat suite hijau, dan setelah refactor suite harus tetap hijau **tanpa perubahan assertion**. |
| B4 | Jangan pernah meninggalkan tree setengah-jalan di akhir sesi (protokol handoff §5.3). |

### 4a. Aturan Desain UX/UI (mengikat untuk semua card `[UI]`)

**Sumber kebenaran ganda (eksplisit):**
- **Spek** = kebenaran *perilaku, kontrak & kriteria*.
- **`docs/design/`** = kebenaran *visual, tata letak & alur* (tokens, wireframe, prototype).
- Konflik di antara keduanya → DEC-BRIEF (§8), BUKAN improvisasi senyap.

| # | Aturan |
|---|---|
| C1 | Card `[UI]` milestone P(n) **TIDAK BOLEH dibuka** sebelum Design Spike milestone itu berstatus `FROZEN` di `docs/design/` (wireframe + prototype golden-path + catatan review). |
| C2 | Implementasi UI mengikuti prototype (layout, hierarki, tokens, copy pattern). Deviasi hanya karena masalah teknis nyata → dicatat di card, tidak diimprovisasi. |
| C3 | Design spike hanya untuk **layar milestone aktif** (anti big-design-up-front). Prototype hi-fi = **golden path saja**. |
| C4 | Prototype memakai **data dummy realistis** (dari fixture Phase 0), bukan lorem-ipsum. |
| C5 | Design Foundation (tokens, tipografi, spacing, node color mapping, shell layout) adalah **kontrak visual** — berubah hanya lewat review eksplisit. |
| C6 | Gate milestone wajib **Visual QA pass**: screenshot semua layar vs prototype + long-session + aksesibilitas (keyboard-only walkthrough). Temuan → backlog/fix sebelum gate lulus. Default 2 round (QA internal + 1 konfirmasi independen); round tambahan hanya jika mayor terbuka. |
| C7 | Pipelining: Design Spike P(n+1) dieksekusi saat domain P(n) berjalan — desain tidak memblokir domain, domain tidak memblokir desain. |

## 5. Manajemen Sesi — Kapan Baru vs Tetap

### 5.1 MULAI SESSI BARU ketika trigger berikut (cukup SATU → wajib):

| # | Trigger | Alasan |
|---|---|---|
| S1 | Selesai 1 slice/phase utuh + gate hijau + commit | Konteks lama tidak dibutuhkan lagi |
| S2 | Mulai card dari **domain berbeda** yang sudah selesai total (mis. Persistence → Execution Engine) | Preload domain baru lebih murah daripada memikul domain lama |
| S3 | Indikator konteks jenuh: jawaban repetitif, lupa keputusan yang barusan dibuat, tool-output besar menumpuk | Kualitas reasoning turun sebelum konteks benar-benar penuh |
| S4 | Loop debug gagal ≥ 3 iterasi pada akar masalah yang sama | Reset konteks lebih murah; bawa ringkasan hipotesis ke handover |
| S5 | Sesi yang mengubah **schema project / persistence / Operation enum** harus mulai dengan konteks bersih | Kesalahan migrasi/kontrak paling mahal |
| S6 | Pergantian mode besar: implementasi ↔ review/QA/desain-review | Mode berpikir berbeda, jangan dicampur |

### 5.2 TETAP DI SESSI SAMA selama:

| # | Kondisi |
|---|---|
| K1 | Di tengah card — card TIDAK di-abandon demi hemat konteks (selesaikan, atau tandai eksplisit di STATE.md) |
| K2 | Iterasi debug ke-1 dan ke-2 pada card yang sama |
| K3 | Verifikasi pasca-edit + perbaikan kecil dalam DoD card yang sama |
| K4 | Card berurutan di domain/file yang sama persis — pindah sesi justru boros |

### 5.3 Protokol Akhir Sesi (HANDOFF — wajib sebelum menutup)

```
1. bash scripts/verify.sh    → hijau, atau catat kegagalan jujur di STATE.md
2. Commit semua perubahan    → pesan menyebut P* / TASK-*
3. Update implementation/STATE.md:
   - "Selesai & Terverifikasi" → item + bukti ringkas (maks 5 baris per item)
   - "Sedang di Tengah"        → apa, di file apa, hipotesis terbuka
   - "Keputusan Tertunda"      → DEC-BRIEF menunggu owner
   - "Backlog"                 → temuan di luar cakupan
   - "Card Berikutnya"         → SATU card spesifik
```

### 5.4 Protokol Awal Sesi Baru (wajib)

```
1. Baca implementation/STATE.md + implementation/TASKS.md saja — BUKAN seluruh Spek
2. Baca bagian Spek yang relevan dengan card berikutnya
3. Tulis ulang card dalam 3–5 baris untuk konfirmasi arah → baru eksekusi
```

## 6. Definition of Done (per card)

- [ ] Perilaku sesuai kriteria card + acuan Spek.
- [ ] `scripts/verify.sh` hijau (build + test; berkembang per fase).
- [ ] State layar terdampak: empty/loading/warning/error (jika UI).
- [ ] Kontrak: schema project berubah → schemaVersion bump + migration teruji.
- [ ] BUKTI tercatat di STATE.md (maks 5 baris/item); commit menyebut acuan card.
- [ ] Keamanan data: source file tidak pernah dimodifikasi (jika terdampak I/O).

## 7. Anti-Halusinasi Review (anti self-review)

Model yang mengecek kode buatannya sendiri cenderung menyatakan "sudah benar". Oleh karena itu:
- Verifikasi akhir **fase/milestone** (gate P1, P2, …) dilakukan di **sesi/agent berbeda** dari yang menulis, dengan tugas review eksplisit terhadap kriteria Spek.
- Reviewer tidak boleh mengubah kode; temuan masuk STATE.md (backlog/keputusan).
- Berlaku juga untuk **review UX & Visual**: dieksekusi di sesi berbeda dari pembuat prototype/implementasi (trigger S6).

## 8. Register Keputusan (DEC-BRIEF)

Keputusan yang tidak ada di Spek / decision-log wajib masuk `Keputusan Tertunda` di STATE.md:

```
DEC-BRIEF-<n>: <pertanyaan>
  Konteks: <apa yang memicu>
  Opsi: A/B/C + implikasi
  Acuan Spek: <bagian>
  Status: MENUNGGU OWNER
```

Agent TIDAK BOLEH menandai keputusan sendiri sebagai final. Keputusan yang sudah diratifikasi owner dipindahkan ke `docs/plan/decision-log.md`.
