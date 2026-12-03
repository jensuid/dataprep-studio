# P5 — Accessibility & Keyboard Plan

> **Card:** TASK-P5-DESIGN · Rencana a11y untuk Aggregate/Unpivot + learning layer. Mengacu
> Spek §3.8, FROZEN `tokens.md` §1/§6, dan kontrak A1–A12 Explore/Workspace. Bukti implementasi
> (AX audit, keyboard walkthrough, kontras) wajib dihasilkan saat `[UI]` P5-004/P5-005; dokumen ini
> hanya rencana — belum diklaim teruji.

---

## 1. Prinsip

1. **Setiap aksi punya jalur keyboard.** Tidak ada drag-only, hover-only, atau gesture-only.
2. **Tidak ada hint yang hilang karena waktu**; semua bisa dibuka ulang (§3.8).
3. **Warna bukan penanda tunggal**: status/tipe selalu + ikon + teks.
4. **Tidak ada focus trap** di concept card/hint; keduanya bukan modal.
5. **Target ≥ 24×24 px** (baris 28 px, ikon 24 px, checkbox 13 px dengan hit area 24).
6. **Fokus tidak berpindah diam-diam** saat preview/run selesai; announcement lewat live region.

---

## 2. Focus order

### 2.1 Inspector Aggregate (Learner Mode ON, card collapsed)

```
1  Learn (header)
2  Hints (n) — hanya bila ada hint yang di-dismiss; kalau tidak, dilewati
3  Collapse inspector
4  Tab Config
5  Tab Preview
6  Tab Diagnostics
7  Concept card header (disclosure)
8  Group by list (listbox) → baris 1..n
9  Add column
10 Measures baris 1..n: function picker → column picker → output name (read-only) → remove
11 Add measure
12 Output columns (read-only; tidak fokusable, dibacakan sebagai grup)
13 Null semantics disclosure
14 Advanced settings disclosure
15 Revert
16 Preview changes
17 Apply
```

Footer tetap di akhir; `Tab` dari Apply keluar inspector (tidak loop).

### 2.2 Inspector Unpivot

```
1 Learn → 2 Hints (n) → 3 Collapse → 4–6 tabs → 7 concept card
8 Search columns
9 Select all → 10 Clear
11 Column list (listbox) baris 1..n
12 Kept columns (read-only)
13 Name column
14 Value column
15 Value type (read-only)
16 Revert → 17 Preview changes → 18 Apply
```

### 2.3 Hint & card

- Hint: `Show details` → `Dismiss` (dua tombol, urutan kiri→kanan).
- Card expanded: setelah header card, `Learn more` → `Dismiss` → lalu masuk ke Group by.
- `Esc` saat card terbuka menutup card dan mengembalikan fokus ke tombol `Learn`.
- `Esc` saat sheet Learn more terbuka menutup sheet dan mengembalikan fokus ke `Learn more`.
- `Esc` tidak menutup hint (hindari kehilangan konteks tanpa sengaja); dismiss hanya lewat tombol.

---

## 3. Key map

| Konteks | Tombol | Aksi |
|---|---|---|
| Global | `⌘⇧L` | Toggle Learner Mode (tidak mencuri fokus dari field) |
| Inspector header | `Enter`/`Space` pada Learn | Buka/tutup concept card |
| Concept card | `Esc` | Tutup card, fokus ke Learn |
| Concept card | `Tab` | Pindah ke kontrol berikutnya (tanpa trap) |
| Group by list | `↑` `↓` | Pindah baris |
| Group by list | `⌘↑` / `⌘↓` | Geser urutan kolom (reorder) |
| Group by list | `Backspace`/`Delete` | Hapus kolom dari Group by |
| Group by list | `⌘⇧A` (saat fokus list) | Add column |
| Measures | `↑` `↓` | Pindah baris measure |
| Measures | `⌘↑` / `⌘↓` | Geser urutan measure |
| Measures | `Delete` | Hapus measure |
| Measure row | `Enter` pada function/column | Buka picker (native menu) |
| Unpivot column list | `↑` `↓` | Pindah baris |
| Unpivot column list | `Space` | Pilih / lepas kolom |
| Unpivot column list | `⌘A` | Select all (dalam list, bukan seluruh app) |
| Unpivot column list | `⌘⇧A` | Clear selection |
| Unpivot search | `Esc` | Bersihkan search (lalu `Esc` lagi = keluar field) |
| Hint | `Enter` pada Show details | Buka tab Diagnostics |
| Footer | `⌘Return` | Apply (bila enabled) |
| Footer | `⌘⇧P` | Preview changes |
| Global | `⌘R` | Run (FROZEN Workspace) |
| Global | `Esc` | Tutup card/sheet/connect; tidak menutup hint |

**Tidak ada aksi tanpa keyboard path** — termasuk: tambah/hapus/reorder Group by, tambah/hapus
measure, pilih kolom unpivot, select all/clear, dismiss/reopen card, dismiss/reopen hint, Learn more.

---

## 4. Label & value (VoiceOver)

