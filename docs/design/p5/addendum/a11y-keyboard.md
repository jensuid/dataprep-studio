# P5 addendum — Accessibility & keyboard plan

> **Card:** `TASK-P5-DESIGN-2` · **Status: DRAFT — BUKAN FROZEN.**
> Rencana a11y untuk panel Guided Challenges (P5-006) dan selector Right/Full join (P5-007).
> Mengacu FROZEN `tokens.md`, `docs/design/p5/a11y-keyboard.md` (§1–§8), FROZEN Workspace A1–A12,
> dan Spek §3.8/§7.3. **Ini rencana, bukan bukti native.** Bukti AX/VoiceOver/keyboard wajib
> dihasilkan saat `[UI]` P5-006/P5-007.

---

## 1. Prinsip

1. **Setiap aksi punya jalur keyboard** — start, check, cancel, hints, reset, collapse, close,
   next challenge, join kind, preview/apply.
2. **Tidak ada focus trap.** Panel bukan modal; tidak menangkap Tab; tidak memindahkan fokus
   diam-diam saat check selesai/gagal.
3. **Warna bukan penanda tunggal.** Status/check selalu teks + ikon; `Passed`/`Not yet`/`Cancelled`
   terbaca tanpa warna.
4. **Target ≥ 24×24 px** untuk semua tombol/ikon/baris; tinggi baris check 24–28 px.
5. **Tidak ada hint yang hilang karena waktu.** Hints hanya bertambah lewat aksi; reset
   menghapusnya dengan konfirmasi.
6. **Panel tidak menutupi kontrol inti.** In-flow; collapsed 32 px; expanded maks 40% tinggi
   window dengan scroll internal.
7. **Challenge opsional.** Tidak ada pelajaran wajib; Learner Mode tetap OFF default; challenge
   dapat dimainkan tanpa Learner Mode.

---

## 2. Focus order

### 2.1 Entry (panel tertutup)

```text
Flow Outline header: flag "Guided challenges"  ← entry di dalam sidebar
Menu bar: Learn ▸ Guided challenges…            ← entry saat sidebar collapse
⌘⇧G                                            ← toggle panel
```

Flag berada setelah judul/count Flow Outline, sebelum daftar outline; target 24×24; label
`Guided challenges`; value `closed`/`open`; badge status bila ada challenge aktif.

### 2.2 Panel empty

```text
1  Panel header: title (bukan fokus)
2  Close
3  Challenge 1 row: Start
4  Challenge 2 row: Start
5  Challenge 3 row: Start (disabled bila dataset pending; tooltip)
6  (Tab keluar panel → toolbar/canvas; tidak loop)
```

`Collapse`/`Reset`/`Hints`/`Change` tidak tampil di empty (tidak ada challenge). `Esc` menutup panel dan
mengembalikan fokus ke flag entry.

### 2.3 Panel active (1280, three columns)

```text
1  Hints (n of 3)
2  Change
3  Reset
4  Collapse
5  Close
6  Objective (read-only; dibacakan, tidak fokusable)
7  Starting dataset (read-only)
8  Expected outcome (read-only, dibacakan sebagai daftar)
9  Check result
10 Hint 1 button / revealed hint text (read-only)
11 Hint 2 button / text
12 Hint 3 button / text
13 (Tab keluar panel)
```

Urutan visual kiri→tengah→kanan, tetapi tab order mengikuti header dulu (aksi), lalu konten,
lalu check, lalu hints. Footer inspector (Preview/Apply) **tidak** di dalam panel; Tab dari
panel keluar ke kontrol berikutnya di window.

### 2.4 Panel active (1100, stacked)

Sama; hints pindah ke baris full-width di bawah expected outcome; tab order tetap
header → objective → expected → check → hints.

### 2.5 Reset / Start confirmation

Native alert (implementasi) / mock `role=alertdialog` (prototipe): fokus awal pada `Cancel`
(safe default), Tab ke aksi destruktif/utama, `Esc` = Cancel. Setelah Cancel, fokus kembali ke
tombol `Reset`/`Start`; setelah konfirmasi, fokus kembali ke header panel (bukan ke canvas).
Dialog Start memakai copy `Replace the current flow?`; tanpa konfirmasi ini Start tidak dijalankan
saat flow berisi konten. **Batasan mock:** `role=alertdialog` di HTML tidak menahan Tab; native
alert di `[UI]` wajib menahan fokus dan mengembalikannya ke pemicu setelah Cancel/Esc.

