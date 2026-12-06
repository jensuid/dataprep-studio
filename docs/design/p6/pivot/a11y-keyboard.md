# P6 Pivot UI — Accessibility & keyboard plan

> **Card:** `TASK-P6-009` · **Status: FROZEN 2026-12-06** (owner visual sign-off; `FROZEN.md` §P6).
> Rencana a11y untuk Pivot (Add Step + inspector + output table). Mengacu FROZEN
> `tokens.md`, FROZEN Workspace `a11y` (W4/W5), pola P5-004/005/006, dan kontrak
> `a11y-keyboard.md` P5. **Ini rencana, bukan bukti native.** Bukti AX/VoiceOver/keyboard
> wajib dihasilkan saat card `[UI]` P6-010 (AX tree native + snapshot PNG light/dark).

---

## 1. Prinsip

1. **Setiap aksi punya jalur keyboard**: Add Step → Pivot, memilih row key/pivot
   column/measure, preview, apply, run, revert, buka Diagnostics, dismiss/reopen card.
2. **Tidak ada focus trap / focus steal.** Concept card dan hint in-flow (FROZEN P5-004);
   error banner mengumumkan tanpa memindahkan fokus kecuali ke field yang salah (pola
   FROZEN Workspace: fokus ke kontrol invalid).
3. **Matriks dapat dibaca sebagai tabel**: header kolom + row key + `NULL`/`""` eksplisit;
   sel angka memakai nilai VoiceOver angka, bukan glyph.
4. **Warna bukan penanda tunggal**: status/warning selalu ikon + teks; node Pivot memakai
   ikon + label (Q1 proposal); warning `wide` juga teks.
5. **Target ≥ 24×24** untuk chip remove, add, tab, footer, menu item native.
6. **Angka dan tabel memakai mono 12**; angka besar tidak dieja sebagai satu token panjang.

---

## 2. Focus order

### 2.1 Add Step (native Menu)

```text
Add Step (toolbar)
  ↳ Clean      Filter Rows · Select / Remove Columns · Clean Strings · Handle Nulls ·
               Deduplicate · Convert Type · Split Column
  ↳ Reshape    Aggregate · Unpivot · Pivot        ← item baru (posisi terakhir)
  ↳ Combine    Join · Union
  ↳ Output     Output
```

Native menu: panah atas/bawah, `Return` memilih, `Esc` menutup, `⌘⇧A` membuka (FROZEN).
Tidak ada shortcut baru. `Pivot` diumumkan sebagai menu item dengan label + ikon.

### 2.2 Inspector Pivot — Config

```text
1  Header: Learn about Pivot
2  Header: Collapse inspector
3  Tabs: Config | Preview | Diagnostics   (roving tabindex, ←/→)
4  Banner (bila error/warning: ringkasan terbaca; bukan stop bila info)
5  Concept card header (collapsed) / expanded: Dismiss, Learn more
6  Rows: chip key 1 (Move up, Move down, Remove), chip key 2 (…), + Add column
7  Columns from: Pivot column picker
8  Values: Measure picker, Value column picker (atau teks "All rows")
9  Output columns: tabel (bila ada) atau emptybox statis; guardrail disclosure
10 How Pivot handles NULLs (disclosure)
11 Validation banner (teks)
12 Footer: Revert | Preview changes | Apply
```

**Catatan**
- Reorder chip: setiap chip punya tombol **Move up / Move down** (target ≥24×24) dan
  `⌘↑`/`⌘↓` saat chip fokus — pola FROZEN P5 Group by, bukan Step actions menu
  (menu itu tidak punya reorder kolom). Drag handle hanya affordance visual; **bukan**
  satu-satunya jalur. Remove juga target ≥24×24.
- Output table hanya stop bila punya baris; emptybox tidak fokus.
- Saat Preview berjalan (P5-D5): Apply/Preview disabled; draft tetap editable; fokus tidak
  dipindah paksa. `Cancel` tersedia di progress strip FROZEN.

### 2.3 Inspector — Preview

```text
1  Tabs
2  KPI (teks)
3  Banner preview/run
4  Matrix: header buttons? (tidak sortable; header hanya teks) → baris tabel (bila grid
   mendukung AX row/cell: satu stop per baris, bukan per sel)
5  Footnote
6  Footer (jika ada)
```

Matrix mengikuti pola preview grid FROZEN: role `AXTable`/`AXGrid` + `AXRow`/`AXCell`,
row index stabil, `NULL` dibaca "NULL", `""` dibaca "empty string", angka dibaca nilai.
Tidak ada sort/filter baru.

### 2.4 Inspector — Diagnostics

```text
1  Tabs
2  Daftar diagnostic (satu stop per item; severity + code + message + column)
3  (kosong → empty state FROZEN, bukan stop)
```

---

## 3. Key map

| Konteks | Tombol | Aksi |
|---|---|---|
| Add Step menu | `↑`/`↓`, `Return`, `Esc` | navigasi/pilih/tutup (native) |
| Tabs | `←`/`→`, `Home`/`End` | roving tabindex FROZEN |
| Row chip | `Delete`/`Backspace` saat fokus chip | hapus key (dengan konfirmasi? tidak; reversible via Undo) |
| Pivot column/Measure/Value pickers | `Space`/`Return` membuka; `↑`/`↓` memilih | native |
| Disclosure NULL | `Space`/`Return` | buka/tutup |
| Footer | `Tab` | Revert → Preview changes → Apply |
| Error banner | `Tab` ke field invalid | memperbaiki; banner tetap terbaca |
| Matrix | `↑`/`↓`, `Tab` keluar | navigasi baris (FROZEN grid) |
| Row chip | `⌘↑` / `⌘↓` | pindah posisi row key (pola P5) |

