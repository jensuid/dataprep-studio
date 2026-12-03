# P5 — Review Checklist, Decisions & Owner Sign-off

> **Card:** TASK-P5-DESIGN · **Status: FROZEN — owner visual sign-off 2026-12-03.** Review r4 PASS-WITH-CAVEATS; Q1 warna/ikon
> netral sementara (proposal pending). Entri `docs/design/FROZEN.md` §P5. Tidak ada entri FROZEN yang dibuat; `docs/design/FROZEN.md` tidak
> disentuh. Card `[UI]` TASK-P5-004/P5-005 tetap tertutup (C1).
> Reviewer: gunakan §7 sebagai rubrik; tulis temuan di file review terpisah, jangan mengedit
> artefak ini.

---

## 1. Keputusan desain (D1–D19)

| # | Keputusan | Alasan / acuan |
|---|---|---|
| D1 | Learning layer = **Arah A inline coach**: concept card in-flow di Config, hint inline di slot header; bukan tab/sidebar/overlay | `directions.md` skor 4.30; kedekatan dengan kontrol; tidak menutupi CTA |
| D2 | Concept card **collapsed default**, tidak auto-expand saat node dipilih | mencegah reflow tak terduga (Q8) |
| D3 | Card = 5 bagian §7.3 (what/why/before-after/caution/Learn more), English, what+why ≤ 90 kata | §7.3; konsisten copy deck |
| D4 | **Learner Mode default OFF** untuk instalasi baru; toggle toolbar `aria-pressed`; tombol **Learn** header selalu ada | expert tidak terganggu; reopen path permanen (Q6) |
| D5 | Hint = **satu per node**, dismissible, tanpa timer, reopen via `Hints (n)`; warning tetap di badge + Diagnostics | §3.8; anti-kebisingan |
| D6 | Hint memuat **evidence basis** exact/sampled/heuristic | §7.2 |
| D7 | Aggregate inspector: Group by → Measures → Output columns → Null semantics → validation → last run → footer | §3.4 + kontrak P5-001 |
| D8 | Unpivot inspector: Columns to rows → Kept columns → Name/Value → Value type → output count → footer | §4.7 + TASK-P5-002 |
| D9 | Null semantics memakai kalimat kontrak engine **apa adanya** (count(*), count(column), distinct, sum/avg/min/max, NULL group) | P5-001 §2; mencegah tafsir ganda |
| D10 | Nama output deterministik: `count`, `<prefix>_<column>`, suffix `_2`… saat tabrakan; ditampilkan sebelum Apply | P5-001 §2 |
| D11 | Unpivot tipe bentrok = warning + **seluruh value column → string** + daftar tipe; Apply **enabled** (safe fallback) | tidak ada cast lossy diam-diam; Q4 |
| D12 | Name/Value default `name`/`value`; bentrok dengan nama input = **info auto-suffix `_2`** (Apply enabled). Hanya nama kosong/identik = error | sesuai `UnpivotPlan` P5-002; mencegah output ambigu |
| D13 | Daftar kolom panjang: search + Select all/Clear + list scroll maks. 8 baris + ringkasan `n of m selected` | 12+ kolom; inspector 320 px |
| D14 | Alur staged FROZEN dipertahankan: **Preview changes** (tidak commit) → **Apply** (stale) → **Run**; Revert | Workspace D8/C2 |
| D15 | Before/after = ringkasan agregat + sample + label lineage; tidak ada klaim cell diff | §3.6; Workspace D14 |
| D16 | Disabled = **bypass** (output = input), stale mempertahankan hasil lama | Workspace W8/W19; tidak ada kontrak baru |
| D17 | Copy English; istilah engine dipertahankan (`NULL`, `stale`, `bypass`, `exact scan`, `sampled`) | Explore D12/Workspace D15 |
| D18 | **Tidak ada token FROZEN baru.** Warna/ikon aggregate & unpivot = **PROPOSAL PENDING FROZEN** (Q1); prototipe memakai `--proposal-*` | C5; mapping 11 NodeKind terkunci |
| D19 | Non-goal: Pivot, guided challenge UI, expression language, AI hints, auto-apply, modal lesson | Spek §4.7/§7.3; TASK-P5-DESIGN |

---

## 2. Copy (kunci)

Copy deck lengkap di `flow.md` §5. String yang **tidak boleh diparafrase** di `[UI]`:

- `count(*) counts every row in the group, including rows where the measure column is NULL.`
- `count(column) counts rows where the column is not NULL. An empty string "" counts.`
- `count distinct ignores NULL; "" is a value.`
- `sum, average, min and max ignore NULL. A group with no non-NULL values returns NULL, not 0.`
- `NULL is its own group key: (East, NULL) is not (NULL, paid).`
- `sum_total already exists → saved as sum_total_2`
- `Mixed types: integer + decimal. The value column will be stored as string so no value is lost.`
- `NULL stays NULL. An empty string "" stays an empty string.`
- `Aggregate summary. Cell-level diff needs stable row lineage (not in this build).`
- `Preview only · nothing has run.` · `Applied — run to update.` · `Stale — showing the last completed result.`
- `This result is stale. Run to update it.`