### 2.6 Collapsed

```text
1  Hints (n of 3)
2  Change
3  Expand
4  Close
5  (Tab keluar)
```

`Expand` mengembalikan fokus ke header panel; `Close` mengembalikan fokus ke flag entry.

---

## 3. Key map

| Konteks | Tombol | Aksi |
|---|---|---|
| Global | `⌘⇧G` | Buka/tutup panel Guided Challenges (tidak mencuri fokus dari field; bila membuka, fokus ke header/flag) |
| Panel | `Tab` / `⇧Tab` | Pindah kontrol; tidak loop; keluar ke window |
| Panel | `Enter`/`Space` | Aktifkan tombol/`Start`/`Check`/hint |
| Panel | `Esc` | Tutup panel **hanya** bila fokus di dalam panel dan tidak ada alert/connect; fokus kembali ke flag |
| Empty | `↑` `↓` | Pindah baris challenge (roving) — opsional; Tab tetap bekerja |
| Active | `⌘Return` | **Tidak dipakai** — `⌘Return` tetap Apply FROZEN; jangan bentrok |
| Check running | `Esc` | **Tidak** membatalkan check (hindari cancel tak sengaja); `Cancel check` harus diklik/Enter |
| Hints | `Enter` pada `Show hint n` | Tampilkan hint berikutnya; fokus tetap di tombol yang sama (atau pindah ke teks hint) |
| Reset/Start alert | `Esc` | Cancel |
| Join selector | `←` `→` | Pindah opsi (native segmented); `Home`/`End` ke ujung |
| Join selector | `Space`/`Enter` | Pilih opsi |
| Join footer | `⌘Return` | Apply (FROZEN, bila enabled) |
| Join footer | `⌘⇧P` | Preview changes (FROZEN) |
| Global | `⌘R` | Run (FROZEN) |

**Catatan:** tidak ada shortcut baru untuk `Check result`; tombol harus dapat dijangkau Tab +
Enter/Space. `⌘⇧G` dipilih karena tidak bentrok dengan shortcut P4/P5 (`⌘⇧L` Learner,
`⌘⇧A` Add Step, `⌘R`, `⌘E`, `⌘S`, `⌘⇧S`, `⌘Z`, `⌘⇧Z`).

---

## 4. Label & value (VoiceOver)

### 4.1 Panel & status

| Elemen | accessibilityLabel / value |
|---|---|
| Flag entry | `Guided challenges`; value `closed`/`open`; hint `Practise on a curated dataset (Command Shift G)` |
| Panel | role `.group`/region, label `Guided challenges`; **tidak** `accessibilityViewIsModal` |
| Panel header | `Guided challenges. Challenge 1 of 3. Clean the retail orders.` |
| Status chip | `Status: Passed` / `Status: Not yet` / `Status: Checking` / `Status: Cancelled` / `Status: Not checked` |
| Collapse | `Collapse guided challenges`; value `expanded`/`collapsed` |
| Close | `Close guided challenges` |
| Hints | `Hints, 1 of 3 shown` |
| Change | `Change challenge`; hint `Choose another challenge; current progress is cleared` |
| Reset | `Reset challenge Clean the retail orders` |
| Start dialog | `Replace the current flow?`; message lengkap; `Cancel`/`Start challenge` |
| Progress | `Challenge 1 of 3` (mono, dibacakan) |

### 4.2 Objective & expected

| Elemen | Label/value |
|---|---|
| Objective | heading `Objective`; teks dibacakan berurutan |
| Starting dataset | `Starting dataset. dirty.csv, 20,000 rows, 5 columns.` |
| Expected outcome | heading `Expected outcome`; setiap baris dibacakan sebagai item (`19,024 rows by 5 columns`; `only apple and banana`; …) |
| Dataset pending | `Dataset pending. Needs a 12 by 14 fixture.` |
| Target line | `Checking the result of <node>, <rows> rows by <columns> columns.` |
| Target unavailable | alasan spesifik dari `flow-copy.md` §3.4 |

### 4.3 Checks

