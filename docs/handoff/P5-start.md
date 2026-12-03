# Handoff — mulai P5 di sesi baru

> **Update 2026-12-03:** **TASK-P5-001 + TASK-P5-002 DONE** (aggregate + unpivot engine,
> schema v4, verify **407/407**) — bukti `docs/phase-5/p5-001-aggregate.md` dan
> `p5-002-unpivot.md`; status di `STATE.md`. **P5-DESIGN** artefak `docs/design/p5/`
> siap review independen + owner sign-off (**BELUM FROZEN**). Berikutnya: review desain,
> lalu P5-003 (learning domain) / P5-004-005 setelah FROZEN.

> **Tanggal:** 2026-12-03 · **Baseline:** branch `main`, commit `a385a0d` (P5 breakdown) di atas
> `31e1c20` (tag **`p4-gate`**). Working tree bersih.
> **Status P4:** **CLOSED** — `verify.sh` **356/356**, a11y native **82 AX node / 22 identified PASS**,
> packaging `dist/DataPrep Studio.app` PASS (ad-hoc, minos 13.0, self-check + GUI smoke).
> **P5:** sudah dipecah di `docs/implementation/TASKS.md`; **belum ada implementasi**.

## 1. Baca dulu (protokol §5.4)

1. `docs/implementation/STATE.md` — status, backlog, DEC-BRIEF.
2. `docs/implementation/TASKS.md` — card P5.
3. Spek: §2.1 (Release 1.x), §4.7 (Aggregate/Pivot), §7.3 (Learner Mode), §8 (persistence),
   §13 Phase 5.
4. Desain: `docs/design/README.md`, `docs/design/FROZEN.md` (C1/C5).

**Jangan** membuka card `[UI]` P5-004/P5-005 sebelum `TASK-P5-DESIGN` **FROZEN**.

## 2. Rekomendasi scope sesi baru

Pilih **satu mode**, jangan campur implementasi dan desain (S6):

### Opsi A — implementasi engine (disarankan untuk sesi coding)
1. **TASK-P5-001 — Aggregate engine** (B): Group By + count/count distinct/sum/avg/min/max,
   null semantics eksplisit, output naming/tipe, determinisme, cache, schema **v3** + migrasi.
2. Lanjut **TASK-P5-002 — Unpivot engine** (B) pada sesi/card berikutnya.
3. Jangan sentuh UI/design; engine harus lulus test dulu.

### Opsi B — desain
**TASK-P5-DESIGN** (D): concept card/hint, aggregate & unpivot inspector, wireframe, prototype,
review independen, owner FROZEN. Tidak menulis fitur.

### Opsi C — learning domain (setelah engine/desain mulai)
**TASK-P5-003** (B): content model + quality hint; tidak auto-apply.

## 3. Kontrak yang tidak boleh dilanggar

- **Tidak ada DataFrame** di Domain/UI/persistent state; hasil tetap `ResultHandle` + metadata.
- **Schema:** menambah case `Operation` (aggregate/unpivot) = perubahan format → **bump
  `ProjectSchema.current` ke 3** + migrasi v2→v3 dengan backup (infrastruktur P4 sudah ada di
  `ProjectStore`).
- **Aggregate null semantics harus eksplisit** (contoh): `count(*)` vs `count(col)`; `sum` tanpa
  nilai non-null; `avg` tanpa nilai; `min/max` null; `count distinct` mengabaikan null. Tulis di
  card/tes, jangan diam-diam mengikuti intuisi.
- **Nama/tipe output** deterministik dan unik (`count`, `sum_total`, suffix saat tabrakan).
- **Unpivot:** kolom→baris `name`/`value`; tipe bentrok aman (string + warning, bukan lossy diam);
  provenance tetap; urutan deterministik. **Pivot ditunda** sampai Unpivot tervalidasi.
- **Source safety/export** tetap: source tidak pernah ditimpa; `SourcePathSafety` dipakai.
- **Test oracle** = fixture deterministik + hasil hitung tangan, bukan intuisi (A3/A4).
- **Verify resmi:** `bash scripts/verify.sh` (bukan `swift test` saja) sebelum klaim selesai.

## 4. Keputusan yang sudah final / belum

- **DEC-BRIEF-21 (FINAL, Opsi A):** autosave 2 s, undo 100, recovery Application Support.
- **DEC-BRIEF-22 (MENUNGGU OWNER):** scope JSON (array-of-objects vs JSON Lines, nested policy,
  export). **Jangan implementasi P5-008** sebelum owner memutuskan.
- P5-007 right/full join dan P5-008 JSON adalah Release 1.x; bukan blocker P5-001/002/design.
- Pivot, expression language, plugin/AI adalah non-goal.

## 5. Lingkungan (gotcha)

- DSH file sandbox **menolak `.atomic` write di bawah `docs/`**; runner evidence memakai plain
  `Data.write`/`String.write` (lihat `WorkspaceP4SnapshotRunner`, `WorkspaceAccessibilityAudit`).
  Production `ProjectStore` tetap atomik dan diuji di `/tmp`.
- `swift build` kadang memberi warning `master.priors ... permission` (non-fatal); build release
  WMO bisa lambat (host juga sibuk).
- Test cepat: `swift test --disable-sandbox --filter <Suite>`; penuh ~2 menit.
- Snapshot/audit:
  - `swift run --disable-sandbox DataPrepApp --workspace-snapshots`
  - `swift run --disable-sandbox DataPrepApp --p4-snapshots`
  - `swift run --disable-sandbox DataPrepApp --a11y-audit`
- Packaging: `bash scripts/build-app.sh` → `dist/DataPrep Studio.app` (ignored by git).

## 6. Prompt awal untuk sesi baru

> Lanjutkan P5 DataPrep Studio dari baseline `a385a0d` (tag `p4-gate`). Baca
> `docs/handoff/P5-start.md`, `docs/implementation/STATE.md`, `docs/implementation/TASKS.md`.
> Mulai **TASK-P5-001 Aggregate engine** (mode coding; jangan buka UI). Ikuti protokol READ→PLAN→
> BUILD→VERIFY→EVIDENCE→HANDOFF. Bump schema v3 + migrasi backup. Selesaikan card, jalankan
> `bash scripts/verify.sh` hijau, update STATE/TASKS, commit, lalu berhenti (satu card).

## 7. Definition of Done P5-001 (ringkas)

- [ ] Operation aggregate + executor deterministik; semua agregasi & null semantics diuji.
- [ ] Output naming/tipe stabil; group kosong/kolom hilang punya diagnostic.
- [ ] Cache signature mencakup konfigurasi aggregate; cancel/stale bekerja.
- [ ] `ProjectSchema.current == 3`; v2→v3 migrasi + backup teruji; save/open round-trip.
- [ ] `bash scripts/verify.sh` hijau; STATE/TASKS diperbarui; commit menyebut `TASK-P5-001`.
