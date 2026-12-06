# P6 — Token & contrast recommendations (Q1, N-15)

> **Card:** `TASK-P6-009` · **Status: FROZEN 2026-12-06** — Q-P2/Q-P3 disetujui dan diterapkan ke `tokens.md` + `shell.html` (`FROZEN.md` §P6).
> File ini **tidak mengubah** `docs/design/tokens.md` atau `docs/design/FROZEN.md`.
> Bila owner menyetujui, perubahan token/atribut chip masuk sebagai amendment FROZEN
> (tanggal + alasan) dan diimplementasikan di card `[UI]` (P6-010) dengan bukti snapshot.
>
> Metode: WCAG 2.1 relative luminance (sRGB); non-text contrast diukur warna node terhadap
> **surface** light `#FFFFFF` / dark `#262626` (bar 3 px + ikon, bukan teks). Kontras teks
> chip diukur terhadap **latar efektif** (opaque) sesuai aturan terkomposit N-15.

---

## 1. Q1 — warna & ikon node (bundel P5-005 yang tertunda)

### 1.1 Rekomendasi

| NodeKind | Peran | Light | Dark | Non-text contrast (light/dark) | SF Symbol (A1 verify) |
|---|---|---|---|---|---|
| `aggregate` | baris → grup | `#4F6D8C` (slate) | `#8FB0CC` | **5.39:1 / 6.67:1** | `sum` |
| `unpivot` | kolom → baris | `#9A4D8F` (plum) | `#C98BBF` | **5.48:1 / 5.71:1** | `rectangle.split.3x1` |
| `pivot` | baris → kolom (matriks) | `#5C7C6B` (sage) | `#93BFA7` | **4.61:1 / 7.39:1** | `square.grid.3x3`; **bukan** `tablecells` (dipakai Select/Remove) — bila tidak tersedia, ajukan alternatif ke owner |
| `calculatedField` | kolom baru dari ekspresi | **netral** `text-secondary` `#5F5F64` / `#A8A8AD` | — | 6.35:1 / 6.39:1 (teks) | `function` (sudah di implementasi) |

**Alasan**
- Tiga hue reshape membentuk keluarga visual yang tenang (slate/plum/sage), tidak memakai
  ulang hue yang sudah dipakai 11 NodeKind FROZEN; semuanya ≥3:1 non-teks.
- `calculatedField` **bukan reshape** (tidak mengubah bentuk tabel, hanya menambah kolom);
  memakai netral `text-secondary` seperti keputusan P5-D3 saat Q1 belum diputuskan. Bila
  kelak ingin warna, itu keputusan terpisah — jangan menumpuk hue keempat di keluarga reshape.