Tidak ada shortcut baru; `⌘R` Run dan `⌘⇧A` Add Step tetap FROZEN.

---

## 4. Label & value (AX)

| Elemen | Label | Value / hint |
|---|---|---|
| Add Step item | `Pivot` | `Turn row values into columns` (menu hint, bila native mendukung) |
| Node Pivot | `Pivot step` | `{4} rows by {4} columns` / `Not previewed`; status hanya `idle`/`stale`/`ok`/`failed` |
| Outline row | `Pivot` | status (`idle`, `stale`, `ok`, `failed`) |
| Rows section | `Rows` | `{2} row keys` |
| Row chip | `Row key {name}, position {n} of {m}` | hint `Command Up or Down to reorder` |
| Move chip | `Move {name} up` / `Move {name} down` | disabled di ujung daftar |
| Remove chip | `Remove row key {name}` | — |
| Pivot column picker | `Pivot column` | `{status}, string` |
| Measure picker | `Measure` | `Sum` / `Count rows (count(*))` |
| Value column | `Value column` | `{total}, decimal` atau `All rows` |
| Output table | `Pivot output columns` | `{4} rows by {4} columns`; tiap row `{name}, {type}` |
| Renamed row | `{name}, {type}, renamed` | — |
| Guardrail note | `Pivot limits` | `Warns above 50 columns or 10,000,000 cells; fails above 1,000 columns or 100,000,000 cells` |
| Preview matrix | `Pivot result` | `{4} rows, {4} columns` |
| NULL cell | `{region} {status}` | `NULL` |
| Empty cell | `{region} {status}` | `empty string` |
| Wide banner | `Pivot warning` | `{engine message}` |
| Error banner | `Pivot error` | `{presented engine message}` (copy §7.4) |
| Footer | `Preview changes` / `Apply` / `Revert` | enabled/disabled terlihat + AX `enabled`; Revert enabled saat draft kotor |

Aturan: label tidak berubah tanpa value ikut berubah (pelajaran gate P2 B-01).

---

## 5. Announcement

| Peristiwa | Announcement |
|---|---|
| Pivot ditambahkan | `Pivot added. Configure rows, columns from, and values.` |
| Row key ditambah/dihapus | `Row key {name} added. {n} row keys.` / `Row key {name} removed. {n} row keys.` |
| Pivot column dipilih | `Pivot column {name}, {type}.` |
| Measure dipilih | `Measure {label}.` |
| Preview mulai | `Previewing pivot on {7,992} rows.` |
| Preview sukses | `Preview ready. {4} rows, {4} columns.` |
| Preview warning | `Preview ready with warnings. {1} warning.` |
| Preview gagal | `Pivot preview failed. {presented engine message}` |
| Preview basi | `Preview out of date. Preview changes again.` |
| Revert | `Draft reverted to the applied configuration.` |
| Run gagal | `Pivot run failed. {presented engine message}` |
| Wide warning muncul | `Pivot is wide. {58} columns. Preview before applying.` |
| Rename columns | `{1} output column renamed to avoid a duplicate.` |
| Apply | `Pivot applied. The step and downstream are stale.` |
| Run selesai | `Pivot run completed. {4} rows, {4} columns.` |
| Diagnostics warning | `{code}. {message}` (saat item difokuskan) |

---

## 6. Kontras & token

- Semua warna dari `tokens.md`; Pivot **tidak menambah** warna baru. Q1 (slate/plum/sage)
  adalah proposal di `token-recommendations.md` dan hanya dipakai bila owner ratifikasi;
  sebelum itu Pivot memakai `text-secondary` netral.
- Banner warning/error memakai pasangan `warning-text`/`error-text` di tint FROZEN — sudah
  diukur AA. Chip status memakai aturan opaque proposal (N-15) bila Q-P3 disetujui.
- `≥` pada copy distinct (P6-005) adalah teks, bukan ikon; kontras mengikuti `text-secondary`
  FROZEN.
- Dark theme: WF-08 memverifikasi node, tabel matrix, banner, dan disclosure.

---

## 7. Bukti yang wajib saat card `[UI]` P6-010

1. **AX tree native** (`--a11y-audit` pola P4-005):
   - Add Step menu memuat `Pivot`; item terbaca label + hint.
   - Inspector: semua kontrol §4 teridentifikasi; tab roving; chip move/remove (target 24);
     pickers; `All rows` statis saat count(*).
   - Output table: `AXTable` + row/cell, `NULL`/`""` terbaca; matrix preview.
   - Tanpa stop kosong; hidden/disabled state konsisten.
2. **Snapshot PNG** light+dark 1280×820 + 1100×700 minimal:
   WF-02 (empty), WF-03 (configured), WF-04 (previewed), WF-05 (result), WF-06 (error),
   WF-07 (1100), WF-08 (dark), CROP-PV1/2.
3. **Keyboard walkthrough** terdokumentasi: Add Step → Pivot → isi form → Preview → Apply →
   Run tanpa mouse; fokus kembali setelah preview; Escape tidak menutup inspector tanpa
   sengaja; Revert mengembalikan draft dan mengumumkan.
4. **Announcement** terverifikasi via AX notification (bukan klaim audio).
5. **Regresi visual**: node/panel FROZEN lain tidak berubah saat Pivot ditambahkan; chip
   status tetap terbaca pada baris terpilih (N-15).
6. **Kontras**: ukur ulang pasangan Q1/N-15 pada snapshot nyata.
