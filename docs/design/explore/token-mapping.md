# Explore — Token Mapping (P2)

> **Status: REVISION 2 — r2 PASS-WITH-CAVEATS; FROZEN pending sign-off.** Semua elemen memakai token FROZEN di `docs/design/tokens.md`.
> **Tidak ada token baru** dan tidak ada hard-code warna baru; tint memakai `color-mix(in srgb, var(--ds-*) N%, transparent)`
> sesuai FROZEN #1 / N-16. Wireframe `wireframes.html` memakai nama variabel `--ds-*` yang sama.

---

## 1. Warna per elemen

| Elemen | Token | Catatan |
|---|---|---|
| Jendela / latar di luar panel | `color/background` | frame wireframe memakai `surface`; background terlihat di celah panel |
| Toolbar | `color/surface` + garis bawah `color/border` | judul proyek `text-primary`; save state `text-secondary` |
| Tombol toolbar sekunder | `surface` + `border` + `text-primary` | Export |
| Tombol toolbar primer (Add Data) | `accent-control` + `accent-contrast` | satu-satunya CTA di toolbar |
| Sidebar | `surface` + `border` kanan | baris terpilih: `accent-muted` + inset 2 px `accent` |
| Ikon source | `surface-muted` + `border` + `text-secondary` | bukan warna node; Explore tidak memakai node color |
| Metadata source (rows/cols) | `text-secondary` | bukan `text-tertiary` (metadata bermakna) |
| Grid header | `surface` + `border` | judul dataset `text-primary` |
| Grid toolbar (search/filter/sort) | `surface` + `border` | kontrol mengikuti token kontrol |
| Table header | `surface-muted` | label `text-secondary`, 11 px |
| Table row | `surface` | pemisah `border`; tanpa zebra (lihat §7) |
| Row hover | `accent-muted` | tidak permanen, bukan status |
| Row terpilih | `accent-muted` + inset 2 px `accent` | teks tetap `text-primary`; `aria-selected`/`.isSelected` (bukan `aria-current`) |
| Focus sel / kontrol | `focus/ring` = 2 px `accent`, offset 1 px | contoh di W4 |
| Sel nilai | `text-primary` (teks) / `mono` untuk angka | nol tetap angka `0.00` |
| Sel **null** | `text-secondary` + border dashed `border` | label teks `NULL` + ikon ⊘ |
| Sel **empty string** | `text-secondary` + border solid `border` | label `""` (mono); hanya untuk kolom string — blank numerik = NULL/invalid |
| Sel **invalid** | `error-text` + garis putus-putus `error-text` | label `⚠ n/a`; detail menyimpan original |
| Baris “preview-only” | `surface-muted` + `warning-text` + border dashed warning | label teks `PREVIEW-ONLY`, bukan warna saja |
| Status bar | `surface-muted` + `text-secondary` | angka `mono` |
| Pagination aktif | `accent-muted` + `accent` border + `accent-text` | nomor halaman `mono` |
| Inspector | `surface` + `border` kiri | tab aktif `accent-muted` + `accent-text` |
| Profile basis exact | `success-text` + tint success 12% | ikon ✓ + teks `exact` |
| Profile basis sampled | `text-secondary` + `surface-muted` | ikon `~` + teks `sampled`; **bukan** warning/error |
| Progress bar | track `surface-muted`, isi `accent` | progress bukan status sukses |
| Top-values bar | `chart/1` | hanya bila `topDistribution != nil` (string/low-cardinality); count adalah count sample |
| Diagnostic warning | `warning-text` + ikon `exclamationmark.triangle` | severity bukan warna saja |
| Diagnostic error | `error-text` + ikon `xmark.octagon` | |
| Diagnostic info | `text-secondary` + ikon `info.circle` | |
| Banner warning | tint `warning` 12% + border `warning` 35% + ikon `warning-text` | teks utama `text-primary` |
| Banner error | tint `error` 12% + border `error` 35% + ikon `error-text` | |
| Banner success | tint `success` 12% + border `success` 35% + ikon `success-text` | setelah `ExportArtifact` ada |
| Banner info | `surface-muted` + border + ikon `text-secondary` | |
| Sheet / dialog | `surface-elevated` + border + `shadow/elevated` | footer `surface-muted` |
| Field | `surface` + `border`; fokus `focus/ring` | label `text-secondary` |
| Placeholder | `text-tertiary` | hanya placeholder; bukan pesan |
| Disabled | `text-tertiary` + `surface-muted` | alasan tetap ditulis di teks |
| Tombol destruktif (Replace) | `error-text` + tint `error` 12% + border `error` 45% | tidak ada token “destructive control”; lihat §7 |
| Pin chip | `accent-muted` + `accent` border + `accent-text` | ikon ⚑ + teks `pinned` |
| Evicted/stale | `warning-text` + `surface-muted` | ikon `arrow.clockwise`; status engine `.stale` |
| Meter memori | track `surface-muted`, isi `accent` | over budget → isi `warning` + label |

