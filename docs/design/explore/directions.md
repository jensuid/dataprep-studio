# Explore — Tiga Arah Desain & Rekomendasi (P2)

> **Status: REVISION 2 — r2 PASS-WITH-CAVEATS; FROZEN pending sign-off.** Tiga arah di bawah adalah alternatif tata letak untuk slice
> Explore yang sama (import → preview → profile → export). Token, copy, dan state tidak berubah antar-arah;
> yang berubah adalah **di mana perhatian pengguna diletakkan** dan **berapa lebar yang dialokasikan untuk grid**.

---

## 0. Kriteria pembanding

Bobot diturunkan dari Spek dan JTBD di `flow.md`, bukan selera:

| Kriteria | Bobot | Sumber |
|---|---|---|
| Cakupan JTBD (1–6) | 30% | `flow.md` §2; §1.4 Explore |
| Fidelity ke §3.1 + Design Foundation FROZEN | 20% | §3.1 empat region; C2/C5; `shell.html` |
| Aksesibilitas keyboard/VoiceOver | 15% | §3.8; C6 |
| Layak pada window minimum 1100×700 | 15% | §3.1 layout behavior |
| Risiko implementasi & state | 20% | C1 gate; anti big-design-up-front |

Asumsi lebar: sidebar 240 + inspector 320 = 560; pada 1100 tersisa **538 px** untuk grid. Pada 1280 tersisa 718 px.
Angka ini yang membedakan arah A dan C, karena keduanya sama-sama memakai inspector.

---

## 1. Arah A — Table-first, profile in inspector

Grid adalah panggung utama. Profile menempati tab inspector (bersama Diagnostics); import/export adalah sheet.
Ini adalah bentuk yang paling dekat dengan `shell.html` yang sudah FROZEN.

```text
┌──────────────────────────────────────────────────────────────┐
│ Toolbar: project · Add Data · Export                          │
├──────────────┬──────────────────────────────┬────────────────┤
│ Data Sources │ PREVIEW GRID (utama)         │ Inspector      │
│  orders  ⚑  │  search · filter · sort      │ [Profile] [Diag]│
│  returns     │  ┌────────────────────────┐  │ quick | full   │
│  customers   │  │ #  order_id  total ... │  │ sampled 10k/248k│
│              │  │ 1  100001    128.40    │  │ total 0–1999.99 │
│              │  │ 2  100002     87.00    │  │ missing 5.0%    │
│              │  └────────────────────────┘  │ diagnostics 3  │
│ memory       │  rows 1–100 of 248,310       │                │
└──────────────┴──────────────────────────────┴────────────────┘
```

**Kelebihan**
- Grid mendapat seluruh sisa lebar dan dapat **collapse inspector** → 1.040 px pada window 1280, 860 px pada 1100.
  Dengan inspector terbuka: 538 px (1100) / 718 px (1280), memakai horizontal scroll yang memang dibutuhkan
  dataset lebar (§3.5).
- Profile tetap terlihat berdampingan dengan grid (tab default), jadi JTBD-2 (null/empty/invalid) dan JTBD-4
  (basis exact/sampled) tidak memerlukan pindah layar.
- Memetakan 1:1 ke empat region §3.1 dan ke shell FROZEN; risiko implementasi paling rendah dan paling mudah
  di-review visual terhadap Foundation.
- Import sebagai satu sheet menjaga semua setting terlihat sekaligus; preview sample ada di samping setting.

**Risiko**
- Inspector 320 px sempit untuk histogram/distribusi kaya; solusinya bukan melebarkan inspector, tetapi
  **top values + drill-down** hanya untuk kolom yang `topDistribution != nil` (string/low-cardinality); chart penuh di P3/P6 bila kontrak histogram tersedia.
- Butuh sinkronisasi seleksi kolom ↔ profile; tanpa itu, pengguna harus mencari kolom dua kali.
- Import sheet padat (banyak field); perlu hierarki grup dan scroll, bukan wizard.

**Kapan menang:** pengguna menghabiskan waktu di grid, schema lebar, dan ingin membandingkan banyak kolom
sambil melihat statistiknya.

---

## 2. Arah B — Inspector-first / column dossier

Profil kolom menjadi panggung utama; grid menjadi pelengkap (sample di bawah atau sheet terpisah).