| Elemen | accessibilityLabel / value |
|---|---|
| Learn button | `Learn about Aggregate, opens concept card`; value `collapsed`/`expanded` |
| Learner toggle | `Learner Mode`; value `on`/`off`; hint `Show concept cards and quality hints` |
| Hint | `Warning: 3 rows have a NULL key. They are kept as their own groups. Basis: exact scan.` Aksi: `Show details`, `Dismiss` |
| Hints (n) | `Hints, 1 available` |
| Concept card header | `Concept card: What Aggregate does. Collapsed.` value `collapsed`; expanded → `Expanded` |
| Concept card body | teks dibacakan berurutan; before/after sebagai satu kalimat: `Before: 7,992 rows and 12 columns. After: 9 rows and 5 columns.` |
| Group by row | `Group by channel, string, position 1 of 2. Command Up or Down to reorder.` |
| Group by list | `Group by columns, 2 items` |
| Measure row | `Measure 2 of 3: Sum of total. Output column sum_total, decimal.` |
| Function picker | `Function for measure 2: Sum` |
| Output column preview | `count, integer` / `sum_total, decimal` |
| Unpivot column row | `Column discount, decimal, 23 percent NULL, selected` / `not selected` |
| Unpivot list | `Columns to turn into rows, 12 items, 2 selected` |
| Name column field | `Name column, value name` |
| Value type | `Value type: string. Mixed types: integer and decimal.` |
| Type conflict | `Warning: mixed types integer and decimal. The value column will be stored as string.` |
| Output count | `Output: 9 rows become 18 rows, 5 columns.` |
| Preview summary | `Preview ready. 7,992 rows in, 9 rows out. 12 columns in, 5 columns out.` |
| Node Aggregate | `Aggregate, aggregate, succeeded with warnings, 9 rows, 5 columns` |
| Empty Group by | `Group by columns, 0 items. Choose at least one column to group by.` |
| Disabled node | `Unpivot, unpivot, disabled, bypass` |

**Grouping:** form section headings memakai `accessibilityHeading`; list memakai `role=listbox` +
`aria-activedescendant` (native: `.accessibilityAddTraits(.isList)`); tabel preview memakai
`role=table` + header row yang dibacakan.

---

## 5. Announcement (live region)

| Event | Announced | Frekuensi |
|---|---|---|
| Preview mulai | `Running preview on the input.` | sekali (polite) |
| Preview selesai | `Preview ready. 7,992 rows in, 9 rows out. 12 columns in, 5 columns out.` | sekali |
| Preview gagal | `Preview failed. Column status is not in the input schema.` | sekali (assertive) |
| Apply | `Configuration applied. 2 steps need running.` | sekali (polite) |
| Run mulai | `Running 2 of 4. Aggregate.` | sekali per node, bukan per tick |
| Run selesai | `Run finished. 1 step has a warning.` | sekali |
| Hint baru | teks hint (sekali) — **tidak** diulang saat re-render | sekali per kode/node |
| Hint dismissed | `Quality hint dismissed. 1 hint available in the inspector header.` | sekali |
| Learner Mode | `Learning aids off.` | sekali |
| Type conflict | `Warning: value column stored as string.` | sekali saat selection berubah menjadi konflik |

Tidak ada announcement untuk perubahan fokus biasa. Spinner tidak diumumkan berulang.

---

## 6. Kontras & visual

| Pasangan | Nilai | Status |
|---|---|---|
| `warning-text` pada tint warning 12% (permukaan efektif) | **5.64 light / 7.64 dark** (diukur ulang) | AA teks ✓ |
| `accent-text` pada `accent-muted` | 4.97 light / 5.02 dark (token) | AA teks ✓ |
| `text-secondary` pada `surface-muted` (permukaan efektif) | **5.82 light / 5.34 dark** (diukur ulang; 6.35/6.39 adalah di atas `surface`) | AA teks ✓ |
| Proposal node colors (non-teks, bar 3 px + ikon 22 px) | 5.39 / 6.67 (aggregate), 5.48 / 5.71 (unpivot) | ≥3:1 non-teks ✓ (proposal, Q1) |
| Focus ring 2 px `accent` offset 1 px | FROZEN | terlihat light+dark |

Tidak ada teks di atas warna proposal. `text-tertiary` tetap hanya placeholder/disabled.

---

## 7. Ukuran target & layout

| Elemen | Target |
|---|---|
| Tombol/ikon header (Learn, collapse, dismiss) | 24×24 |
| Baris Group by / measure / kolom | 28 px tinggi, lebar penuh |
| Checkbox unpivot | visual 13 px, hit area 24×24 (padding baris) |
| Tombol footer | tinggi 22 px (target 24 dengan padding) |
| Daftar kolom unpivot | maks. 8 baris (container 250 px; konten 246 px) + scroll; tidak ada nested scroll |
| Inspector 1100×700 | 280 px; footer tetap terlihat; form scroll internal |
| Card expanded | maks. 40% tinggi body + scroll internal |

---

## 8. Uji yang wajib saat `[UI]`

1. Keyboard-only walkthrough: buka Aggregate dari Add Step → isi Group by/measure → Preview →
   Apply → Run → Unpivot → Preview → Apply → Run → dismiss/reopen card + hint. Tanpa mouse.
2. VoiceOver: label baris list, measure, kolom unpivot, hint, announcement preview/run.
3. Kontras: hint/card/type-conflict di light+dark (alat ukur, bukan mata).
4. Target 24×24: inspect hit area (bukan hanya visual).
5. Reduce Motion: tidak ada animasi yang tersisa.
6. 1100×700: footer terlihat, card expanded tidak menutupi kontrol, tidak ada clipping toolbar.
7. Long list: 12+ kolom, search + select all + scroll tetap keyboard-accessible.
8. Dismiss/reopen: hint dan card kembali dari header, warning tetap ada.
