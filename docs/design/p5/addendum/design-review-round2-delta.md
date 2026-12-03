# P5 addendum — Delta check round 2 (R2 caveats)

> **Reviewer:** reviewer independen §7 · **Tanggal:** 2026-12-04
> **Target:** `46921b8` di atas `c7c4fa0`; dibandingkan dengan `design-review-round2.md`.
> **Sifat:** delta-check singkat (bukan round 3 penuh), read-only, tanpa commit.

---

## Verdict

**PASS** — seluruh caveat R2-01…R2-05 sudah ditangani; tidak ada regresi pada J-01/J-02,
angka C1/C2, token, atau state evidence. Sisa caveat hanya batasan yang sudah didokumentasikan
(mock `alertdialog` tidak menahan Tab; native alert `[UI]` wajib menahannya) dan keputusan
eksternal Q-C1/Q-C5.

---

## Status R2-01 … R2-05

| ID | Status | Bukti delta |
|---|---|---|
| **R2-01** | **FIXED** | Playwright: Start → fokus awal `Cancel`; klik `Cancel` → fokus kembali ke tombol `Start`; Start → `Esc` → fokus kembali ke `Start`; Start → `Start challenge` → setelah load fokus di header panel (`⚑ Guided challenges…`). Implementasi: `requestStart(id, trigger)` menyimpan `startTrigger`; `closeStart(restore=true)` mengembalikan fokus; `confirmStart()` memakai `focusHeaderAfterLoad` → header setelah load (`prototype.html`). |
| **R2-02** | **FIXED** | Default join: `#joinInspector .banner` = **0**. Banner hanya muncul pada dirty (`Unapplied changes`), preview (`Preview only · nothing has run.`), applied (`Applied — run to update.`), dan run (`Run completed.`). `joinBanner()` mengembalikan string kosong untuk idle. |
| **R2-03** | **FIXED** | Klaim “hanya dua opsi” diganti: caption J-01 (`wireframes.html`) menyebut contract elements unchanged + blok example many-to-many di J-05; `design-review-round1-response.md` §R1-01 menyebut elemen kontrak sama dan example dipindah; `review-checklist.md` A-B7 menambahkan `key pairs` + catatan J-05. |
| **R2-04** | **FIXED** | `flow-copy.md` §3.7: prototipe **selalu** menampilkan dialog karena flow latihan selalu berisi konten; `[UI]` boleh melewati hanya bila flow benar-benar kosong; copy tidak lagi menjanjikan “boleh langsung” tanpa kualifikasi. |
| **R2-05** | **FIXED (documented)** | `a11y-keyboard.md` §2.5 menambahkan batasan mock (`role=alertdialog` tidak menahan Tab; native alert `[UI]` wajib menahan fokus dan mengembalikan ke pemicu). Footer prototipe juga mencantumkan “Mock alertdialog: native [UI] alert must trap Tab and restore focus.” |

---

## Regresi cepat

| Cek | Hasil |
|---|---|
| J-01/J-02 | `Key pairs` + `+ Add key pair` ada; footer `Preview join › Run › Apply`; `<b>NULL keys never match.</b>`; 0 `.banner`; 7 stats; inner 153/left 400. |
| C1 | 20.000 → 19.024; 976 duplikat; date NULL 6.394; num NULL 1.938; sum 849.040,38. |
| C2 | 400 kiri, 153 matched, 247 unmatched left, 27 right-only, 427 full. |
| Q1/token | GC-14 tetap netral; ukuran hanya 11/12/13/16/20; hex hanya blok token. |
| Runtime | 0 `pageerror` pada `prototype.html` (dan wireframes tetap dimuat tanpa error). |
| Scope | `46921b8` menyentuh 8 file, semuanya `docs/design/p5/addendum/` (artefak + round2 report/response); `git status` bersih; tidak ada FROZEN/TASKS/STATE/Sources/Tests. |

---

## Sisa caveat (bukan blocker)

1. **Mock alertdialog** di prototipe tidak menahan Tab; ini sudah didokumentasikan dan wajib
   dipenuhi native alert saat `[UI]` P5-006. Bukan kontrak produk.
2. **Viewer page** tetap lebih tinggi dari viewport 700 karena header dokumen; frame app
   1100×700 sendiri memiliki footer inspector di dalam frame. Sudah didokumentasikan di README.
3. **Q-C1** (fixture C3) dan **Q-C5** (urutan right/full) tetap keputusan eksternal untuk
   P5-006/P5-007; bukan caveat delta ini.

---

## Rekomendasi owner

**Siap owner visual sign-off: YA.** Verdict delta **PASS**; caveat R2-01…R2-05 sudah
diperbaiki/didokumentasikan. Owner dapat mencatat entri FROZEN addendum, lalu membuka card
`[UI]` P5-006/P5-007 dengan dua catatan eksternal: Q-C1 untuk dataset C3 dan Q-C5 untuk
urutan engine right/full. Tidak perlu round review tambahan.