---

## 3. Prioritas state (untuk `[UI]`)

| Prioritas | State | Alasan |
|---|---|---|
| P0 | ST-01, 03, 04, 05, 06, 07, 12, 20, 22, 23, 24, 25, 34, 35, 38, 42, 44 | Golden path + error inti + keyboard |
| P1 | ST-02, 08, 09, 10, 11, 13, 14, 16, 21, 26, 27, 28, 29, 31, 32, 36, 37, 39, 40, 43 | Kejujuran hasil, a11y, tema |
| P2 | ST-15, 17, 18, 19, 30, 33, 41 | Edge/polish (tetap diimplementasi; bukti boleh selektif) |

---

## 4. Aksesibilitas

Rencana lengkap di `a11y-keyboard.md` §1–§8. Ringkas: setiap aksi punya keyboard path; target
≥24×24; hint/card bukan modal dan tidak menangkap fokus; announcement preview/run sekali; kontras
AA untuk teks dan ≥3:1 untuk ikon/bar proposal; dismiss/reopen dapat diakses keyboard.

---

## 5. Needs-contract / open questions (blokir FROZEN?)

| # | Isu | Usulan spike | Status |
|---|---|---|---|
| Q1 | Warna + ikon node `aggregate`/`unpivot` | Slate/plum + `sum`/`rectangle.split.3x1` (proposal §6 token-mapping) | **Butuh owner sebelum `[UI]`** |
| Q2 | Panjang copy null semantics | Pakai kalimat engine apa adanya di disclosure | Butuh ratifikasi copy |
| Q3 | Suffix nama output saat tabrakan | `_2`, `_3` mengikuti P5-001 | Konfirmasi |
| Q4 | Tipe bentrok Unpivot | Seluruh `value` → string + warning `unpivot.mixedTypes`; Apply enabled | Engine P5-002 implemented; **owner ratify copy** |
| Q5 | Kolom provenance `_source` Unpivot | Tidak ditampilkan; `name` adalah provenance kolom dan engine tidak menambah `_source` | **Owner confirm** (engine P5-002 final) |
| Q6 | Learner Mode default | OFF | Konfirmasi owner |
| Q7 | Persistensi dismiss | Session (bukan project) | Konfirmasi |
| Q8 | Card auto-expand | Tidak; collapsed default | Konfirmasi |
| Q9 | Casing label (`Group by`, dll.) | Sentence case | Konfirmasi |
| Q10 | Stale hint dihitung quality hint? | Ya, satu hint stale; detail di Preview | Konfirmasi |
| Q11 | Kode diagnostic unpivot | `unpivot.mixedTypes` (final P5-002) | **Owner ratify copy** |
| Q12 | Preview row limit untuk aggregate/unpivot | Bounded 100 seperti Workspace | Konfirmasi |

**Kesimpulan:** tidak ada blocker **desain** yang belum diputuskan; Q1 adalah keputusan visual yang
wajib sebelum `[UI]` P5-005, sedangkan Q4/Q5/Q11 sudah diimplementasikan engine P5-002 dan tinggal
diratifikasi owner. FROZEN tidak boleh diklaim sebelum Q1 disetujui dan ratifikasi Q4 dicatat.

> **Catatan integrasi root (2026-12-03):** artefak dilengkapi setelah agent desain berhenti;
> `5 → 4` dikoreksi menjadi `5 → 5` di wireframes/flow/state-inventory/prototype karena engine
> mempertahankan seluruh kolom identifier (`count`). Q4/Q5/Q11 diselaraskan dengan kontrak P5-002.

---

## 6. Bukti yang harus dihasilkan `[UI]` P5-004/P5-005

1. Screenshot 1280×820 + 1100×700, light+dark: Aggregate configure, Aggregate preview/warning,
   Unpivot configure, Unpivot type conflict, concept card expanded, hint dismissed/reopened.
2. Keyboard-only walkthrough (tanpa mouse) untuk seluruh golden path + dismiss/reopen.
3. AX audit: label baris list/measure/kolom, announcement preview/run, fokus tidak trap.
4. Kontras terukur: hint/card/type-conflict, light+dark; proposal node color non-teks.
5. Test UI/model: group by add/remove/reorder, measure add/remove, preview-not-commit,
   apply-not-run, type conflict fallback, name collision, disabled/stale.
6. `bash scripts/verify.sh` hijau; tidak ada perubahan `Sources` di luar card `[UI]` terkait.
7. Screenshot vs prototipe (C6 Visual QA): layout, hierarki, copy pattern.

---

## 7. Rubrik reviewer independen

> Reviewer **tidak boleh** menjadi pembuat artefak (README proses desain §Prinsip 4). Nilai setiap
> kategori **PASS / PASS-WITH-CAVEATS / FAIL** + bukti (file + frame/section). Tulis di
> `design-review-round1.md`; jangan mengedit artefak.

