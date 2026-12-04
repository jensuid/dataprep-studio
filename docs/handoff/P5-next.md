# Handoff — sisa P5 (setelah P5-004/P5-005) · rencana sesi konkret

> **Update 2026-12-04 (P5-008):** **DONE** — JSON import/export engine +
> persistence per DEC-BRIEF-22: top-level array-of-objects, nested → compact
> JSON string + `json.nestedValue`, kind-based inference, malformed policy,
> native-type export with ISO dates, replayable `format`/`nestedValuePolicy`,
> **schema v6** + migrasi v5→v6 backup. **20 tes baru**; `verify.sh`
> **517/517**; bukti `docs/phase-5/p5-008-json.md`. S5 selesai; **tidak ada
> card IN-PROGRESS**. P5-008 UI belum ada (stream B; butuh addendum desain
> FROZEN). P5 tetap **CLOSED** (tag `p5-gate`; gate historis, P5-008 out of
> scope saat itu). Blok di bawah bersifat historis.

> **Update 2026-12-04 (setelah card `[UI]` P5-006/P5-007):** **DONE** — guided
> challenges + validators (`docs/phase-5/p5-006-guided-challenges.md`, 18 tes,
> 24 PNG) dan right/full join + schema **v5**
> (`docs/phase-5/p5-007-join-kinds.md`, 16 tes, 11 PNG). `verify.sh`
> **493/493** hijau. Sisa P5: **P5-008** menunggu DEC-BRIEF-22 (out of scope
> bila tidak diputuskan) lalu **P5-GATE** (review independen + tag `p5-gate`).
> Langkah S3/S4 di bawah bersifat historis; jangan ulangi.


> **Tanggal:** 2026-12-03 · **Baseline dokumen ini:** `b2adc72` (P5-004 DONE; P5-005 `abaff6f`).
> **Status:** `P5-001…P5-005` + `TASK-P5-DESIGN` (FROZEN 2026-12-03) selesai.
> `verify.sh` **459/459**. Schema **v4**. Tree bersih.
> **Belum dikerjakan:** P5-006 (guided challenges), P5-007 (right/full join), P5-008 (JSON,
> menunggu DEC-BRIEF-22), P5-GATE.
> **Aturan:** satu card = satu sesi = satu commit; jangan campur mode desain & coding (§S6);
> perubahan schema/`Operation` enum wajib sesi baru (§S5); UI baru hanya setelah design addendum
> FROZEN (C1/C2).

## 1. Baca dulu di setiap sesi

1. `docs/implementation/STATE.md` (status + card berikutnya).
2. `docs/implementation/TASKS.md` (card yang dikerjakan).
3. `docs/EXECUTION_PROTOCOL.md` §2 (loop READ→PLAN→BUILD→VERIFY→EVIDENCE→HANDOFF), §5 (sesi),
   §7 (review independen).
4. `docs/design/FROZEN.md` §P5 (kontrak FROZEN; Q1 = netral sementara).
5. Dokumen card terkait di `docs/phase-5/` + evidence `docs/phase-5/ui-evidence/`.

## 2. Urutan sesi (rekomendasi)

| Sesi | Mode | Card / tugas | Hasil | Prasyarat |
|---:|---|---|---|---|
| **S1** | Desain | **`TASK-P5-DESIGN-2` addendum FROZEN** — panel Guided Challenges (P5-006) + selector/copy Right/Full join (P5-007) | Artefak reviewable di `docs/design/p5/addendum/`; **belum FROZEN** | `docs/design/p5/` FROZEN |
| **S2** | Review desain | Review independen addendum (§7) + owner visual sign-off | Laporan review + entri FROZEN addendum | S1 selesai |
| **S3** | Coding | **`TASK-P5-006` Guided challenges + validators** | 3 challenge + validator output + panel + tes/evidence; `verify.sh` hijau | S2 FROZEN |
| **S4** | Coding | **`TASK-P5-007` Right/Full outer join** | Engine right/full + diagnostics + selector + **schema v5** + migrasi; tes/evidence | S2 (selector), sesi baru (S5) |
| **S5** | Coding (kondisional) | **`TASK-P5-008` JSON** | Kontrak JSON + import/export + tes | **DEC-BRIEF-22 diputuskan owner** |
| **S6** | Review gate | **`TASK-P5-GATE`** | Laporan gate independen + verdict + tag `p5-gate` | S3/S4 (+S5 bila masuk scope) |

