# P5 Design Spike — Response to Review Round 1

> **Tanggal:** 2026-12-03 (Asia/Jakarta) · **Review acuan:** `design-review-round1.md`
> (verdict **FAIL**, 5 blocking / 8 major / 4 minor) · **Baseline review:** `0db84e5`.
> **Status:** **REVISI 1 — siap review round 2. BELUM FROZEN.** FROZEN tetap keputusan owner
> setelah review round 2; `[UI]` P5-004/P5-005 tetap tertutup (C1).
> **Keputusan owner 2026-12-03:** (a) tambah 15 crop state; (b) draft editable + Apply/Preview
> disabled selama run. Keduanya sudah diterapkan.

## Ringkasan

| Severity | Jumlah | Status |
|---|---:|---|
| Blocking | 5 | **Ditutup** (R-01…R-05) |
| Major | 8 | **Ditutup** (R-06…R-13) |
| Minor | 4 | **Ditutup** (R-14…R-17) |

Perubahan utama: `state-crops.html` (15 crop + traceability 44 state), `prototype.html` ditulis ulang
(state machine Preview/Apply/Run terpisah, Learner default off, ARIA/target ≥24, node 168×72),
tipografi dinormalisasi ke token, dan copy/angka diselaraskan dengan kontrak engine P5-001/P5-002.

## Temuan → perbaikan

| ID | Sev | Perbaikan | Bukti |
|---|---|---|---|
| R-01 | B | D12 jadi info auto-suffix; WF-12 satu error + satu info; field `name` tidak lagi error; contoh memakai `count` → `count_2` yang benar-benar ada di input | `review-checklist.md` D12; `wireframes.html` WF-12; `flow.md` B23/copy; `state-inventory.md` ST-27 |
| R-02 | B | 15 crop state ditambahkan untuk ST-02/06/10/11/13/19/21/22/25/30/31/33/37/41/44; tabel traceability ST-01…ST-44 | `state-crops.html`; `state-inventory.md` §8; klaim README diperbaiki |
| R-03 | B | Prototype: Preview vs Apply vs Run terpisah; Apply → stale (bukan "Run completed"); Learner default **off**; learner off menyembunyikan card + hint; Dismiss menghilangkan card dan Learn membuka lagi | `prototype.html` (`applyState`, `updateLearningUI`, handlers); test interaksi headless (lihat §Verifikasi) |
| R-04 | B | Tipografi hanya 11/12/13/16 (doc chrome 17/20 di luar app); token-mapping `mono 11` → 12; body 12 → 13; wireframes 9/10/10.5/11.5 dihapus | `prototype.html`/`wireframes.html` CSS; `token-mapping.md` |
| R-05 | B | `aggregate.unknownColumn` → `operation.columnNotFound`; daftar kode flow memakai kode engine | `wireframes.html` WF-06; `flow.md` §5.7 |
| R-06 | M | Klaim "P5-002 not built" dihapus; status final `3fa6c7e`, schema v4, 407/407 | `wireframes.html` note; `state-inventory.md` |
| R-07 | M | State index, tag frame, dan State ID flow diselaraskan ke tabel traceability; ST-27 duplikat dihapus | `wireframes.html` index/tags; `flow.md` B1–B28; `state-inventory.md` §8 |
| R-08 | M | WF-05 jadi satu skenario (channel×discount, 15×4, tanpa avg palsu); WF-08 disabled node = 7,992×12; prototype node Unpivot → 18×5 saat result, aggregate `ok` saat run sukses, output `—` saat preview, sidebar/outline 7,992; Diagnostics golden path kosong | `wireframes.html` WF-05/08; `prototype.html` `applyState`; `state-crops.html` |
| R-09 | M | Copy `nullGroupKeys` = baris (bukan grup); `nullMeasure` = NULL untuk **setiap** grup | `flow.md` §5.5/§5.7; `state-inventory.md` ST-08/09; `wireframes.html` WF-05 |
| R-10 | M | Target ≥24 (small button 24, remove 24, hint action 24 — diukur), tablist `aria-controls`/`aria-labelledby` + roving tabindex + Arrow/Home/End, Learn dinamis per node + `aria-expanded` toggle | `prototype.html` CSS/JS; `a11y-keyboard.md` |
| R-11 | M | Keputusan owner: draft editable, Apply/Preview disabled selama run; ditulis di ST-06/B6 + crop running | `state-inventory.md` ST-06; `flow.md` B6/B28; `state-crops.html` CROP-06/25 |
| R-12 | M | Semua node 168×72 (diukur), badge kanan-atas, proposal ditandai dashed outline + legend | `prototype.html`; pengukuran headless |
| R-13 | M | Sel NULL memakai `text-secondary` (bukan tertiary); flow/token/ST-33 diperbarui | `wireframes.html` CSS; `flow.md` §5.6; `state-inventory.md` ST-33; `token-mapping.md` |
| R-14 | m | Kontras dihitung ulang pada permukaan efektif: warning tint 5.64/7.64; secondary di muted 5.82/5.34 | `a11y-keyboard.md` §6 |
| R-15 | m | Footer prototype menyatakan data statis + tidak ada engine call | `prototype.html` footer |
| R-16 | m | D1–D19 konsisten; A1–A16 → rujukan §1–§8; skor B 3.75 / C 2.65; baseline spike vs review dipisah | `README.md`; `review-checklist.md`; `directions.md`; `wireframes.html` |
| R-17 | m | WF-09 menampilkan tepat 8 baris ("8 of 12 visible") | `wireframes.html` WF-09 |

