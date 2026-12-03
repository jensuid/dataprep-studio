# P5 addendum — Response to independent review round 1

> **Author:** sesi desain `TASK-P5-DESIGN-2` · **Review target:** `design-review-round1.md`
> (reviewer independen §7, 2026-12-04, verdict **FAIL**) · **Status: DRAFT — BUKAN FROZEN.**
> Perbaikan dilakukan pada artefak addendum, bukan pada laporan review. Reviewer round 2 wajib
> memverifikasi ulang; dokumen ini tidak mengklaim PASS/FROZEN.

---

## 1. Ringkasan

Review round 1 menemukan **2 blocker** dan **1 major**:

| Temuan | Status | Perbaikan |
|---|---|---|
| **R1-01** (A-B7, blocking) — J-01/J-02 kehilangan Key pairs/Add key pair, urutan footer berubah, `Null` vs `NULL` | **FIXED** | Key pairs + `+ Add key pair` dipulihkan di semua join frame dan prototipe; footer kembali `Preview join › Run › Apply`; copy `<b>NULL keys never match.</b>` |
| **R1-02** (A-B12/G3, blocking) — Start mengganti flow tanpa konfirmasi | **FIXED** | Dialog `Replace the current flow?` (Cancel default, undo disebut) di prototipe + CROP-GC19; copy/lifecycle/state inventory/a11y diperbarui |
| **R1-03** (major) — `Check again` setelah Passed no-op | **FIXED** | Guard `checkResult()` menerima `passed`; walkthrough Passed → Check again → Not yet berfungsi |
| **R1-04** (major, AX) — panah join menangkap seluruh `#joinApp` | **FIXED** | Handler panah hanya aktif bila fokus di `.seg4` selector |
| **R1-05** (minor) — J-05 warning many-to-many dengan 0/0 duplicate | **FIXED (label)** | Banner tetap `example state` + baris `C2 fixture: 0 / 0 duplicate groups — example only.` |
| **R1-06** (minor) — page wrapper overflow | **FIXED (horizontal) / documented (vertical)** | Padding horizontal halaman dihapus; 1280/1100 frame tidak lagi menambah lebar dokumen. Tinggi halaman tetap menyertakan header; “1100×700” dinyatakan sebagai frame app, bukan viewport halaman |
| **R1-07** (minor) — reset memakai dialog kustom, bukan native alert | **FIXED (claim)** | Semua copy menyebut native alert di `[UI]`, mock `role=alertdialog` di prototipe; klaim “native” tidak lagi tanpa kualifikasi |
| **R1-08** (minor) — `_right`/drop key hanya teks | **DOCUMENTED** | `join-selector.md` §2.1 mencatat contoh visual `_right` wajib di P5-007/engine tests; tidak diklaim addendum |

---

## 2. Bukti perbaikan per temuan

### R1-01 — baseline join FROZEN

- `wireframes.html` J-01/J-02/J-03…J-08 sekarang memuat:
  - `Key pairs` + `order.customer_id = customers.customer_id` + `+ Add key pair` (sama dengan FROZEN WF-04);
  - footer urutan `Preview join › Run › Apply` (Run primary, Apply secondary);
  - `<b>NULL keys never match.</b> …` (uppercase + bold; right/full memakai versi “kept as unmatched on its side”).
- `prototype.html` `renderJoin()` memuat key pair/footer/copy yang sama.
- J-01/J-02 tidak lagi memuat banner “Unapplied changes” (baseline FROZEN).
- Elemen kontrak WF-04 (input cards, `Join type`, `Key pairs`/`Add key pair`, null-key copy, 7 stats, footer order) sekarang sama; dua opsi `Right`/`Full` ditambahkan dan blok example many-to-many dipindahkan ke J-05 agar J-01/J-02 tetap baseline ringkas.

### R1-02 — Start confirmation

- Prototipe: `requestStart()` membuka dialog `Replace the current flow?` dengan copy:
  `Starting “Clean the retail orders” loads its starting dataset and replaces the current flow. The previous flow stays in undo history.`
  Tombol `Cancel` (default) / `Start challenge`; `Cancel` mengembalikan state, `Start` memuat dataset.