**Paralelisasi opsional:** S1 (desain) boleh berjalan bersamaan dengan *engine-only* S4
(Domain/Execution/migrasi) karena desain tidak memblokir domain (C7); **UI selector S4 menunggu S2
FROZEN**. Jangan jalankan S3 dan S4 coding paralel (keduanya menyentuh `WorkspaceUI`/tests).

## 3. Prompt siap pakai

### S1 — Design addendum

> Mode **desain** (bukan coding). Repo `swift-data-prep`; baca `docs/handoff/P5-next.md`,
> `docs/design/FROZEN.md` §P5, `docs/design/p5/*`, `docs/implementation/TASKS.md` baris
> `TASK-P5-DESIGN-2`, dan Spek §4.5/§4.7/§7.3. Tugas: **addendum kecil** untuk (a) panel
> **Guided Challenges** P5-006 (3 tantangan: objective, dataset awal, expected outcome, output
> validator bukan klik, hints bertahap, reset; state empty/loading/running/success/fail/cancel;
> keyboard + AX; tidak memblokir mode normal) dan (b) **Right/Full join selector** P5-007
> (label/copy/diagnostics; inner/left tidak berubah). Artefak di `docs/design/p5/addendum/`
> (README, wireframes/prototype, state inventory, a11y, review checklist; token FROZEN dipakai
> ulang; Q1 tetap netral). Jangan mengubah `Sources/`, `Tests/`, `docs/design/tokens.md`,
> `docs/design/FROZEN.md`, atau artefak FROZEN lain. Jangan klaim FROZEN; commit hanya artefak
> addendum. Akhiri dengan ringkasan + open questions untuk reviewer/owner.

### S2 — Review addendum + owner FROZEN

> Mode **review desain independen** (§7). Baca `docs/handoff/P5-next.md`, addendum
> `docs/design/p5/addendum/`, `FROZEN.md` §P5, `docs/design/p5/review-checklist.md`, dan kontrak
> engine P5-001/002. Nilai dengan rubrik: token FROZEN, state coverage, a11y/keyboard, kontrak
> challenge validator, join selector copy, tidak ada overlay/fokus trap. Tulis
> `docs/design/p5/addendum/design-review-round1.md` (read-only; jangan edit artefak). Minta
> **owner visual sign-off**; hanya setelah owner menyetujui, catat entri FROZEN addendum di
> `docs/design/FROZEN.md` dan update STATE/TASKS. Jangan commit tanpa persetujuan owner.

### S3 — P5-006 Guided challenges

> Mode **coding**, satu card `TASK-P5-006`; sesi baru. Prasyarat: addendum FROZEN (S2), P5-003
> learning domain + P5-004 panel tersedia. Implementasi: 3 challenge kurasi (messy retail,
> customer/order left join, monthly expenses unpivot+aggregate) dengan dataset fixture Phase 0,
> objective/expected outcome, **validator output** (bukan klik), hints bertahap, reset; panel/entry
> point yang tidak memblokir mode normal; keyboard + AX; tidak mengubah `Operation`/graph kecuali
> lewat aksi user. Tes: validator benar/salah/reset, konten cocok semantik engine, panel/a11y,
> tidak ada auto-apply. Evidence `docs/phase-5/p5-006-*.md` + snapshot/AX; `bash scripts/verify.sh`
> hijau; update STATE/TASKS; commit menyebut `TASK-P5-006`. Jangan sentuh P5-007/008.

### S4 — P5-007 Right/Full join

