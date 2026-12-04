# P5 addendum JSON — Accessibility & keyboard plan

> **Card:** `TASK-P5-008-UI-DESIGN` · **Status: DRAFT — BUKAN FROZEN.**
> Rencana a11y untuk chrome JSON di import sheet dan export sheet Explore. Mengacu FROZEN
> `tokens.md`, FROZEN Explore `a11y` contract (A1–A12 + checklist `docs/phase-2/ui-evidence/`),
> dan pola addendum P5-DESIGN-2. **Ini rencana, bukan bukti native.** Bukti AX/VoiceOver/
> keyboard wajib dihasilkan saat card `[UI]` JSON (pola P5-004/005/006: AX tree native +
> snapshot PNG light/dark).

---

## 1. Prinsip

1. **Setiap aksi punya jalur keyboard** — choose file, preview, load, cancel, pilih format
   export, export, replace/choose-another. JSON tidak menambah aksi baru; hanya menambah
   satu kontrol (segmented format export).
2. **Tidak ada focus trap.** Sheet tetap sheet FROZEN (modal sheet dengan `Esc` = discard
   confirm, FROZEN); JSON tidak mengubah fokus mana pun. Field yang disembunyikan untuk
   JSON **tidak ada di DOM** sehingga tidak bisa menerima fokus.
3. **Warna bukan penanda tunggal.** Warning JSON selalu teks + ikon (`nested → JSON text`,
   chip counted) — terbaca tanpa warna, sama dengan pola report FROZEN W2.
4. **Target ≥ 24×24 px** untuk semua tombol; segmented format export memakai tinggi kontrol
   FROZEN (≥24) dan tiap opsi adalah target penuh.
5. **Perubahan format diumumkan**, bukan diam-diam: pilih `.json` dan ganti format export
   memicu announcement (§5).
6. **Tanpa kontrol palsu.** Nested policy tidak dirender sebagai picker (satu case);
   informasi tampil sebagai teks statis yang bisa dibaca VoiceOver sebagai group biasa.

---

## 2. Focus order

### 2.1 Import sheet — varian JSON

Urutan tab mengikuti DOM FROZEN; section yang disembunyikan untuk JSON hilang dari urutan:

```text
1  Choose file…            (fokus awal, FROZEN)
2  (file row: nama + fingerprint — teks)
3  Structure group         (teks statis; bukan stop kecuali group diberi label)
4  Encoding picker         (group `Decoding` — JSON saja; CSV memakai Encoding di Parsing FROZEN)
5  Date format picker
6  Locale picker
7  Malformed policy radios (3 stop)
8  Preview first 5,000 rows
9  Cancel
→ setelah preview sukses: fokus kembali ke Load full file (FROZEN onChange)
→ banner error: fokus pindah ke error summary (FROZEN A3)
```

**Yang hilang dari urutan vs CSV:** delimiter, header row, quote, escape, decimal,
thousands, null tokens, empty-string policy. Tidak ada stop kosong.

### 2.2 Export sheet — varian JSON

```text
1  Destination path        (fokus awal, FROZEN)
2  Choose…
3  Format segmented        (CSV · JSON; ←/→ mengganti opsi, Enter memilih)
4  (JSON values group — teks statis, bukan stop)
5  Estimate                (teks)
6  Cancel
7  Export JSON
→ overwrite step: fokus awal Cancel (FROZEN A10); Choose another name…; Replace file
```

**Yang hilang dari urutan vs CSV:** delimiter, encoding, quote character, header row,
null representation, date format, decimal/thousands.

---

## 3. Key map

| Konteks | Tombol | Aksi |
|---|---|---|
| Import sheet | `Tab` / `Shift-Tab` | urutan §2.1 |
| Import sheet | `Esc` | discard confirm (FROZEN) — tidak berubah |
| Import sheet | `Space`/`Enter` pada radio | pilih malformed policy |
| Export sheet | `Tab` / `Shift-Tab` | urutan §2.2 |
| Export sheet | `←`/`→` pada segmented | pindah CSV ↔ JSON (pilihan berlaku saat fokus pindah atau Enter, mengikuti kontrol segmented native) |
| Export sheet | `Esc` | cancel export sheet (FROZEN) |
| Overwrite step | `Tab` | Cancel → Choose another name… → Replace file (FROZEN) |

Tidak ada shortcut baru. `⌘E`/menu tidak disentuh.

---

## 4. Label & value (AX)

| Elemen | Label | Value |
|---|---|---|
| Import sheet (JSON) | `Import JSON` (title) | — |
| Structure group | `Structure` | `Top level: array of objects` |
| Encoding picker | `Encoding` | `UTF-8` / `UTF-16` / `UTF-32` |
| Date format | `Date format` | nilai terpilih |
| Malformed radios | `Malformed rows` (group) | `Fail` / `Skip` / `Quarantine` |
| Column types note (nested) | `customer column type` | `text — nested values kept as JSON text` |
| Column types note (range) | `event_id column type` | `text — 4 values beyond 64-bit kept as text` |
| Column types note (mixed) | `label column type` | `text — mixed value kinds` |
| Report chip nested | `Nested values report` | `2 columns with nested values` |
| Export format segmented | `Export format` | `CSV` / `JSON` |
| JSON values group | `JSON values` | `fixed semantics` |
| Primary button (JSON) | `Export JSON` | — |

Aturan: label tidak pernah berubah tanpa value ikut berubah (pelajaran B-01 gate P2 —
disabled/enabled harus terlihat); note peringatan memakai `→ text` bukan simbol warna.

---

## 5. Announcement

| Peristiwa | Announcement |
|---|---|
| File `.json` dipilih | `JSON file selected. Delimiter, quote, header, and null token options are not used for JSON.` |
| Format export → JSON | `JSON format selected. Delimiter, encoding, quote, header, and null options are not used; the file is written as UTF-8.` |
| Format export → CSV | `CSV format selected.` |
| Banner error muncul | fokus pindah + banner terbaca (FROZEN A3) — tanpa announcement tambahan |

---

## 6. Kontras & token

- Semua warna dari `tokens.md`; tidak ada warna baru. Note warning memakai pasangan
  `warning-text` di surface yang sudah diukur AA (FROZEN).
- Chip counted memakai style chip FROZEN (`warn`/`muted`) — bukan tint baru.
- Teks `→ text` pada note per-kolom memakai `text-secondary`; tidak ada teks penting dalam
  `text-tertiary` (pelajaran gate P2).
- Dark mode: frame JI-03/JE-02 memverifikasi pasangan token dark; tidak ada hard-code.

---

## 7. Bukti yang wajib saat card `[UI]` JSON

1. **AX tree native** (`--a11y-audit` pola P4-005) untuk kedua sheet dalam varian JSON:
   semua kontrol §4 teridentifikasi, tanpa elemen CSV yang bocor ke tree, tanpa stop kosong.
2. **Snapshot PNG** light+dark minimal: JI-02 (form JSON kosong), JI-04/05 (sample + warning
   note), JE-03 (export JSON), JE-08 (error non-finite), overwrite step dengan destination
   `.json`.
3. **Keyboard walkthrough** terdokumentasi: urutan §2 tanpa mouse; fokus tidak pernah hilang
   saat format berganti (fokus tetap pada segmented / kembali ke kontrol sebelumnya).
4. **Announcement** terverifikasi via AX notification (bukan klaim audio).
5. Regression: varian CSV/TSV **tidak berubah** — snapshot FROZEN lama tetap valid sebagai
   pembanding (diff harus nol untuk varian CSV).