```text
┌──────────────────────────────────────────────────────────────┐
│ Toolbar                                                       │
├──────────────┬──────────────────────────────┬────────────────┤
│ Columns      │  total — decimal             │ Preview sample │
│  order_id    │  exact?  sampled 10k/248k    │ #  total  status│
│ ▸ total      │  min 0.00 · max 1,999.99     │ 1  128.40 paid │
│  status      │  missing 0% · distinct 18k   │ 2   87.00 paid │
│  status      │  top values ████ paid        │ 3    0.00 ref. │
│  order_date  │  [Run full profile]          │ ...            │
└──────────────┴──────────────────────────────┴────────────────┘
```

**Kelebihan**
- Paling terarah untuk pengguna baru yang bertanya “kolom ini isinya apa?”; cocok untuk JTBD-4 dan edukasi
  (Learner Mode di masa depan).
- Tidak menuntut lebar grid besar; pada 1100 px terasa lapang.
- Membuat kualitas data (missing, distinct, min/max) sulit diabaikan.

**Risiko**
- **Bertentangan dengan pusat gravitasi Explore**: §3.5 dan JTBD-1/2 menuntut preview yang cepat dan seleksi
  sel; dossier menurunkan grid menjadi warga kelas dua.
- Konten profil yang tersedia saat ini **tipis** (tanpa histogram, tanpa confidence — M-09 deferred). Panggung
  besar akan terasa kosong dan memaksa placeholder “needs contract” tampil di layar utama.
- Menyimpang dari shell FROZEN dan menambah pola baru (dossier) yang harus di-review ulang; risiko gate naik.
- Perbandingan antar-kolom (mis. null rate semua kolom) lebih sulit karena hanya satu kolom terlihat.

**Kapan menang:** produk berfokus pada profiling/edukasi, atau pengguna non-teknis yang tidak perlu melihat
banyak baris sekaligus. Bukan fokus P2.

---

## 3. Arah C — Split-stage dengan profile rail permanen

Tiga tahap horizontal: Sources | Grid | Profile rail. Rail selalu terlihat; inspector menjadi drawer detail.
Seleksi kolom di grid langsung mengubah rail.

```text
┌──────────────────────────────────────────────────────────────┐
│ Toolbar                                                       │
├──────────┬────────────────────────────┬──────────────────────┤
│ Sources  │ GRID                        │ PROFILE RAIL (fixed) │
│ orders⚑ │ search/filter/sort          │ quick | full         │
│ returns  │ #  order_id  total  status  │ sampled 10k/248k     │
│          │ 1  100001    128.40 paid    │ total ▸ 0–1,999.99   │
│          │ 2  100002     87.00 paid    │ status 5 distinct    │
│          │ ...                         │ diagnostics 3        │
│          │ rows 1–100 of 248,310       │ (scroll)             │
└──────────┴────────────────────────────┴──────────────────────┘
```

**Kelebihan**
- Profil selalu kontekstual; seleksi kolom → rail berubah, tanpa tab switch. Ini “A yang lebih agresif”
  untuk JTBD-2/4.
- Rail bisa diperlakukan sebagai “stage” yang bisa di-collapse, memberi grid lebar penuh saat dibutuhkan.
- Mendorong eksplorasi kolom dan membuat basis sampled/exact selalu di depan mata.

**Risiko**
- Secara visual dan implementasi **menduplikasi inspector** §3.1; saat canvas P3 hadir, rail profile bersaing
  dengan inspector node. Perlu keputusan IA baru yang belum ada di Foundation.
- Pada 1100 px, rail permanen mengurangi grid menjadi 538 px **selalu**, kecuali collapse; state collapse
  menambah kombinasi layout yang harus diuji (sidebar × rail × inspector).
- Dua area scroll dan sinkronisasi seleksi/fokus menaikkan biaya a11y (urutan fokus, VoiceOver) dan risiko bug.
- Lebih mahal untuk gate P2 tanpa manfaat yang sebanding dengan A.

**Kapan menang:** aplikasi berevolusi menjadi tool profiling multi-dataset, atau P3 memutuskan inspector
node tidak lagi memuat profile. Belum saat ini.

---

## 4. Skor