- Warna tetap **bukan satu-satunya pembawa makna**: setiap node punya ikon + label
  (FROZEN #3, Spek §3.8).

### 1.2 Alternatif yang ditolak

| Alternatif | Alasan ditolak |
|---|---|
| Semua reshape netral (`text-secondary`) | Aman, tetapi tiga operasi reshape yang berbeda tujuan tampil identik; keluarga visual hilang |
| Pivot memakai `tablecells` (ikon Select/Remove) | Dua NodeKind dengan ikon sama; fallback ini **ditolak** karena bertentangan dengan alasan pemilihan ikon. Bila `square.grid.3x3` tidak ada di macOS 13, ajukan ikon grid lain ke owner (A1) |
| Pivot olive `#6B7434`/`#B4C27A` | Kontras lolos (5.03/7.88) tetapi hue terlalu dekat `splitColumn` brown dan terlihat "muted warning" |
| Pivot meminjam `dedupe` indigo / `selectColumns` purple | Melanggar aturan "jangan meminjam warna node lain" (P5 token-mapping §6) |
| Calculated field memakai hue baru (graphite/amber) | Belum ada UI; menambah hue tanpa kebutuhan nyata dan memperbesar risiko tabrakan warna |

### 1.3 Perubahan yang diperlukan bila disetujui

1. `docs/design/tokens.md` §2: tambah baris `aggregate`, `unpivot`, `pivot` dengan token
   `node/aggregate`, `node/unpivot`, `node/pivot`; catat `calculatedField` netral.
2. `docs/design/FROZEN.md`: entri amendment Q1 (tanggal, alasan, nilai, kontras).
3. Implementasi: `NodeStyle.swift` membaca token baru (tidak ada hex di view); verifikasi
   SF Symbol `square.grid.3x3` di macOS 13 (A1); screenshot node light/dark.

---

## 2. N-15 — chip `idle` di atas baris terpilih (3,86:1 dark)

### 2.1 Masalah terukur (keadaan sekarang) — dan rekonsiliasi klaim FROZEN

Dark selected row = `accent-muted` 22% di atas surface `#262626` → **`#203B56`**.
Chip `st-idle`: teks `#A8A8AD` + latar `color-mix(#A8A8AD 14%, transparent)` di atas
selected row → latar komposit **`#334A62`**, rasio **3.86:1** (< 4.5 AA).
Light: selected `#E0EFFF`, chip bg `#CEDBE9`, rasio **4.52:1** (borderline).
Penyebab: latar chip translusen **mengkomposit ulang** di atas fill seleksi, sehingga
kontras bergantung baris di bawahnya.

**Rekonsiliasi klaim FROZEN (R1-M3).** `tokens.md:56`/`FROZEN.md:9` mencantumkan
"chip idle 5,21/4,93 … semua ≥4,5" — angka **4,93** adalah chip idle di atas **surface
biasa**, bukan di atas baris terpilih. `FROZEN.md:5` sendiri mencatat caveat residual
**3,86** untuk selected-row dark. Jadi Q-P3 **tidak menentang** nilai token; ia menutup
caveat dengan mengubah latar chip (bukan nilai token). Amendment Q-P3 wajib:
(a) menambah aturan chip opaque, (b) mengoreksi prosa `tokens.md:56`/`FROZEN.md:9` agar
menyebut 3,86 sebagai selected-row residual yang **ditutup** oleh aturan ini, (c) tidak
mengubah nilai token mana pun.

### 2.2 Rekomendasi — chip status opaque

```css
/* proposed; values from existing tokens, no new colours */
.st-ok, .st-warn, .st-err, .st-idle {
  background: var(--ds-surface-elevated);
  border: 1px solid var(--ds-border);
}
```

| Teks chip | Light di `#FFFFFF` | Dark di `#2C2C2C` |
|---|---:|---:|
| `text-secondary` (idle) | **6.35:1** | **5.90:1** (menggantikan 3,86 selected-row) |
| `success-text` | 6.60:1 | 8.84:1 |
| `warning-text` | 6.22:1 | 8.89:1 |
| `error-text` | 6.00:1 | 6.34:1 |

Semua ≥ 4.5 AA; chip tidak lagi bergantung pada baris di bawahnya (selected/hover/plain).
Angka 4,93 pada tokens/FROZEN adalah surface biasa; aturan ini membuat **semua** status
chip (idle/ok/warn/error) lolos juga di baris terpilih, bukan hanya idle.
Tidak ada nilai token yang berubah — hanya aturan latar chip di CSS/native. Ini juga
menghapus kelas bug yang sama untuk chip OK/warn/error pada baris terpilih.

### 2.3 Alternatif yang ditolak

| Alternatif | Alasan ditolak |
|---|---|
| Naikkan `text-secondary` dark ke `#B4B4B9` | Hanya menaikkan idle selected ke **4.29:1** (masih <4.5) dan mengubah token global untuk semua teks sekunder |
| Hanya `st-idle` yang opaque | Kelas bug yang sama tetap ada untuk chip lain; pola chip jadi tidak konsisten |
| Hapus chip idle dari baris terpilih | Menyembunyikan state (status bukan dekorasi); bertentangan dengan §3.8 |
| Tetapkan latar chip = `surface` (bukan elevated) | Sama-sama opaque, tetapi kehilangan sedikit pemisahan visual dari panel; `surface-elevated` sudah dipakai untuk kontrol elevasi |

### 2.4 Perubahan yang diperlukan bila disetujui

1. `docs/design/shell.html` + `docs/design/FROZEN.md` + `tokens.md` (prosa): aturan chip
   status opaque (amendment N-15-closed), koreksi klaim 4,93 vs 3,86, tanggal + bukti ukur.
2. Implementasi SwiftUI: status chip memakai `surfaceElevated` + border; snapshot light/dark
   pada baris terpilih (state yang sebelumnya tidak tampil).
3. Verifikasi: script pengukuran kontras (sRGB) + snapshot native; tidak ada perubahan token.

---

## 3. Ringkasan keputusan owner — DIRATIFIKASI 2026-12-06

| # | Keputusan | Default rekomendasi |
|---|---|---|
| Q-P2 | Q1: ratifikasi slate/plum/sage + calc netral | **DIRATIFIKASI** (3 hue reshape) |
| Q-P3 | N-15: chip status opaque `surface-elevated` | **DIRATIFIKASI** (semua status) |

Bila Q-P2/Q-P3 ditolak, addendum tetap valid: Pivot memakai `text-secondary` netral dan
chip lama; tetapi N-15 tetap tercatat sebagai backlog dan tidak boleh diklaim AA.
