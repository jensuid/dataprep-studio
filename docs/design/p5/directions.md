# P5 — Design Directions

> **Card:** TASK-P5-DESIGN · Tiga arah untuk **penempatan learning layer** (concept card + quality
> hint) relatif terhadap inspector Aggregate/Unpivot. Trade-off, skor, rekomendasi. Keputusan final
> menunggu review independen + owner (`review-checklist.md` D1/D2/Q6/Q8).

---

## Konteks yang mengikat

- Inspector sudah FROZEN strukturnya: header → tab Config/Preview/Diagnostics → body → footer
  Revert/Preview/Apply (Workspace D8/D17). Spike P5 **tidak boleh** merombak struktur itu.
- Inspector 320 px; window minimum 1100×700. Setiap baris permanen mengurangi ruang form.
- §3.1 menyebut "Optional Learner Mode control" di toolbar dan "Optional Learning panel" di sidebar —
  keduanya opsional, bukan wajib.
- §3.8: hint tidak boleh hilang karena waktu; diagnostic harus bisa dibuka ulang; warna bukan
  satu-satunya penanda.
- TASK-P5-004: hint "tidak menutupi/memindahkan kontrol inti"; tidak memblokir.

---

## Arah A — Inline coach (rekomendasi)

Concept card adalah **disclosure in-flow** di bagian atas tab Config: satu baris collapsed
(`What Aggregate does · 40 sec`), bisa dibuka menjadi card 5 bagian §7.3. Quality hint adalah
**banner inline** di slot tetap di bawah header inspector (di atas tab), satu per node.
Reopen: tombol **Learn** di header (selalu ada) + toggle **Learner Mode** di toolbar.

```
┌ Inspector ─────────────────────────────┐
│ Aggregate                    [Learn] × │
│ Reshape · aggregate · selected step    │
│ ┌ hint (warning/info, dismissible) ──┐ │
│ │ ▲ 3 rows have a NULL key.    ×     │ │
│ └────────────────────────────────────┘ │
│ [Config] [Preview] [Diagnostics]       │
│ ┌ concept card (collapsed) ──────────┐ │
│ │ ⓘ What Aggregate does        ⌄     │ │
│ └────────────────────────────────────┘ │
│ Group by                               │
│ …                                      │
└────────────────────────────────────────┘
```

**Kekuatan**
- Penjelasan tepat di atas kontrol yang dijelaskan; pemula tidak perlu pindah konteks.
- Collapsed default: hanya satu baris (28 px) yang "dipindahkan" — tidak menutupi apa pun.
- Tidak ada overlay, tidak ada focus trap, tidak ada auto-scroll; hint tidak pernah menutupi CTA.
- Reopen path permanen dan bisa ditemukan keyboard (tombol header pertama dalam focus order).
- Sesuai pola inspector FROZEN: semua konten tambahan hidup di dalam alur scroll yang sama.

**Kelemahan**
- Saat card dibuka, form terdorong ke bawah (harus scroll). Dimoderasi: card maksimal 40% tinggi
  inspector, lalu scroll internal; form tetap dapat dicapai dengan Tab tanpa jebakan fokus.
- Satu baris tetap muncul saat Learner Mode on; expert harus mematikannya untuk ruang maksimal.

**Mitigasi:** card collapsed by default; `Esc` menutup card (fokus kembali ke header Learn);
`Learner Mode off` menyembunyikan card + hint, tetapi tombol Learn tetap ada (reopen).

---

## Arah B — Learn tab

Tab keempat **Learn** (ikon buku) di inspector, berisi concept card operasi terpilih + digest hint
dan riwayat hint. Config, Preview, Diagnostics tidak berubah sama sekali.

**Kekuatan**
- Nol reflow: kontrol inti tidak pernah bergerak.
- Ruang lebih lega untuk card + ilustrasi before/after + "Learn more".
- Cocok untuk expert yang ingin inspector bersih.