| Elemen | Label/value |
|---|---|
| Check list | `6 checks. 4 passed, 2 not met.` |
| Check row pass | `Check 1 of 6. Row count. Expected 19,024. Actual 19,024. Passed.` |
| Check row fail | `Check 4 of 6. Amounts. Expected decimal, 1,938 NULL. Actual string, 0 NULL. Not met.` |
| Check summary pass | `All 6 checks passed.` |
| Check summary fail | `2 of 6 checks not met. Your flow is unchanged.` |
| Check running | `Checking your result. 19,024 rows.` |

### 4.4 Hints

| Elemen | Label/value |
|---|---|
| Hint button | `Show hint 1 of 3`; help `Hints are progressive; the last one names the steps.` |
| Hint revealed | `Hint 1 of 3. The same fruit is written three ways: APPLE, Apple, and " apple ". Trim the spaces, then lowercase.` |
| All hints | `All hints shown.` |
| Hint tidak auto | Saat check gagal, fokus **tidak** pindah ke hint dan hint **tidak** terbuka otomatis |

### 4.5 Reset & finish

| Elemen | Label/value |
|---|---|
| Reset alert | role alert; title `Reset this challenge?`; message lengkap; tombol `Reset challenge`/`Cancel` |
| Finish | `Finish challenge`; hint `Closes the panel; your flow is unchanged.` |
| Next | `Next challenge`; hint `Loads challenge 2 of 3.` |

### 4.6 Join selector & diagnostics

| Elemen | Label/value |
|---|---|
| Segmented control | label `Join type`; value `Inner join`/`Left join`/`Right join`/`Full outer join`; hint `Choose how rows from the two inputs are kept.` |
| Right helper | `Right join keeps every row from the right input. 27 right-only rows get NULL left columns. Left columns become nullable.` |
| Full helper | `Full outer join keeps every row from both inputs. 153 matched, 247 left-only, 27 right-only, 427 rows. Every output column becomes nullable.` |
| Stats group | `Join diagnostics, 8 values`; each stat `Left rows, 400`; `Unmatched right, 27`; `Output rows, all right, 180` |
| Many-to-many | `Warning. At least one key matches multiple rows on both sides. Applies to right and full joins too.` |
| NULL cell | `NULL` (dibacakan sebagai “null”, bukan “empty”) |
| Empty string cell | `Empty string` (dibedakan dari NULL) |

### 4.7 Grouping & traits

- Panel body sections memakai heading traits (`Objective`, `Expected outcome`, `Hints`).
- Check list = list (bukan tabel); setiap row satu elemen dengan label lengkap.
- Stats grid = group; jangan membacakan 8 nilai tanpa label.
- Join segmented control = native picker; jangan membuat custom radio tanpa role.
- Status chip tidak fokusable; status dibacakan di header dan pada check list.

---

## 5. Announcement (live region)

| Event | Announcement | Politeness | Frekuensi |
|---|---|---|---|
| Panel dibuka (empty) | `Guided challenges opened. 3 challenges available.` | polite | sekali |
| Panel dibuka (aktif) | `Guided challenges opened. Challenge 1 of 3. Passed.` | polite | sekali |
| Start dialog | `Replace the current flow?` + message | polite | sekali |
| Start confirmed | `Starting challenge Clean the retail orders. Loading dirty.csv.` | polite | sekali |
| Load selesai | `Challenge ready. 20,000 rows loaded.` | polite | sekali |
| Load gagal | `Couldn't load the starting dataset.` | assertive | sekali |
| Check mulai | `Checking your result.` | polite | sekali |
| Check pass | `Challenge passed. 6 of 6 checks passed.` | polite | sekali |
| Check fail | `2 of 6 checks not met. Your flow is unchanged.` | polite | sekali |
| Check cancel | `Check cancelled. Your flow was unchanged.` | polite | sekali |
| Result changed | `Result changed during the check. Check again.` | polite | sekali |
| Hint | `Hint 1 of 3.` + teks | polite | sekali per hint |
| Reset | `Challenge reset. The starting dataset is loaded.` | polite | sekali |
| Next/Finish | `Challenge 2 of 3 loaded.` / `Challenge finished. Your flow is unchanged.` | polite | sekali |
| Join kind | `Join type Full outer. Full outer join keeps every row from both inputs.` | polite | sekali per perubahan |
| Join draft | `Join type changed. Unapplied changes.` | polite | sekali |