## Verifikasi yang dijalankan

- **Interaksi prototype (headless Chrome, skrip klik):** default learner off + card/hint tersembunyi;
  learner on menampilkan card; Learn dinamis (`aria-controls=unCard`, label Unpivot) dan toggle;
  Preview → banner "Preview only", output `—`; Apply → banner "Applied — run to update", unpivot
  stale, tidak ada "Run completed"; Run → "Run completed", aggregate `ok`, unpivot/output 18×5;
  Aggregate Preview→Apply → Unpivot config stale; hint dismiss/reopen bekerja.
- **Pengukuran layout:** node 168×72 untuk keempat node; badge kanan-atas (top 9/right 9);
  small button 24 px, remove 24×24, hint Dismiss 24 px.
- **Struktur:** `prototype.html`, `wireframes.html`, `state-crops.html` lolos HTML parser; JS
  `node --check` lolos; render headless berhasil.
- State coverage: 44/44 state punya bukti (WF/CROP/PROTOTYPE) di `state-inventory.md` §8.

## Catatan / residual

- **FROZEN belum diklaim.** Review round 2 independen tetap diperlukan; owner visual sign-off
  menyusul. Q1 (warna/ikon node) masih **PENDING**; Q6/Q7 dipakai sebagai default domain.
- `CROP-09/14/23/24/32/40` tidak dibuat terpisah: ST-09 memakai CROP-41, ST-14/32 memakai WF-06,
  ST-23/24 memakai WF-10 + prototype, ST-40 memakai WF-13. Jika review round 2 menuntut crop
  khusus, crop dapat ditambah tanpa mengubah kontrak.
- Semua angka prototipe adalah data statis hasil hitung fixture, bukan engine run.

---

## Round 2 response (`design-review-round2.md`, verdict FAIL 2B/2M/2m)