**Aturan:** warna mentah `success`/`warning`/`error` **tidak pernah** menjadi teks; dipakai untuk dot/ikon/fill.
Teks status memakai varian `*-text` (tokens §1).

---

## 2. Tipografi

Empat role FROZEN, tanpa ukuran tambahan di permukaan produk:

| Role | Nilai | Dipakai untuk |
|---|---|---|
| `type/title` | 16 / semibold | Nama proyek di toolbar, judul dataset (`orders.csv`), judul sheet (“Import CSV”, “Export data”) |
| `type/section` | 13 / semibold | Judul panel (`Profile`), tab aktif, judul grup form, judul banner, judul detail kolom |
| `type/body` | 13 / regular | Isi tabel, kontrol, nilai form, pesan diagnostik, radio/toggle label, tombol |
| `type/caption` | 11 / regular | Hint, metadata (rows/cols, basis), header tabel, chip, status bar, path, footer sheet |
| `type/mono` | 12 / regular, SF Mono | Semua digit: jumlah baris/kolom, row ID, nilai sel numerik, tanggal, byte, path/format string |

Aturan tambahan:
- **Digit monospaced** juga untuk angka di dalam teks campuran (`248,310 rows`), memakai `.monospacedDigit()` di SwiftUI.
- Baris body 1.35; tinggi baris tabel preview **28 px** (tokens §4); header tabel 30 px.
- `type/tertiary` bukan role tipografi — itu warna. Placeholder memakai `text-tertiary`; pesan bermakna memakai `text-secondary`.
- Label tombol dan field tidak pernah lebih kecil dari 11 px; 11 px hanya caption, bukan isi utama.
- Chrome dokumen review memakai header 20/18 px, catatan/tabel 11 px, dan nomor anotasi 9 px; semuanya bukan UI produk.

---

## 3. Spasi, radius, kontrol

| Elemen | Token | Nilai |
|---|---|---|
| Padding panel / inspector | `space/3` | 12 px |
| Padding sheet | `space/4` (luar) + `space/3` (dalam) | 16 / 12 px |
| Jarak antar-field | `space/2` | 8 px |
| Jarak label–kontrol | `space/1` | 4 px |
| Jarak antar-grup form | `space/3` | 12 px |
| Tinggi toolbar | `control/toolbar-height` | 52 px |
| Tinggi kontrol | `control/height` | 22 px (28 px untuk aksi sheet utama) |
| Tinggi baris tabel | token tabel | 28 px |
| Radius field/tombol | `radius/control` | 4 px |
| Radius kartu / banner | `radius/card` | 6 px |
| Radius sheet | `radius/panel` | 10 px |
| Chip | `radius/pill` | 999 px |
| Lebar sidebar | `panel/width-sidebar` | 240 px |
| Lebar inspector | `panel/width-inspector` | 320 px |
| Shadow sheet | `shadow/elevated` | 0 1px 3px, satu tingkat |

Tidak ada shadow bertingkat, gradient, atau glow. Garis pemisah selalu 1 px `border`.

---

## 4. State & ikon (non-warna wajib)

| State | Warna/ikon | Label teks (wajib) |
|---|---|---|
| `sampled` | `text-secondary` + `~` | “sampled 10,000 / 248,310” |
| `exact` | `success-text` + `✓` | “exact 248,310” |
| `preview-only` | `warning-text` + dashed border + `eye.slash`/teks | “PREVIEW-ONLY — source order unchanged” |
| `pinned` | `accent-text` + ⚑ | “pinned” |
| `evicted` / status `.stale` | `warning-text` + `arrow.clockwise` | “Evicted — reload to refresh” |
| `partial` | `warning-text` + `exclamationmark.triangle` | “partial · 5,000 loaded / 89,214 read” |
| `invalid` | `error-text` + `exclamationmark.triangle` | “invalid” + original value |
| `null` | `text-secondary` + `circle.slash` | “NULL” |
| `empty` | `text-secondary` + tanda kutip | `""` |
| `cancelled` | `text-secondary` + `stop.circle` | “cancelled” |
| `over budget` | `warning-text` + `exclamationmark.triangle` | “over budget — 312 MB / 256 MB” |

Node-type color/icon (§2 tokens) **tidak dipakai** di Explore karena tidak ada node; pemetaan itu berlaku di P3.
Menggunakan warna node di Explore akan menyesatkan (mis. `total` bukan node `typeConversion`).

---

## 5. Kontras terukur

Metode: WCAG 2.1 relative luminance; latar tint dihitung dengan `color-mix` 12% di atas `surface`.
Angka ini konsisten dengan klaim `tokens.md` §1 (light/dark).