| Kriteria (bobot) | A | B | C |
|---|---|---|---|
| JTBD (30%) | **5** — grid+profile+diagnostics berdampingan | 3 — grid tersier, lintas kolom sulit | 4 — profile selalu terlihat, grid menyempit |
| Fidelity §3.1/Foundation (20%) | **5** — empat region, inspector tab | 2 — pola dossier baru | 3 — rail menduplikasi inspector |
| A11y (15%) | 4 — grid + tab, satu area scroll | 3 — kandidat satu area, tapi kaya kontrol | 3 — dua area scroll + sinkronisasi fokus |
| Window 1100×700 (15%) | 4 — 538 px grid, collapse → 860 | **5** — tidak menuntut lebar grid | 3 — 538 px permanen |
| Risiko implementasi (20%) | **5** — paling dekat shell, state sederhana | 2 — pola baru + data tipis | 3 — state gabungan |
| **Terbobot** | **4.70** | 2.90 | 3.30 |

Perhitungan A: `0.30·5 + 0.20·5 + 0.15·4 + 0.15·4 + 0.20·5 = 4.70`.
B: `0.90 + 0.40 + 0.45 + 0.75 + 0.40 = 2.90`. C: `1.20 + 0.60 + 0.45 + 0.45 + 0.60 = 3.30`.
Selisih A–C = 1.40; tidak ada kombinasi wajar yang membalik urutan tanpa mengubah kriteria.

---

## 5. Rekomendasi

**Pilih Arah A — table-first, profile in inspector**, dengan dua pinjaman terbatas:

1. **Dari C:** seleksi kolom di grid **menyinkronkan** profile (klik header kolom → profile membuka kolom itu),
   dan ada aksi “Profile this column” di menu header. Tidak ada rail permanen; inspector tetap tab.
2. **Dari B:** entry point per-kolom yang eksplisit — daftar kolom di inspector dapat dinavigasi dengan
   panah dan setiap baris menampilkan status basis; pengguna yang berpikir “kolom dulu” tidak dipaksa
   memindai grid. Tidak ada dossier yang menggantikan grid.

**Alasan berbasis Spek/JTBD**
- §3.1 menetapkan grid sebagai bagian dari central workspace dan inspector sebagai results area; A adalah
  satu-satunya arah yang tidak menambah region baru.
- JTBD-1/2 adalah pekerjaan bervolume tinggi (melihat banyak baris, membedakan null/empty/invalid); grid
  harus menjadi fokus, bukan halaman kedua.
- JTBD-4 (basis exact/sampled) tetap terpenuhi karena profile selalu satu klik/tab dan setiap statistik
  membawa label; tidak perlu rail permanen.
- Window minimum 1100 px: A masih memberi 538 px grid + opsi collapse; C memakan 320 px permanen tanpa
  manfaat tambahan yang tidak bisa dicapai tab.
- Risiko gate: A dapat direview terhadap `shell.html` baris demi baris; B/C memerlukan persetujuan IA baru
  yang belum ada di Foundation, menunda `[UI]` dan menambah beban review.

**Yang harus dikonfirmasi owner (D1):** Apakah adaptasi “central preview + inspector Profile/Diagnostics”
dapat diterima untuk P2, mengingat §3.1 menyebut inspector memiliki tab Preview/Profile? Rekomendasi:
terima sebagai **mode Explore** sementara; saat canvas P3 hadir, preview node kembali ke inspector.

---

## 6. Pola yang sengaja ditolak

| Pola | Alasan menolak |
|---|---|
| **Wizard import multi-langkah** (File → Parse → Types → Preview) | Setting saling bergantung (delimiter ↔ decimal/thousands ↔ tipe); wizard menyembunyikan konteks dan membuat preview basi. Sheet dua kolom dengan preview hidup lebih jujur. |
| **Bottom drawer preview** | Spek §3.1 eksplisit menghindari drawer bawah permanen yang memakan tinggi. |
| **Modal profile** | Menutupi grid; pengguna kehilangan konteks baris saat memeriksa kolom. |
| **Dashboard kartu statistik** | Data profil saat ini terbatas; kartu besar akan menjadi placeholder. Melanggar prinsip “restrained, calm”. |
| **Chart interaktif di P2** | Histogram belum ada di kontrak (M-09). Bar top-values sudah cukup dan berbasis data nyata. |
| **Tabel dengan edit-in-place** | Transformasi bukan bagian P2 Explore; edit di grid akan menyamar sebagai fitur P3. |