Tidak ada announcement untuk scroll, hover, atau perubahan fokus biasa. Spinner tidak diumumkan
berulang; teks “Checking…” sudah cukup.

---

## 6. Kontras & visual (hanya pasangan yang sudah diukur)

Addendum **tidak** mengklaim pasangan baru. Status chip diletakkan di `surface` (bukan tint)
agar memakai angka FROZEN:

| Pasangan | Light | Dark | Status |
|---|---:|---:|---|
| `success-text` di `surface` | 6.60:1 | 9.58:1 | AA ✓ (tokens.md) |
| `warning-text` di `surface` | 6.22:1 | 9.64:1 | AA ✓ |
| `error-text` di `surface` | 6.00:1 | 6.87:1 | AA ✓ |
| `accent-text` di `surface` | 5.80:1 | 6.56:1 | AA ✓ |
| `accent-text` di `accent-muted` (selected segment/tab) | 4.97:1 | 5.02:1 | AA ✓ |
| `text-secondary` di `surface-muted` (panel body/hint) | 5.82:1 | 5.34:1 | AA ✓ |
| `warning-text` di tint warning 12% (hint/banner) | 5.64:1 | 7.64:1 | AA ✓ |
| Putih di `accent-control` (Check primary) | 5.59:1 | 5.13:1 | AA ✓ |

- `success`/`warning`/`error` mentah hanya untuk ikon/dot/bar (non-teks); teks wajib varian
  `*-text`.
- `text-tertiary` hanya placeholder/disabled; tidak dipakai untuk status bermakna.
- Focus ring 2 px `accent` offset 1 px terlihat di permukaan panel (surface) light/dark.
- Tidak ada teks di atas warna node proposal, karena Q1 netral.

**Yang wajib diukur saat `[UI]`:** kontras chip status di dark/light dengan alat ukur (bukan
mata), focus ring di panel + segmented control, dan target 24×24 (hit area, bukan visual).

---

## 7. Ukuran target & layout

| Elemen | Target |
|---|---|
| Flag entry | 24×24 |
| Panel header buttons (hints/reset/collapse/close) | 24×24 |
| `Start` / `Check result` / `Next` / `Finish` | tinggi 22 + padding → ≥24 |
| Check row | 24–28 px, lebar penuh |
| Hint button / hint text row | 24 px |
| Segmented 4 opsi | tinggi 24; tiap opsi ≥24×24; total ≤ inspector width |
| Stats grid | 2 kolom; tinggi baris 24; `wide` output row 24 |
| Panel expanded | maks 40% tinggi window; body scroll internal |
| Panel collapsed | 32 px |
| 1100×700 | inspector 280, sidebar 200; header actions utuh; footer inspector terlihat; tidak ada clipping |

---

## 8. Uji wajib saat `[UI]`

1. **Keyboard-only**: buka panel (`⌘⇧G`), Start C1, Check, Cancel, Check lagi, pass, buka 3
   hints, Reset (Cancel lalu Reset), Collapse/Expand, Close; tanpa mouse.
2. **VoiceOver**: label status/check/hint/selector; announcement pass/fail/cancel; panel tidak
   menangkap fokus; Tab keluar panel ke toolbar.
3. **Focus**: setelah check selesai, fokus tetap di `Check result`/`Cancel check`; alert Reset
   mengembalikan fokus ke `Reset`/header; `Esc` mengembalikan fokus ke flag.
4. **Target 24×24**: ukur hit area flag, header buttons, check rows, hint, segmented.
5. **1100×700**: panel expanded tidak menutupi toolbar/inspector footer; hints stack; stats
   join muat; tidak ada clipping.
6. **Reduce Motion**: tidak ada animasi dekoratif; spinner hanya indikator progres.
7. **Kontras**: ukur pasangan §6 di light/dark; NULL vs `""` terbaca.
8. **Tidak ada focus trap**: Tab dari elemen terakhir panel keluar ke window; Shift+Tab
   sebaliknya; `accessibilityViewIsModal` tidak ada.
9. **Join selector**: arrow keys mengubah kind; AX value berubah; announcement sekali; setelah
   perubahan fokus tidak hilang; inner/left tidak memicu copy baru.