> Mode **coding**, satu card `TASK-P5-007`; **sesi baru** karena mengubah `JoinKind` persisted →
> **schema v5** (S5). Implementasi: `JoinKind.right` + `.full` di Domain; executor semantics
> (unmatched kanan/kiri, NULL key tidak match, duplicate key, banyak-ke-banyak, collision naming
> tetap konsisten inner/left); diagnostics right/full; UI join-kind selector sesuai addendum
> FROZEN; **migrasi v4→v5 dengan backup sibling** dan tes package v4 (termasuk aggregate/unpivot)
> → v5; update ekspektasi `SchemaV4Tests` (A4 dicatat) dan tambah `SchemaV5Tests`. Tes duplicate/
> null/unmatched right/full + parity inner/left. Evidence + `verify.sh` hijau; commit menyebut
> `TASK-P5-007`. Source safety/export tidak berubah.

### S5 — P5-008 JSON (hanya setelah keputusan owner)

> **Jangan mulai** sebelum **DEC-BRIEF-22** diputuskan owner: array-of-objects vs JSON Lines,
> nested policy (flatten string vs reject), format export. Setelah diputuskan: kontrak JSON +
> replayable settings + schema inference + malformed policy + export parity; schema bump bila
> kosakata persisted berubah; tes round-trip/parity/malformed; evidence; `verify.sh`.
> Jika belum diputuskan, lewati sesi ini dan catat sebagai out-of-scope gate.

### S6 — P5-GATE

> Mode **review independen** (sesi/agent berbeda, read-only). Baca seluruh `docs/phase-5/`,
> `docs/design/FROZEN.md` §P5, card P5-001…007 (dan 008 bila masuk scope), jalankan
> `bash scripts/verify.sh`; verifikasi aggregate/unpivot correctness + null/nama/tipe, learning
> content/hint, challenge validator, UI/a11y/QA, migrasi schema v5, source safety; cek klaim card
> vs bukti. Tulis `docs/phase-5/gate-report-p5.md` + verdict. **Jangan ubah kode**; temuan masuk
> STATE. Bila PASS/PASS-WITH-CAVEATS dan owner meratifikasi, buat tag `p5-gate`.

## 4. Batas & keputusan yang masih terbuka

- **Q1 node colour/icon:** netral sementara (FROZEN §P5 P5-D3). Jangan pakai proposal slate/plum
  sebelum owner memutuskan; perubahan `tokens.md` butuh review owner (C5).
- **DEC-BRIEF-22 (JSON):** menunggu owner; P5-008 tidak boleh dimulai tanpa itu.
- **P5-006 UI:** panel challenge belum ada di FROZEN P5 → wajib addendum S1/S2 sebelum coding UI.
- **P5-007 UI:** selector right/full belum ada di FROZEN P5 → termasuk addendum S1/S2.
- **P5-GATE scope:** jika P5-008 belum diputuskan, nyatakan eksplisit “P5-008 out of scope” di
  laporan gate; jangan biarkan ambigu.
- **Bukti:** snapshot/AX harus file nyata; audio VoiceOver tetap non-goal headless.
- **Jangan** membuka P5-006 dan P5-007 coding paralel; jangan campur sesi desain dan coding.

## 5. Verifikasi yang berlaku sekarang

```bash
bash scripts/verify.sh                     # 459/459, hijau
swift run --disable-sandbox DataPrepApp --p5-snapshots
swift run --disable-sandbox DataPrepApp --p5-learning-snapshots
swift run --disable-sandbox DataPrepApp --a11y-audit \
  --output docs/phase-5/ui-evidence/a11y
```

## 6. Definition of Done gate P5 (ringkas)

- [ ] P5-006 validator output benar/salah/reset + konten sesuai semantik engine; panel tidak memblokir mode normal.
- [ ] P5-007 right/full correctness (duplicate/null/unmatched) + parity inner/left; schema v5 + migrasi backup.
- [ ] P5-008 hanya jika DEC-BRIEF-22 disetujui; jika tidak, out-of-scope eksplisit.
- [ ] `verify.sh` hijau; snapshot + AX evidence; tidak ada source overwrite.
- [ ] STATE/TASKS akurat; gate report independen; tag `p5-gate` setelah ratifikasi owner.
