# DataPrep Studio — Design Tokens (Design Foundation)

> **Card:** TASK-P1-005 · **Acuan:** Spek §3.1 (4 region), §3.7 (visual system), §3.8 (aksesibilitas), §5.3 (node/runtime vocabulary).
> **Status:** **FROZEN** (P1 2026-11-29, re-freeze #3 2026-11-30) + **amendment P6 2026-12-06** (Q1 node palette + N-15 chip opaque, owner visual sign-off; lihat `FROZEN.md` §P6). Perubahan hanya lewat review eksplisit (C5).
> **Konsumen:** semua view SwiftUI milestone berikutnya; `shell.html` adalah pratinjau hi-fi dari token ini.
> Token HTML di `shell.html` memakai nama variabel identik (`--ds-*`) supaya pemetaan ke SwiftUI setia pada prototype.

---

## 0. Prinsip (Spek §3.7)

- Tenang, presisi, modern; sesuai kerja panjang. Hierarki kuat, warna tertahan.
- **Satu** warna aksen. Warna operasi bersifat semantik dan **tidak pernah** satu-satunya pembawa makna (selalu + ikon + label, §3.8).
- Tanpa gradien berlebihan, glow, shadow dekoratif. Animasi hanya untuk menjelaskan perubahan state.
- Light **dan** dark didukung sejak hari pertama; dark bukan satu-satunya tema.

## 1. Warna semantik

Semua nilai diambil dari palet sistem macOS (SF system colors) agar native; hex = pratinjau HTML.

| Token | Light | Dark | SwiftUI/AppKit padanan | Keterangan |
|---|---|---|---|---|
| `color/background` | `#ECECEC` | `#1E1E1E` | `.windowBackgroundColor` | jendela (di belakang semua panel) |
| `color/surface` | `#FFFFFF` | `#262626` | `.textBackgroundColor` / sidebar surface | panel, sidebar, kartu |
| `color/surface-elevated` | `#FFFFFF` | `#2C2C2C` | `.controlBackgroundColor` + shadow halus | popover, inspector tab content, node terpilih |
| `color/surface-muted` | `#F5F5F5` | `#333333` | `.underPageBackgroundColor` | area canvas, latar preview tabel zebra |
| `color/border` | `#D9D9D9` | `#3A3A3A` | `.separatorColor` | pemisah panel, outline kartu |
| `color/text-primary` | `#1D1D1F` | `#F2F2F2` | `.labelColor` | teks utama |
| `color/text-secondary` | `#5F5F64`* | `#A8A8AD` | `.secondaryLabelColor` (deviasi AA — lihat catatan re-freeze #3) | label sekunder, hint — terkomposit: 5.44 di `accent-muted`, 6.35 di surface (light) |
| `color/text-tertiary` | `#98989D` | `#7C7C81` | `.tertiaryLabelColor` | placeholder, disabled |
| `color/accent` | `#007AFF` | `#0A84FF` | `.tintColor` / `systemBlue` | satu-satunya aksen; seleksi, fokus, ikon besar |
| `color/accent-text` | `#0062CC` | `#5CB0FF`* | turunan accent (lebih gelap/terang) | aksen sebagai **teks** (tab, link) — terkomposit: 5.80 / 6.56 di surface; 4.97 / 5.02 di `accent-muted` |
| `color/accent-control` | `#0064D2` | `#0069E0` | turunan accent (tombol primer) | latar tombol CTA dengan label putih — AA terukur 5.59 / 5.13:1 |
| `color/accent-contrast` | `#FFFFFF` | `#FFFFFF` | — | teks/ikon di atas `accent-control` |
| `color/accent-muted` | `rgba(0,122,255,.12)` | `rgba(10,132,255,.22)` | `accent 12–22% alpha` | fill seleksi baris, hover |
| `color/success` | `#34C759` | `#30D158` | `systemGreen` | status sukses — dipakai untuk dot/ikon, BUKAN teks |
| `color/warning` | `#FF9500` | `#FF9F0A` | `systemOrange` | warning — dot/ikon, bukan teks |
| `color/error` | `#FF3B30` | `#FF453A` | `systemRed` | error — dot/ikon, bukan teks |
| `color/success-text` | `#1A6B2B`* | `#7BE39A` | turunan (untuk teks/chip status) | terkomposit: 6.60 / 9.58 di surface; 5.06 / 5.46 di chip terpilih |
| `color/warning-text` | `#8F5200` | `#FFC46E` | turunan (untuk teks/chip status) | AA terukur 6.22 / 9.64:1 |
| `color/error-text` | `#C21F14` | `#FF8F88` | turunan (untuk teks/chip status) | AA terukur 6.00 / 6.87:1 |

**Aturan kontras (dikoreksi & diukur — gate round 1 M-4; WCAG 2.1 relatif luminansi):**

| Token sebagai teks | Light | Dark | Syarat |
|---|---|---|---|
| `text-primary` | ≥ 13:1 | ≥ 13:1 | AA ✓ |
| `text-secondary` | 6.35:1 | 6.39:1 | AA ✓ — terkomposit 5.44 / 4.89 di atas `accent-muted` (seleksi baris) |
| `accent-text` | 5.80:1 | 6.56:1 | AA ✓ — terkomposit 4.97 / 5.02 di atas `accent-muted` (tab aktif) |
| `success-text` / `warning-text` / `error-text` | 6.60 / 6.22 / 6.00:1 | 9.58 / 9.64 / 6.87:1 | AA ✓ — `success-text` di chip terpilih 5.06 / 5.46 |
| putih di atas `accent-control` | 5.59:1 | 5.13:1 | AA ✓ |
| `text-tertiary` | 2.87:1 | — | **di-luar klaim AA** — HANYA placeholder/disabled/teks dekoratif; metadata bermakna (hint panel, label sumbu chart, chip status idle) memakai `text-secondary`. (Dikoreksi gate round 2 N-6: shell semula memakai tertiary untuk teks bermakna.) |

Klaim lama "semua teks AA" pada token accent/success/warning/error mentah (4.02–2.20:1) TIDAK BENAR dan dicabut: warna semantik mentah hanya untuk dot/ikon/fill; sebagai teks wajib pakai varian `*-text`.

**Amandemen P6 (2026-12-06) — N-15 ditutup:** chip status kini memakai latar **opaque**
`surface-elevated` + border `border` (bukan tint translusen), sehingga kontras tidak lagi
dikomposit ulang di atas baris terpilih. `tokens.md`/`FROZEN.md` sebelumnya mengklaim
"chip idle 5,21/4,93 … semua ≥4,5"; angka **4,93** adalah chip di atas **surface biasa**,
sedangkan **3,86** (dark) / **4,52** (light) adalah residual selected-row yang kini ditutup.
Nilai token **tidak berubah**; angka baru: idle selected **5,90** dark / **6,35** light,
ok/warn/error 8,84/8,89/6,34 dark dan 6,60/6,22/6,00 light.

**Kontras terkomposit (gate r3 N-15 — re-freeze #3, diratifikasi owner):** klaim AA diukur terhadap latar **efektif** tempat teks berada — fill seleksi dihitung dengan alpha dikomposit berlapis, bukan warna token di atas surface saja. Nilai token berubah (ditandai `*`): `text-secondary` light `#6E6E73 → #5F5F64`, `success-text` light `#1F7A32 → #1A6B2B`, `accent-text` dark `#409CFF → #5CB0FF`. Angka pasangan minimum terkomposit (light/dark): chip OK terpilih 5.06/5.46 · chip idle 5.21/4.93 (di atas **surface**) · metadata baris terpilih 5.44/4.89 · tab aktif 4.97/5.02 — semua ≥ 4.5 (AA) **pada pasangan yang didokumentasikan**; residual selected-row 3,86/4,52 ditutup oleh amandemen P6 di atas. Aturan `color-mix(in srgb, var(--ds-*) N%, transparent)` tetap berlaku untuk **tag/tint non-status** dan fill; chip status memakai aturan opaque P6 (tanpa hard-code rgba, FROZEN #1).

## 2. Warna & ikon per tipe node (Spek §3.7 "node-type colors and icon mapping")

Node card = permukaan `surface` + garis kiri 3px warna tipe + ikon warna tipe + label `text-primary`.
Ikon: SF Symbols (nama final diverifikasi saat implementasi P3 — aturan A1 "API di-fit").

| NodeKind | Token warna | Light / Dark | SF Symbol (verifikasi P3) |
|---|---|---|---|
| `input` | `node/input` (teal) | `#30B0C7` / `#6AC4DC` | `arrow.down.to.line.compact` |
| `filter` | `node/filter` (orange) | `#FF9500` / `#FF9F0A` | `line.3.horizontal.decrease.circle` |
| `selectColumns` | `node/select` (purple) | `#AF52DE` / `#BF5AF2` | `tablecells` |
| `stringCleanup` | `node/string` (mint) | `#00C7BE` / `#66E0DA` | `textformat` |
| `nullHandling` | `node/null` (yellow) | `#FFCC00` / `#FFD60A` | `circle.slash` |
| `dedupe` | `node/dedupe` (indigo) | `#5E5CE6` / `#7D7AFF` | `square.on.square` |
| `typeConversion` | `node/type` (pink) | `#FF2D55` / `#FF375F` | `arrow.2.squarepath` |
| `splitColumn` | `node/split` (brown) | `#A2845E` / `#AC8E68` | `rectangle.split.2x1` |
| `join` | `node/join` (cyan) | `#32ADE6` / `#64D2FF` | `arrow.triangle.merge` |
| `union` | `node/union` (cyan muda) | `#41B7E8`* / `#70D7FF`* | `arrow.triangle.trianglepath`* |
| `output` | `node/output` (green) | `#34C759` / `#30D158` | `arrow.down.right.and.arrow.up.left`* |
| `aggregate` | `node/aggregate` (slate) — **P6** | `#4F6D8C` / `#8FB0CC` | `sum` |
| `unpivot` | `node/unpivot` (plum) — **P6** | `#9A4D8F` / `#C98BBF` | `rectangle.split.3x1` |
| `pivot` | `node/pivot` (sage) — **P6** | `#5C7C6B` / `#93BFA7` | `square.grid.3x3` |
| `calculatedField` | `text-secondary` (netral) — **P6** | `#5F5F64` / `#A8A8AD` | `function` |

\* nama simbol & nuansa `union` (dekat `join`) ditandai untuk verifikasi/diferensiasi saat Spike P3; keduanya wajib tetap dibedakan lewat ikon + label, bukan hanya warna.

## 3. Token state eksekusi node (vocabulary dari `NodeExecutionStatus`, kode Domain — tidak ada yang dikarang)

| Status | Warna | Indikator non-warna (§3.8) |
|---|---|---|
| `idle` | `text-tertiary` | ikon lingkaran kosong + label |
| `queued` | `accent` | ikon jam pasir/antrean + label |
| `running` | `accent` | spinner + label (bukan warna saja) |
| `succeeded` | `success` | ikon checkmark + label |
| `succeededWithWarnings` | `warning` | ikon `exclamationmark.triangle` + label |
| `failed` | `error` | ikon `xmark.octagon` + label (diagnostik bisa dibuka ulang, §3.8) |
| `cancelled` | `text-secondary` | ikon `stop.circle` + label |
| `stale` | `warning` | ikon `arrow.clockwise` + label "perlu dijalankan ulang" |
| `disabled` | `text-tertiary` | kartu node dim + label "nonaktif" |

Ketika status dipakai sebagai **teks/chip** (outline, inspector), wajib varian `success-text`/`warning-text`/`error-text` (§1) — bukan warna mentah (koreksi gate round 1 M-4).

## 4. Tipografi (system font, SF Pro — bukan font web)

| Role | Ukuran/Berat | Pemakaian |
|---|---|---|
| `type/title` | 16 / semibold | nama proyek di toolbar, judul inspector |
| `type/section` | 13 / semibold | judul panel, judul tab |
| `type/body` | 13 / regular | teks umum, isi konfigurasi |
| `type/caption` | 11 / regular | hint, metadata sekunder |
| `type/mono` | 12 / regular, `SF Mono` / `ui-monospace` | **digit**: jumlah baris/kolom, durasi, ukuran file, waktu simpan (Spek §3.7) |

Baris: 1.35 untuk body; tabel preview pakai tinggi baris 28px.

## 5. Spasi & radius

- **Spacing scale:** `space/1=4` · `space/2=8` · `space/3=12` · `space/4=16` · `space/5=24` · `space/6=32` (px). Padding panel = `space/3`; jarak antar-panel = 1px garis `border`.
- **Radius:** `radius/control=4` (tombol, field) · `radius/card=6` (node card, kartu sumber) · `radius/panel=10` (popover, dialog) · `radius/pill=999` (chip status).
- **Shadow:** satu tingkat saja — `shadow/elevated = 0 1px 3px rgba(0,0,0,.10)` (light) / `0 1px 3px rgba(0,0,0,.40)` (dark). Tidak ada glow.

## 6. Kontrol & interaksi

| Token | Nilai | Keterangan |
|---|---|---|
| `control/height` | 22px (reguler macOS), 28px (toolbar utama) | tombol/field |
| `control/toolbar-height` | 52px | region Toolbar §3.1 |
| `control/min-window` | 1100×700 | Spek §3.1 (desain target 1280×820) |
| `focus/ring` | outline 2px `accent`, offset 1px | semua kontrol fokus keyboard, §3.8 |
| `selection/node` | border 2px `accent` + fill `accent-muted` | node terpilih di canvas |
| `selection/row` | fill `accent-muted`, teks tetap `text-primary` | baris preview terpilih |
| `panel/width-sidebar` | 240px (bisa collapse) | region kiri §3.1 |
| `panel/width-inspector` | 320px (bisa resize/collapse) | region kanan §3.1 |

## 7. Palet chart (profil §3.7 "chart palette")

Kategorikal, aman untuk daltonisme (berdampingan biru–oranye–hijau, bukan merah–hijau):

| Token | Light / Dark |
|---|---|
| `chart/1` | `#0A84FF` / `#409CFF` |
| `chart/2` | `#FF9500` / `#FFB340` |
| `chart/3` | `#34C759` / `#5CD65C` |
| `chart/4` | `#AF52DE` / `#C773E8` |
| `chart/5` | `#5E5CE6` / `#8A89F0` |
| `chart/6` | `#64D2FF` / `#87E0FF` |

Aturan chart: histogram punya label sumbu/konteks; konsisten antara before/after; **nol ≠ missing** (missing digambar terpisah dengan arsiran, bukan warna); tidak ada 3D/animasi berlebihan; render dari data profil yang sudah dihitung, bukan scan di dalam view body.

## 8. Pemetaan ke SwiftUI (keputusan arah implementasi)

- Tema didefinisikan sekali sebagai struct `DesignTokens` (semantik di atas) + `EnvironmentValue`; view TIDAK PERNAH hard-code warna (Spek §3.7).
- Light/dark: ikuti `colorScheme` sistem; prototype `shell.html` memakai toggle manual hanya demi review berdampingan.
- Warna node/state: disimpan sebagai pasangan (warna + SF Symbol + label) di satu `NodeTypeStyle` table — sumber tunggal, dipakai canvas, outline, dan inspector.
- `shell.html` hi-fi = pratinjau; implementasi memakai AppKit/SwiftUI native (toolbar NSToolbar/SwiftUI, SF Symbols) sesuai README proses desain.