| ID | Sev | Status | Perbaikan / bukti |
|---|---|---|---|
| R-03 | B | **Fixed** | Aggregate **Run** sekarang state run (banner "Run completed", node `ok` 9×5), bukan Preview; Aggregate Apply menandai Unpivot + Output `stale`; Unpivot Apply tidak menurunkan `18×5` dan menandai Output `stale`; Preview tetap `Preview only` + Output `—`. Diuji lewat skrip klik headless. |
| R-04 | B | **Fixed** | Semua `mono 11` → `mono 12` di `token-mapping.md`, `prototype-hooks.md`, dan CSS wireframe; counts node 12 px. Ukuran produk kini hanya {11,12,13,16}; doc chrome 20 px di luar app. |
| R-07 | M | **Fixed** | Tag WF-02/03/05/06/10/13 dikoreksi; crop **ST-14/17/18** ditambahkan (total 18 crop); ST-07/23/40 dibuktikan prototype; traceability 44 state tanpa klaim palsu. |
| R-08 | M | **Fixed** | `30 × 4` dihapus dari semua frame (0); WF-05 downstream `—` (belum run); WF-05 tag ST-18 dihapus; Apply mempertahankan `18×5` stale; sidebar/outline 7.992; Diagnostics kosong pada golden path. |
| R-14 | m | **Fixed** | `a11y-keyboard.md` §6: warning tint **5.64/7.64**, secondary di muted **5.82/5.34** (dihitung ulang WCAG). |
| R-17 | m | **Fixed** | WF-09 tepat **8 baris**, container `max-height:224px`, copy "8 of 12 visible". |
| R2-01 | m | **Fixed** | `canvasState` mempertahankan state kanvas terakhir saat Diagnostics dibuka (run `18×5` tidak reset ke draft). |
| R2-02 | m | **Fixed** | Chip `Hints (1)` dipindah ke header inspector, hanya tampil saat Learner ON + hint dismissed; reopen tidak lagi menyalakan Learner Mode. |

**Verifikasi round 2:** node 168×72 (2/2 diukur ulang), hit target small 24 px / remove 24×24,
HTML+JS lolos parser/`node --check`, 18 crop, WF-09 8 baris, tidak ada `30 × 4`/`mono 11`,
traceability 44 state. Status tetap **BELUM FROZEN** sampai review round 3 + owner sign-off.

---

## Round 3 response (`design-review-round3.md`, verdict FAIL 1B/2M/1m parsial + 3 minor baru)

| ID | Sev | Status | Perbaikan / bukti |
|---|---|---|---|
| R-04 | B | **Fixed** | Sisa `type/mono` 11 di `token-mapping.md` (chip Hints/Group by/Selection count) → 12; `.tbl` 11 → 12 sehingga `td.num`/`td.null` mewarisi 12. Tidak ada mono 11 di artefak. |
| R-07 | M | **Fixed** | ST-34 → WF-02 (satu-satunya frame dengan card collapsed), ST-01 → WF-01; ST-04/05 → PROTOTYPE; WF-08 hanya ST-16. Index/traceability diselaraskan. |
| R-08 | M | **Fixed** | WF-01 semua counts `—` (belum run); WF-07 semua node `0 × 5`; WF-06 downstream `stale` + `—` (bukan idle 18×5). |
| R-17 | m | **Fixed** | WF-09 container `max-height:246px` (8 baris utuh; diukur `clientHeight = scrollHeight`), copy 8 of 12 akurat. |
| R3-01 | m | **Fixed** | Esc mengembalikan fokus ke `Learn` setelah menutup card. |
| R3-02 | m | **Fixed** | Chip `Hints (1)` hanya tampil untuk node Unpivot (satu-satunya node dengan hint), sesuai Learner ON + dismissed. |
| R3-03 | m | **Fixed** | Metadata README/state-inventory/review-checklist diperbarui ke revisi 3/review 4. |

Status tetap **BELUM FROZEN** sampai review round 4 + owner sign-off.

---

## Round 4 (`design-review-round4.md`, verdict PASS-WITH-CAVEATS)

| ID | Sev | Status | Perbaikan |
|---|---|---|---|
| R4-01 | m | **Fixed** | Proof WF-01 tidak lagi mengklaim card collapsed; catatan traceability: ST-01→WF-01, ST-34→WF-02. |
| R4-02 | m | **Fixed** | Tabel artefak README: `review-checklist` Revisi 4, response "Siap owner sign-off", laporan round 3/4 diperbarui. |
| R4-03 | m | **Fixed** | Batas list unpivot diselaraskan: container 250 px (konten 246 px), bukan 224 px, di token-mapping + a11y-keyboard. |

**Verdict round 4: PASS-WITH-CAVEATS** — 0 blocking/major; 3 minor dokumentasi ditutup.
**FROZEN tetap menunggu owner visual sign-off + Q1.** Tidak ada klaim FROZEN oleh agent.