| Pasangan | Light | Dark | Status |
|---|---|---|---|
| `text-primary` di `surface` | 16.83:1 | 13.52:1 | AA ✓ |
| `text-secondary` di `surface` | 6.35:1 | 6.39:1 | AA ✓ |
| `text-secondary` di `surface-muted` | 5.82:1 | 5.34:1 | AA ✓ |
| `text-secondary` di `accent-muted` (baris terpilih) | 5.44:1 | 4.89:1 | AA ✓ |
| `accent-text` di `surface-muted` | 5.32:1 | 5.48:1 | AA ✓ |
| `success-text` di tint success 12% | 5.99:1 | 7.65:1 | AA ✓ |
| `warning-text` di tint warning 12% | 5.65:1 | 7.67:1 | AA ✓ |
| `error-text` di tint error 12% | 5.11:1 | 6.05:1 | AA ✓ |
| Putih di `accent-control` (CTA, pin) | 5.59:1 | 5.13:1 | AA ✓ |
| `text-tertiary` di `surface` | 2.87:1 | — | **di luar AA** — hanya placeholder/disabled |

### N-15 residual (known issue, bukan regresi spike ini)

Kombinasi chip `idle` di atas baris terpilih dark terukur **3.86:1** (light 4.51:1, borderline) — di bawah AA 4.5.
Sumber: `docs/phase-1/gate-report-round4.md`; tercatat di backlog `STATE.md`.

**Mitigasi di Explore:**
1. Explore tidak menampilkan status `idle` sama sekali; dataset kosong memakai empty state, bukan chip idle.
2. Status dataset memakai `pinned`/`evicted`/`partial`/`sampled` dengan label teks dan tint 12%; kombinasi
   yang dipakai sudah diukur ≥ 4.89:1.
3. Jika pola idle-di-baris-terpilih dibutuhkan di layar lain, itu perubahan token/komposisi dan wajib lewat
   review owner — **bukan** diakali dengan warna hard-code di view.

---

## 6. Pemetaan SwiftUI

| Token | SwiftUI/AppKit |
|---|---|
| `color/background` | `Color(nsColor: .windowBackgroundColor)` |
| `color/surface` | `Color(nsColor: .textBackgroundColor)` |
| `color/surface-elevated` | `Color(nsColor: .controlBackgroundColor)` + `shadow` |
| `color/surface-muted` | `Color(nsColor: .underPageBackgroundColor)` |
| `color/border` | `Color(nsColor: .separatorColor)` |
| `color/text-primary/secondary/tertiary` | `.labelColor` / `.secondaryLabelColor` / `.tertiaryLabelColor` |
| `color/accent` | `Color.accentColor` (system blue) |
| `color/accent-text/control/contrast` | turunan token (bukan `.accentColor` mentah) |
| `color/success|warning|error` | `.systemGreen/.systemOrange/.systemRed` |
| `color/*-text` | nilai token eksplisit; jangan pakai warna mentah untuk teks |
| `type/title` | `.system(size: 16, weight: .semibold)` |
| `type/section` | `.system(size: 13, weight: .semibold)` |
| `type/body` | `.system(size: 13)` |
| `type/caption` | `.system(size: 11)` |
| `type/mono` | `.system(size: 12, design: .monospaced)` |
| `focus/ring` | `.focusEffectDisabled()` + overlay stroke 2 px accent offset 1 |
| Tint | `Color.accentColor.opacity(0.12)` setara `color-mix`; di SwiftUI gunakan token alpha, bukan hex |

Aturan implementasi (C2/C5):
1. Satu `DesignTokens` + `EnvironmentValue`; view tidak hard-code warna/ukuran.
2. Reusable `StatusChip`, `InlineBanner`, `CellStatusView`, `ProfileBasisChip`, `SheetFooter` — satu sumber untuk
   state dan kontras.
3. `Color` untuk tint dihitung dari token yang sama (alpha 12% / 22%), bukan `Color(red:green:blue:)` baru.
4. `Table` native dipakai bila memenuhi bounded page + selection + a11y; jika custom grid, tetap pakai token
   dan ekspos `role="grid"` setara (lihat `prototype-hooks.md`).

---

## 7. Deviasi & keputusan yang perlu dikonfirmasi

| # | Deviasi | Alasan | Status |
|---|---|---|---|
| T1 | Tabel preview **tanpa zebra**; pemisah baris + hover/seleksi | Header sudah `surface-muted`; zebra ganda membuat hierarki ramai | D8 decided |
| T2 | Tombol destruktif memakai `error-text` + tint error + ikon, bukan filled red | Tidak ada token “destructive control”; memakai token error yang ada, bukan token baru | D9 decided (ikon ditambahkan) |
| T3 | `sampled` memakai chip netral, bukan warning | Sampled adalah limitation yang wajar, bukan kualitas buruk | D10 decided |
| T4 | Path/format string memakai `type/mono` 12, sama seperti angka | Konsisten dengan role mono; path masih muat | D11 decided (bukan deviasi) |
| T5 | Anotasi review bernomor 9 px; header dokumen 20/18 px | Chrome dokumen review, bukan UI produk; teks produk tetap 16/13/12/11 | Tidak berlaku untuk implementasi |
| T6 | Top-values bar memakai `chart/1` saja | Hanya satu seri; `chart/2..6` disiapkan untuk before/after P3 | Sesuai tokens §7 |

**Tidak ada token baru yang diajukan.** Jika owner memilih T1/T2/T3 berbeda, perubahan tetap memakai token
existing; bila memerlukan token baru, wajib DEC-BRIEF terpisah (C5).
