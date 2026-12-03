# P5 — Token Mapping

> **Card:** TASK-P5-DESIGN · Semua **warna, tipografi, spasi, radius, kontrol** diambil dari
> `docs/design/tokens.md` (FROZEN). **Tidak ada token baru, tidak ada perubahan `tokens.md` /
> `FROZEN.md`.** Satu-satunya nilai baru adalah **PROPOSAL warna/ikon node aggregate & unpivot**
> (§6) yang berstatus **PENDING FROZEN** dan wajib disetujui owner (Q1) sebelum dipakai di `[UI]`.
> Verifikasi nama SF Symbol dilakukan saat implementasi (aturan A1), bukan diingat.

---

## 1. Permukaan & region

| Elemen | Token | Catatan |
|---|---|---|
| Window background | `color/background` | di belakang toolbar/panel |
| Toolbar / Sidebar / Inspector | `color/surface` + 1px `color/border` | tidak berubah dari FROZEN |
| Canvas | `color/surface-muted` + grid `color/border` @ 40% | dekoratif |
| Node card | `color/surface`, border 1px `color/border`, selected 2px `color/accent` + `accent-muted` | anatomi FROZEN W3 |
| Focus ring | 2px `color/accent`, offset 1px | semua kontrol, termasuk card/hint actions |
| Disabled | `text-tertiary` + opacity | hanya disabled/placeholder |

## 2. Header & hint slot

| Elemen | Token |
|---|---|
| Title | `type/title` 16 semibold, `text-primary` |
| Kind line | `type/caption` 11, `text-secondary` |
| Learn button | ikon 14 px `text-secondary`; hover `text-primary`; label aksesibel `Learn about Aggregate`; target 24×24 |
| Learn button aktif (card terbuka) | `accent-text` + `accent-muted` fill (sama seperti tab aktif) |
| Hints (n) chip | pill `surface-muted` + border `border`, `type/mono` 12 `text-secondary` |
| Hint — warning | tint `warning` 12% + border `warning` 35% + `warning-text`; ikon `exclamationmark.triangle.fill` 11 |
| Hint — info | `accent-muted` + border `accent` 30% + `accent-text`; ikon `info.circle` |
| Hint — error | tint `error` 12% + border `error` 35% + `error-text`; ikon `xmark.octagon` |
| Hint — stale | tint `warning` 12% + `warning-text`; ikon `arrow.clockwise` |
| Evidence basis | `type/caption` 11, `text-secondary` — selalu teks, bukan ikon saja |
| Hint action | tombol teks 22 px, `accent-text`; target ≥24 dengan padding vertikal |

## 3. Concept card

| Elemen | Token |
|---|---|
| Card surface | `surface-muted` (di atas inspector `surface`) + 1px `border`, `radius/card` 6 |
| Card header (collapsed) | 28 px; ikon `info.circle` 12 `accent-text`; judul `type/body` 13 `text-primary`; meta `type/caption` `text-secondary`; chevron `text-secondary` |
| Card expanded body | `type/body` 13 `text-primary`; paragraf maks. 3 baris before scroll |
| Section label (What/Why/Caution) | `type/caption` 11 semibold, `text-secondary`; huruf kapital hanya untuk label, bukan kalimat |
| Before/after strip | `surface`, border `border`, `radius/control`; angka `type/mono` 12; panah `text-secondary` |
| Caution | tint `warning` 12% + `warning-text` + ikon `exclamationmark.triangle.fill` |
| Learn more | tombol teks `accent-text` 12; membuka sheet |
| Dismiss | tombol sekunder 22 px: surface + border, `text-primary` |
| Expanded height | maks. 40% tinggi body inspector; scroll internal; **tidak overlay, tidak ada shadow tambahan** |

## 4. Form Aggregate

| Elemen | Token |
|---|---|
| Section heading | `type/section` 13 semibold `text-primary` |
| Helper text | `type/caption` 11 `text-secondary` |
| Field label | `type/caption` 11 `text-secondary` |
| Picker/field | `surface` + border `border`, tinggi 22, `radius/control`; fokus ring `accent` |
| Group by row | 28 px; drag handle/ikon `line.3.horizontal` `text-tertiary` (dekoratif); nama `type/body`; type chip `type/mono` 12 `text-secondary`; remove 24×24 |
| Group by row selected/focus | `accent-muted` fill; teks tetap `text-primary` (FROZEN selection/row) |
| Add column / Add measure | tombol sekunder 22 px + ikon `plus` |
| Measure row | 28–32 px; function picker + column picker + output name preview `type/mono` 12 `text-secondary`; remove 24×24 |
| `count(*)` column picker | disabled: `text-tertiary`, label `All rows` |
| Output columns table | header `surface-muted`, `type/caption` semibold `text-secondary`; baris 24 px; nama `type/mono` 12; tipe `type/caption` `text-secondary` |
| Collision note | `warning-text` + ikon `arrow.turn.down.right`; teks `sum_total → saved as sum_total_2` |
| Null semantics disclosure | `surface-muted`, border `border`, `radius/card`; body `type/caption` 11 `text-secondary`; istilah `count(*)`, `NULL` dalam mono |
| Validation ok | banner info FROZEN: `accent-muted` + `accent-text` |
| Validation error | banner error FROZEN: tint error 12% + `error-text`; field border `error` |
| Last run summary | `surface-muted` card; angka `type/mono` 12; label `type/caption` `text-secondary` |
| Footer | border atas `border`; Apply `accent-control`/`accent-contrast`; Preview/Revert surface + border |