**Kelemahan**
- Penjelasan terpisah satu klik dari field; pemula harus tahu tab itu ada.
- 4 tab di 320 px (Config/Preview/Diagnostics/Learn) sempit, label harus pendek/ikon.
- Hint kontekstual tetap butuh penanda inline (badge di tab), sehingga kompleksitasnya tidak hilang.
- §7.3 "explain the currently selected operation" tetap terpenuhi, tetapi kurang "di tempat".

**Putusan:** tidak dipilih sebagai tempat utama. Polanya dipakai untuk **Learn more** (sheet
referensi), bukan tab permanen.

---

## C — Sidebar Learning panel

Panel belajar permanen sebagai section ketiga di sidebar kiri (di bawah Data Sources + Flow
Outline), berisi card operasi terpilih dan hint. Inspector hanya menampilkan chip "Why?" yang
memfokuskan panel.

**Kekuatan**
- Selalu terlihat; bisa menjadi tempat kurikulum/progres (P5-003) nanti.
- Tidak memakan tinggi inspector; card bisa lebar 240 px.

**Kelemahan**
- Sidebar 240 px sudah memuat dua daftar; di 1100×700 tiga daftar bersaing dan Flow Outline
  (alternatif aksesibel kanvas) kehilangan ruang.
- Card jauh dari field yang dijelaskan; mata berpindah panel saat mengedit.
- Menambah state collapse/section yang harus diuji; menyimpang dari Workspace FROZEN (W1) tanpa
  alasan kuat.
- §3.1 menyebut "optional" — bukan alasan untuk memaksakan panel permanen.

**Putusan:** tidak dipilih. Jika P5-003 nanti butuh progres kurikulum, panel ini dapat ditambahkan
sebagai fitur terpisah dengan review sendiri.

---

## Skor (1–5, bobot)

| Kriteria | Bobot | A Inline coach | B Learn tab | C Sidebar panel |
|---|---:|---:|---:|---:|
| Kedekatan penjelasan ↔ kontrol | 30% | 5 | 3 | 2 |
| Tidak menutupi/menggeser kontrol inti | 25% | 4 | 5 | 4 |
| Beban layout di 1100×700 / 320 px | 20% | 4 | 3 | 2 |
| Aksesibilitas keyboard/VoiceOver | 15% | 4 | 4 | 3 |
| Biaya implementasi + konsistensi FROZEN | 10% | 4 | 4 | 2 |
| **Total** | 100% | **4.30** | **3.75** | **2.65** |

## Rekomendasi

**Arah A**, dengan pinjaman:
1. **Learn more** dari B → sheet referensi (bukan tab), `Esc` menutup, fokus kembali ke tombol asal.
2. **Toolbar Learner Mode toggle** dari C → saklar global, `aria-pressed`, default **off** untuk
   instalasi baru (Q6). Saat off: card + hint tersembunyi; tombol **Learn** header tetap ada.

**Konsekuensi yang diterima:**
- Card collapsed memakai satu baris permanen saat Learner Mode on; expert diminta mematikannya.
- Card expanded mendorong form; dibatasi 40% tinggi + scroll internal, dan tidak pernah overlay.
- Hint adalah banner inline, bukan toast/popover; tidak ada hint yang hilang karena waktu.
- Dismiss hint/card tidak menghapus warning; badge status + Diagnostics tetap sumber kebenaran.

## Perbandingan state kunci

| State | A | B | C |
|---|---|---|---|
| Learner Mode off | Card/hint hilang; Learn header tetap | Tab Learn hilang | Panel hilang |
| Hint dismissed | Baris hilang; chip `Hints (1)` di header | Badge di tab | Panel menampilkan digest |
| Card expanded saat inspector pendek | Scroll internal, CTA footer tetap terlihat | Scroll tab | Scroll panel |
| Node stale + warning | Satu hint stale + badge; detail di Diagnostics | idem | idem |
| Keyboard-only | Learn → card → form; Esc menutup | Tab Learn → card | Panel butuh shortcut global |