- `CROP-GC19` di `wireframes.html` menampilkan dialog yang sama (mock `alertdialog`, bukan overlay panel).
- `Next challenge` dari C1 memakai dialog yang sama sebelum mengganti flow.
- `state-inventory.md` GC-19 + traceability CROP-GC19; `flow-copy.md` §3.7; `a11y-keyboard.md` §2.5/§5; `README.md` G3/G7; `review-checklist.md` G3/A-B12.

### R1-03 — Check again after Passed

- `checkResult()` sekarang menerima phase `passed`:
  `['ready','passed','fail','cancelled','changed']`.
- Walkthrough playwright: Passed → `Check again` (simulasi fail) → `Not yet` dengan 2 check fail; bukan no-op.

### R1-04 — Arrow scope

- `#joinApp` keydown sekarang berhenti bila `event.target` tidak berada di `.seg4`.
- Playwright: fokus `Preview join` + ArrowRight → kind tetap `Inner`; fokus `Inner` + ArrowRight → `Left` (benar).

### R1-05 — J-05 example

- Banner J-05 dan prototipe menambahkan:
  `C2 fixture: 0 / 0 duplicate groups — example only.`
- Label `example state` dipertahankan; tidak ada klaim warning triggered pada fixture C2.

### R1-06 — page wrapper

- `body` prototipe: padding horizontal dihapus; header dokumen/controls punya padding sendiri; `app` `margin:0 auto`.
- 1280×viewport: `document.scrollWidth == 1280` (tidak ada overflow horizontal).
- 1100×700: frame app 1100×700, footer inspector terlihat di dalam frame; halaman viewer tetap lebih tinggi dari viewport karena header dokumen. `README.md` mencatat “1100×700 = frame app, bukan viewport halaman”.

### R1-07 — alert wording

- `flow-copy.md` §3.7/§3.8, `a11y-keyboard.md` §2.5, `review-checklist.md` G13, `README.md` Q-C7, dan caption GC-09 menyebut:
  **native alert di `[UI]`; mock `role=alertdialog` di prototipe.** Tidak ada lagi klaim “native” tanpa kualifikasi.

### R1-08 — `_right` visual

- `join-selector.md` §2.1:
  “Contoh visual `_right` tidak ada di fixture C2 (hanya collision key yang dibuang); bukti visual collision non-key wajib di P5-007/engine tests, bukan diklaim oleh addendum.”

---

## 3. Verifikasi yang dijalankan (author, bukan pengganti review)

```text
- git show --stat 2cb510c  → 9 file addendum; git status bersih (sebelum remediasi)
- grep font-size → 11/12/13/16/20; hex/rgba hanya blok token; tidak ada --prop-*
- recompute C1/C2 (Python) → 19.024/6.394/1.938/849.040,38; 400/153/247/27/427
- tidy -utf8 -qe wireframes/prototype → tidak ada mismatched tag (tidy lawas tidak mengenali HTML5)
- node --check script prototype → OK
- Playwright Chrome: Start dialog (Cancel/confirm), pass, Check again→fail, cancel, reset,
  hints, collapse, Change, Esc, 1280/1100, dark, join 4 kind, arrow scope, key pairs/footer
  → 0 pageerror; document.scrollWidth == viewport pada 1280
```

**Batas:** AX native/VoiceOver, validator nyata, schema v5, `_right` runtime, dan kontras alat
ukur tetap tidak dapat dibuktikan dari artefak desain; bukti wajib saat `[UI]`.

---

## 4. Status

- Addendum tetap **DRAFT — BUKAN FROZEN**.
- Tidak ada perubahan `tokens.md`, `FROZEN.md`, `Sources/`, `Tests/`, `TASKS.md`, atau `STATE.md`.
- Reviewer round 2 diminta menilai ulang blocker R1-01/R1-02/R1-03 dan minor R1-04…R1-08.
- Owner visual sign-off belum diminta sampai round 2 selesai.