## 5. Form Unpivot

| Elemen | Token |
|---|---|
| Search field | `surface` + border, tinggi 22; placeholder `text-tertiary`; ikon `magnifyingglass` `text-secondary` |
| Column list container | border 1px `border`, `radius/card`, maks. 8 baris (container 250 px; konten 246 px) + scroll; **tidak ada nested scroll ganda** |
| Column row | 28 px; checkbox 13 px dengan hit area 24; nama `type/body`; type chip mono 12; null hint `text-secondary` |
| Column row checked | checkbox `accent-control` + checkmark `accent-contrast`; baris **tidak** di-fill penuh (hindari distraksi); hover `accent-muted` |
| Select all / Clear | tombol teks 22 px `accent-text`; dipisah titik tengah |
| Selection count | `type/mono` 12 `text-secondary` (`2 of 12 selected`) |
| Kept columns | chip pill `surface-muted` + border, mono 12 `text-secondary` |
| Name/Value field | seperti field FROZEN; default teks `name`/`value` |
| Value type chip | pill `surface-muted`; aman = `text-secondary`; konflik = tint `warning` 12% + `warning-text` |
| Type conflict banner | tint `warning` 12% + border 35% + `warning-text`; daftar tipe mono |
| Output count | `type/mono` 12: `9 rows → 18 rows · 5 columns` |
| Null/empty legend | `type/caption` 11; `NULL` mono `text-secondary` + ikon `minus`; `""` mono `text-secondary` |

## 6. PROPOSAL — node `aggregate` & `unpivot` (PENDING FROZEN)

> **Jangan implementasikan sebagai token FROZEN.** Mapping 11 `NodeKind` di `tokens.md` §2 adalah
> kontrak terkunci. Dua kind baru belum punya warna/ikon. Usulan di bawah dipakai prototipe lewat
> variabel `--proposal-*` (bukan `--node-*`) dan **wajib disetujui owner** (Q1) sebelum `[UI]`
> P5-005. Palet sistem macOS yang tersisa sudah terpakai semua (red = error, blue = accent,
> gray = disabled), karena itu usulan memakai tint non-sistem yang tetap tenang.

| NodeKind | Peran | Light | Dark | Kontras non-teks (light/dark) | SF Symbol (verifikasi A1) |
|---|---|---|---|---|---|
| `aggregate` | merangkum baris menjadi grup | `#4F6D8C` (slate) | `#8FB0CC` | 5.39:1 pada `#FFFFFF` / 6.67:1 pada `#262626` | `sum` (fallback: `function`) |
| `unpivot` | kolom → baris | `#9A4D8F` (plum) | `#C98BBF` | 5.48:1 pada `#FFFFFF` / 5.71:1 pada `#262626` | `rectangle.split.3x1` (fallback: `arrow.turn.down.right`) |

**Alasan pemilihan**
- Tidak bertabrakan dengan 11 warna FROZEN: slate jauh dari `join` cyan `#32ADE6` dan accent
  `#007AFF`; plum jauh dari `typeConversion` pink `#FF2D55` dan `selectColumns` purple `#AF52DE`.
- Keduanya tetap dibedakan lewat **ikon + label**, bukan warna saja (§3.8, FROZEN #3).
- Kontras non-teks ≥ 3:1 terukur pada surface light/dark; warna ini **tidak dipakai sebagai teks**.
- Bila owner menolak warna baru: alternatif aman adalah bar kiri `text-secondary` + ikon + label
  (netral) sampai mapping FROZEN diperbarui — **jangan** meminjam warna node lain secara diam-diam.

**Yang harus diperbarui bila disetujui:** `tokens.md` §2 (tabel + catatan), entri FROZEN baru
(tanggal/alasan), `NodeStyle` table di implementasi. Spike ini **tidak** menyentuh file tersebut.

## 7. Status & ikon yang dipakai ulang (tidak baru)

| Kebutuhan | Ikon | Token |
|---|---|---|
| Warning hint / node | `exclamationmark.triangle.fill` | `color/warning` (ikon), `warning-text` (teks) |
| Error | `xmark.octagon` | `color/error` / `error-text` |
| Stale | `arrow.clockwise` | `color/warning` / `warning-text` |
| Running | spinner | `color/accent` |
| Succeeded | `checkmark.circle` | `color/success` / `success-text` |
| Info | `info.circle` | `color/accent` / `accent-text` |
| Learn | `book` (proposal) | `text-secondary` / `accent-text` saat aktif |
| Learner Mode | `book.closed` (proposal) | `text-secondary`; on = `accent-text` |
| Dismiss | `xmark` | `text-secondary`; target 24×24 |
| Show details | `arrow.up.right` / teks | `accent-text` |

Nama `book`, `book.closed`, `sum`, `rectangle.split.3x1` **wajib diverifikasi** di macOS 13 saat
implementasi (A1). Bila tidak ada: ganti ikon, bukan memaksakan nama.

## 8. Aturan implementasi

1. `DesignTokens` yang ada dipakai ulang; tidak ada hex literal di view.
2. Hint/card memakai pola banner FROZEN (`color-mix` tint + `*-text`), bukanrgba baru.
3. Angka (count, row/column, basis sample) memakai `type/mono` 12.
4. Proposal node color disimpan di satu konstanta terpisah yang **ditandai pending**, bukan di
   `NodeStyle` FROZEN, sampai owner menyetujui.
5. Tidak ada animasi baru; Reduce Motion tidak mengubah apa pun karena tidak ada animasi dekoratif.
