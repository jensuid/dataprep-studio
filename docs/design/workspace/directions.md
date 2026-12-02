# Workspace — Design Directions

> **Card:** TASK-P3-DESIGN · Tiga arah, trade-off, skor, rekomendasi. Keputusan final di
> `review-checklist.md` (D1/D2).

---

## Arah A — Canvas-first flow board (rekomendasi)

Canvas besar di tengah (default §3.1), kiri Data Sources + Flow Outline (alternatif aksesibel),
kanan inspector Config/Preview/Diagnostics. Node = kartu 168×72 dengan port; edge bezier horizontal.
Toolbar: Add Data, Add Step, Run/Cancel, Export, panel toggles.

**Kekuatan**
- Paling setia pada §3.1 ("Default: visual flow canvas") dan shell FROZEN.
- Graph terlihat utuh; dependency, stale, failed langsung terbaca secara spasial.
- Outline kiri memberi alternatif keyboard/VoiceOver tanpa menduplikasi logika.
- Inspector 320 px cukup untuk form; preview memakai horizontal scroll (bounded).

**Kelemahan**
- Canvas butuh ruang; di 1100×700 lebar efektif ±540 px → 3–4 node terlihat; butuh zoom/fit.
- Pan/zoom/connect adalah interaksi baru yang harus diuji keyboard-nya.

**Mitigasi:** fit-to-content otomatis saat pertama buka; outline lengkap; connect lewat menu selain
drag; collapse panel; zoom controls eksplisit 25–200%.

---

## Arah B — Outline-first step stack

Daftar langkah vertikal sebagai pusat (seperti recipe), canvas opsional di tab. Inspector kanan.

**Kekuatan**
- Aksesibilitas keyboard/VoiceOver paling mudah; tidak ada gesture.
- Cocok untuk alur linear panjang; mudah menambah langkah.

**Kelemahan**
- Tidak memenuhi default §3.1 dan identitas produk "visual flow"; join/union (dua input) sulit
  digambarkan; dependency bercabang tidak terbaca.
- Shell FROZEN menempatkan canvas di centre; ini deviasi besar yang butuh DEC-BRIEF dan
  melemahkan diferensiasi P3.

**Putusan:** tidak dipilih; polanya diserap sebagai **Flow Outline** di sidebar Arah A.

---

## Arah C — Split hybrid: canvas atas + result table bawah

Canvas di atas, tabel preview/before-after selalu terbuka di bawah (drawer), inspector kanan.

**Kekuatan**
- Preview langsung terlihat sambil mengedit; terasa seperti alat data.

**Kelemahan**
- Spek §3.1 secara eksplisit menghindari bottom drawer permanen yang memakan tinggi; di 700 px
  canvas tersisa ±300 px → node tidak muat.
- Tiga area scroll bersamaan (canvas, tabel, inspector) melanggar "avoid nested scrolling".
- Before/after bukan pekerjaan yang butuh selalu terlihat; cukup di inspector.

**Putusan:** tidak dipilih; ringkasan before/after pindah ke tab **Preview** inspector.

---

## Skor (1–5, bobot)

| Kriteria | Bobot | A | B | C |
|---|---:|---:|---:|---:|
| Kesesuaian §3.1 + shell FROZEN | 30% | 5 | 2 | 3 |
| Keterbacaan graph bercabang (join/union) | 20% | 5 | 2 | 4 |
| Aksesibilitas keyboard/VoiceOver | 20% | 4 | 5 | 3 |
| Ruang kerja pada 1100×700 | 15% | 4 | 5 | 2 |
| Biaya implementasi slice | 15% | 3 | 4 | 2 |
| **Total** | 100% | **4.45** | **3.20** | **2.90** |

## Rekomendasi

**Arah A**, dengan dua pinjaman:
1. **Flow Outline** dari B sebagai alternatif penuh (bukan opsional) — memenuhi §3.8.
2. Ringkasan **before/after** dari C, ditempatkan di tab Preview inspector — bukan drawer.

## Konsekuensi yang diterima

- Canvas harus punya **fit-to-content** dan **zoom controls** yang terlihat (bukan hanya gesture).
- Setiap aksi canvas wajib punya padanan di outline/context menu (connect, duplicate, disable,
  delete, run from here, rename).
- Preview tabel di inspector dibatasi 100 baris dan 5–6 kolom; "Show more" = P4.