### 7.1 Blocking (FAIL bila salah satu)

| ID | Cek | Cara membuktikan |
|---|---|---|
| R-B1 | Tidak ada token/warna/ukuran baru yang dipakai sebagai FROZEN; proposal ditandai jelas | Bandingkan `token-mapping.md` §1–§8 dengan `tokens.md`; cari hex di luar token |
| R-B2 | Concept card/hint **tidak menutupi** kontrol inti dan bukan modal/focus trap | Buka `wireframes.html` WF-03/WF-13 + `prototype.html`; cek posisi, `aria-modal` tidak ada |
| R-B3 | Hint tidak hilang karena waktu dan dapat dibuka ulang | Cek ST-38/39 + flow §4.2 + JS prototype |
| R-B4 | Null semantics & output naming sesuai kontrak P5-001 | Bandingkan copy `flow.md` §5.2/§5.4 dengan `docs/phase-5/p5-001-aggregate.md` §2 |
| R-B5 | Tipe bentrok Unpivot tidak lossy diam-diam; fallback eksplisit | WF-11 + `prototype.html` layar 3; copy D11 |
| R-B6 | Setiap state di inventory punya trigger nyata + frame/crop | Cocokkan ST-01…ST-44 dengan wireframes; tidak ada state dekoratif |
| R-B7 | Semua aksi P0 punya keyboard path + label | `a11y-keyboard.md` §2–§4; tab melalui prototipe |
| R-B8 | Tidak ada klaim FROZEN / tidak ada perubahan `tokens.md`/`FROZEN.md` | `git status` hanya `docs/design/p5/`; header status |
| R-B9 | Angka prototipe berasal dari fixture Phase 0 dan konsisten | Hitung ulang 7.992 → 9 grup; cek tabel flow §2 |

### 7.2 Non-blocking (caveat)

| ID | Cek |
|---|---|
| R-N1 | Copy English konsisten (sentence case, istilah engine dipertahankan) |
| R-N2 | Layout 1100×700: footer terlihat, toolbar utuh, tidak ada clipping |
| R-N3 | Daftar 12 kolom dapat discan; search/Select all/Clear jelas |
| R-N4 | Dark theme: hint/card/tipe bentrok tetap terbaca; proposal color pair masuk akal |
| R-N5 | Concept card ≤ 90 kata (what+why) dan caution menyebut NULL/tipe |
| R-N6 | Preview/Apply/Run tidak saling menggantikan; stale mempertahankan hasil |
| R-N7 | Disabled/bypass dan empty input dijelaskan tanpa jargon berlebih |
| R-N8 | Learn more sheet tidak menambah tab; Esc mengembalikan fokus |
| R-N9 | Halaman HTML self-contained (tanpa CDN/font eksternal) dan dapat dibuka offline |
| R-N10 | Tidak ada screenshot PNG yang diklaim (sesuai scope) |

### 7.3 Pertanyaan wajib untuk reviewer

1. Apakah ada momen di golden path di mana pengguna tidak bisa tahu **berapa baris/kolom** setelah
   operasi sebelum Apply? (harus selalu bisa dari Preview)
2. Apakah concept card/hint pernah menghalangi tombol Apply/Preview/Run pada 1100×700?
3. Apakah `count(*)` dan `count(column)` cukup berbeda secara visual + copy sehingga tidak tertukar?
4. Apakah perbedaan **error** (Apply disabled) vs **warning** (Apply enabled, string fallback)
   konsisten di Aggregate dan Unpivot?
5. Apakah dismiss/reopen dapat ditemukan tanpa membaca dokumentasi?
6. Apakah ada state di `state-inventory.md` yang tidak mungkin terjadi menurut engine/kontrak?
7. Apakah proposal warna node masih dapat dibedakan dari 11 kind FROZEN oleh pengguna buta warna
   (bukan hanya oleh penulis)?

---

## 8. Gate & status

```
artefak DRAFT
   → review UX independen (design-review-round1.md)
   → review visual/token independen (design-review-round1-visual.md)
   → respons + revisi (design-review-round1-response.md)
   → owner visual sign-off (1280×820 + 1100×700, light + dark)
   → entri FROZEN di docs/design/FROZEN.md (dibuat oleh root/owner, BUKAN spike ini)
   → card [UI] P5-004/P5-005 dibuka (C1)
```

**Status saat ini:** artefak siap review independen + owner visual sign-off. **Belum FROZEN.**
Tidak ada card `[UI]` yang boleh dibuka. Tidak ada commit yang dibuat oleh spike ini.

## 9. Yang tidak diklaim

- FROZEN, owner sign-off, atau ratifikasi Q1/Q4/Q5/Q11.
- Implementasi UI/engine, Pivot, guided challenge, expression language, AI hints.
- Angka engine unpivot (P5-002 sudah ada, tetapi prototipe memakai data statis hasil hitung fixture, bukan engine run).
- Hasil uji aksesibilitas native (baru rencana; bukti wajib saat `[UI]`).
