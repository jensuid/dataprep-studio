# P5 Addendum JSON — Independent Review Round 1

> **Reviewer:** reviewer independen §7 (sesi terpisah, sesuai rubrik
> `docs/design/p5/addendum-json/review-checklist.md`) · **Tanggal:** 2026-12-05 (Asia/Jakarta)
> · **Baseline review:** commit `e804c92`.
> **Scope:** seluruh artefak `docs/design/p5/addendum-json/` (README, json-copy,
> state-inventory, wireframes, prototype, a11y-keyboard, review-checklist) terhadap rubrik
> A-B1…A-B10 + A-M1…A-M5; kontrak `docs/phase-5/p5-008-json.md` (DONE 2026-12-04,
> schema v6, 517/517), `Sources/DataEngine/JSONImport.swift`, `JSONExport.swift`,
> `JSONKeyOrder.swift`, `DataEngineModels.swift`, `Sources/ExploreUI/Formatting.swift`,
> dan FROZEN `docs/design/explore/wireframes.html`.
> **Mode:** read-only. Tidak ada artefak addendum, `Sources/`, `Tests/`, atau `FROZEN.md`
> yang diubah. Tidak ada `git add`/commit.
> **Metode:** pembacaan artefak + diff `<style>` addendum vs explore (python, byte-level);
> grep klaim vs engine; pengukuran layout headless Chrome (`--headless=new`, Chrome,
> viewport iframe 1500 px) pada `wireframes.html` §JI-02 — metode yang sama dengan
> design-review-round4. Tidak ada klaim screenshot/estetika subjektif.
> **Status FROZEN:** tidak ada. Review ini tidak menutup FROZEN; itu keputusan owner.

---

## 1. Verdict

**FAIL (round 1)** — ditemukan **2 blocking** dan **4 major**. Substansi arah desain
(addendum tanpa redesign, CSV-only disembunyikan dari DOM, tanpa kontrol palsu, tanpa token
baru) **benar dan disiplinnya terjaga**, tetapi rubrik A-B2 dan A-B7 dilanggar pada bukti
yang digambar, dan dua string copy kontradiktif terhadap perilaku engine teruji.

| Severity | Terbuka | ID |
|---|---:|---|
| **blocking** | **2** | R1-01 (A-B7), R1-02 (A-B2) |
| **major** | **4** | R1-03 (A-M2), R1-04 (A-B4/A-M1), R1-05 (A-B4/JI9), R1-06 (drift antar-artefak) |
| **minor** | **4** | R1-07, R1-08, R1-09, R1-10 |

Konsekuensi per rubrik §5: **owner visual sign-off tidak boleh diberikan; card `[UI]` JSON
tetap tidak boleh dibuka** sampai blocking tertutup dan major dinilai ulang. Q-J1/Q-J2
tetap open questions owner (bukan defect).

---

## 2. Hasil rubrik — blocking (A-B1…A-B10)

| ID | Cek | Hasil | Bukti |
|---|---|---|---|
| A-B1 | Token/warna/ukuran baru; CSS identik; sheet 920×668 / 720×660 | **PASS** | Diff `<style>` addendum vs `explore/wireframes.html` = **1 baris kosong** saja (byte-level). Tidak ada hex/rgba baru di body kedua HTML; `font-size` body hanya 11/12/13 px; `.frame.sheet-frame` 920 px, `.frame.narrow` 720 px. `.btn.disabled` di CSS adalah warisan FROZEN, bukan atribut yang dipakai. |
| A-B2 | Varian CSV/TSV tidak berubah | **PASS di wireframes / FAIL di prototype → R1-02** | Wireframes tidak menggambar ulang CSV (semua state CSV = reference FROZEN, sesuai state-inventory §6). Prototype justru **menambah** group "Decoding" yang selalu tampil sehingga varian CSV menampilkan Encoding & Date format/Locale **dua kali** (lihat R1-02). |
| A-B3 | Setiap state punya trigger nyata + bukti | **PASS** (dengan catatan penamaan, R1-09) | state-inventory §2–§3 + traceability §6 lengkap; semua state JI/JE punya frame, crop, prototype, atau reference FROZEN eksplisit. |
| A-B4 | Copy sesuai perilaku engine nyata | **FAIL parsial → R1-04, R1-05** | Mayoritas string terpetakan: encoding honour `config.encoding` (JSONImport.swift:90–99, RFC 8259) ✓; key order scanner ✓; nested single case ✓; dates all-values-parse ✓; non-finite → `invalidOperation` ✓; top-level array ✓; title `invalidJSON`/`jsonTopLevelNotArray` persis Formatting.swift:459–469 ✓. Dua string tidak terpetakan (R1-04, R1-05). |
| A-B5 | Tidak ada kontrol palsu | **PASS** | Structure group = teks statis + banner (tanpa picker/radio); JSON export hanya segmented format + blok semantik; tidak ada kontrol nested policy di mana pun; `grep disabled` hanya definisi class CSS FROZEN. |
| A-B6 | Section disembunyikan dari DOM, bukan disabled | **PASS** | Prototype memakai `.hidden{display:none!important}` (prototype.html:554) — elemen display:none tidak menerima fokus dan tidak masuk AX tree; tidak ada atribut `disabled`; fokus order a11y §2.1/§2.2 tidak memuat stop CSV. |
| A-B7 | Angka dari data nyata / example state; report konsisten dengan sample | **FAIL → R1-01** | Frame ditandai example state (escape hatch terpenuhi), tetapi angka **tidak konsisten secara semantik** dengan warning yang digambarkan: nilai `event_id` sample berada **di dalam** rentang Int64. |
| A-B8 | Tidak ada klaim bukti native | **PASS** | Grep "PASS/bukti native/lulus" pada *.md: tidak ada klaim; a11y-keyboard.md eksplisit "rencana, bukan bukti native"; bukti dijadwalkan saat card `[UI]` (§7). |
| A-B9 | Non-goals dijaga | **PASS** | "JSON Lines"/streaming/schema v7/menu/drag-drop/toolbar hanya muncul sebagai non-goal atau alternatif yang ditolak (README §5, state-inventory §5, checklist JI9/JE5). Tidak ada entry point baru di wireframes/prototype. |
| A-B10 | Announcement & label AX sesuai §4–§5 | **PASS** | String announcement prototype (`announce(...)` pada pickFile/pickFormat) **verbatim** identik dengan json-copy.md §5 dan a11y-keyboard.md §5; perubahan format tidak diam-diam; label/value §4 konsisten. |

## 3. Hasil rubrik — major (A-M1…A-M5)

| ID | Cek | Hasil |
|---|---|---|
| A-M1 | Hint/copy mencegah salah paham null/`""`/nested | **PASS dengan temuan** — banner info null (JI3) dan hint nested kuat; namun R1-04 (hint export salah semantik) dan R1-07 (null digambar sebagai teks `NULL`) melemahkannya. |
| A-M2 | Note per-kolom tidak meluap; tetap terbaca | **FAIL (terukur) → R1-03.** |
| A-M3 | Format switch tidak merusak draft/preview | **PASS** — json-copy §1: discard lewat jalur FROZEN, "tidak ada jalur baru"; prototype mengembalikan sample ke empty state saat ganti file. |
| A-M4 | Destination `.json` + overwrite copy konsisten guard engine | **PASS** — default `<base>_clean.json` (JE-05), destination yang sudah diketik tidak ditimpa diam-diam; guard dirujuk FROZEN W7a/W7b/W7c; engine `exportJSON` reuse guard (p5-008-json.md §1). |
| A-M5 | Prototype jujur | **PASS** — jalur yang tidak didemokan diberi label eksplisit ("demo: … error path JE-08"; `runExport` menyatakan guard FROZEN tidak didemokan ulang). Catatan kecil R1-10. |

---

## 4. Temuan

### R1-01 · **blocking** (A-B7) — Sample `event_id` tidak berada di luar Int64; report tidak konsisten dengan sample yang digambar

`wireframes.html` §JI-02 dan `prototype.html` (`JSON_ROWS`) memakai nilai
`9007199254740993 … 9007199254740996` (= 2⁵³+1 … 2⁵³+4) untuk kolom yang dilaporkan
`3 beyond 64-bit → text` + chip `3 values beyond 64-bit kept as text`. Batas Int64 adalah
9.223.372.036.854.775.807 (≈9,22×10¹⁸); keempat nilai contoh (≈9×10¹⁵) **masih dalam
Int64**, sehingga menurut kontrak engine (p5-008-json.md §2: integer → `integer`) kolom itu
akan di-infer `integer` **tanpa** `json.numberOutOfRange`. Frame menggambarkan warning yang
justru tidak akan terjadi pada data yang digambar. (Angka 2⁵³ kelihatannya tertukar dengan
batas presisi Double/JS, bukan batas Int64 engine.)

Dua ketidakkonsistenan: (a) nilai contoh tidak mengekserisise warning yang diilustrasikan;
(b) chip menyebut **3** nilai sementara keempat baris visible memakai magnitude yang sama.

**Perbaikan:** ganti nilai contoh menjadi benar-benar > Int64 (mis.
`9223372036854775808`, `9223372036854775809`, …) dan selaraskan count chip dengan sample.
Trivial, tetapi wajib: frame inilah bukti JI-06 dan acuan copy `3 beyond 64-bit → text`.

### R1-02 · **blocking** (A-B2) — Prototype: varian CSV/TSV baseline tidak persis FROZEN; field duplikat

Group `Decoding` (chip `shared`) di `prototype.html` (±baris 655) **tidak punya class
`csv-only`/`json-only`** sehingga selalu tampil. Pada varian CSV/TSV pengguna melihat:

- `Encoding` di dalam group **Parsing** (FROZEN W1) **dan** di dalam **Decoding**;
- `Date format` + `Locale` di dalam group **Numbers & dates** (FROZEN W1) **dan** di dalam
  **Decoding**.

FROZEN W1 menaruh Encoding di Parsing dan Date format/Locale di Numbers & dates — tidak ada
group Decoding. Akibatnya baseline CSV di prototype (a) berubah vs FROZEN (melanggar
JI-01/JE-01 "persis FROZEN" dan A-B2), dan (b) menampilkan kontrol duplikat — bertentangan
dengan disiplin anti-kontrol-palsu/duplikat yang jadi alasan JI2/JI6. Varian JSON sendiri
benar (hanya Decoding tampil), tapi jalur CSV adalah jalur regresi.

**Perbaikan:** jadikan group Decoding `json-only`, atau restrukturisasi kedua varian secara
eksplisit sebagai keputusan addendum (dengan update state-inventory/copy deck) — jangan
keduanya sekaligus seperti sekarang.

### R1-03 · **major** (A-M2, terukur) — Note peringatan per-kolom meluap: dirender dalam kolom 16 px

json-copy §2.7 menempatkan note (`nested → JSON text`, `3 beyond 64-bit → text`,
`mixed kinds → text`) di kolom note tabel Column types, dengan klaim "Tabel Column types
memakai grid FROZEN". Grid FROZEN adalah `grid-template-columns: 1fr 104px 16px`
(explore/wireframes.html:425) yang kolom ketiganya dirancang untuk glyph `✓` (`.ok-mark`).
Addendum mengisi kolom 16 px itu dengan teks panjang tanpa ellipsis/white-space handling.

Pengukuran headless Chrome pada `wireframes.html` §JI-02:

```text
ISO-8601               box=16×30   (scrollW 26)
nested → JSON text     box=16×59   (scrollW 36)
3 beyond 64-bit → text box=16×89   (scrollW 39)
```

Note terbungkus menjadi sliver vertikal selebar 16 px setinggi 59–89 px — tidak terbaca,
dan baris tabel ikut meregang. A-M2 secara eksplisit memeriksa "tidak meluap … dan tetap
terbaca": **FAIL terukur**. Memperbaikinya memerlukan keputusan desain nyata (lebarkan
kolom = delta layout yang harus dideklarasikan; atau pindahkan note ke bawah nama kolom /
baris kedua; atau pola lain) — bukan sekadar edit copy. Klaim "grid FROZEN tidak berubah"
dan "note per-kolom" saat ini saling bertentangan.

### R1-04 · **major** (A-B4, A-M1) — Hint export JSON kontradiktif terhadap engine: "Only recorded null tokens become JSON null"

String ini muncul di json-copy.md §4.2, wireframes §JE-01, dan prototype. Engine
(JSONExport.swift:137–179; p5-008-json.md §1) menulis **setiap sel null** sebagai JSON null
— bukan hanya sel yang berasal dari null token. "Recorded null tokens" adalah kosakata
import CSV (`missingValueTokens`); untuk dataset sumber JSON tidak ada token, dan untuk
dataset sumber CSV token sudah menjadi sel null sejak import. Sebagaimana tertulis, hint
menyiratkan string `"NA"` bisa menjadi JSON null bila `NA` tercatat sebagai token — yang
tidak benar — dan berlawanan dengan baris kv di blok yang sama (`Null → JSON null`).

**Perbaikan:** reformulasi, mis. "Cells that are null are written as JSON null. An empty
string stays `\"\"`." lalu selaraskan di ketiga artefak.

### R1-05 · **major** (A-B4, JI9) — Banner `jsonRowNotObject` memakai judul yang tidak ada di engine; klaim provenance CROP-JI2 salah untuk banner pertama

CROP-JI2 menggambar banner fail-policy: **"Row 214 is not a JSON object."** + detail
"Every array item must be a JSON object. No dataset was created (fail policy)." Engine
(Formatting.swift:471–475) merender judul **"Unexpected value at array item N"** dengan
detail "Every array item must be a JSON object." — judul addendum adalah parafrasa baru,
padahal JI9/A-B4 mensyaratkan copy yang sudah terlandi. Caption CROP-JI2 menyatakan "Copy
ketiga banner sudah ada di Formatting.swift" — benar untuk banner 2–3, **salah untuk
banner 1**. Selain itu detail banner `invalidJSON` digambar "The file could not be parsed.
Choose a different file or fix the source." sementara engine menampilkan
`reason` dari JSONSerialization (`localizedDescription`) — string design-side ini tidak
dideklarasikan sebagai placeholder. json-copy.md tidak memuat string banner malformed
sama sekali (gap deck), padahal deck mengklaim "Semua string di sini adalah yang
dirender".

**Perbaikan:** pakai judul engine persis; deklarasikan detail `invalidJSON` sebagai
engine-reason; tambahkan string banner malformed ke copy deck atau tandai sebagai keputusan
copy baru yang butuh persetujuan.

### R1-06 · **major** (drift antar-artefak) — Group "Decoding" + chip "shared" adalah chrome/copy baru yang tidak didokumentasikan

Wireframes §JI-01 dan prototype merender group baru berjudul **"Decoding"** dengan chip
**"shared"** (Encoding + Date format + Locale digabung). Tiga artefak lain tidak
mengenalnya: json-copy.md §2.3–§2.4 mencantumkan `Encoding` dan `Date format`/`Locale`
sebagai field FROZEN terpisah tanpa judul group; state-inventory §1 memetakan "Encoding
(tetap)" dan "Numbers & dates → Dates saja" sebagai baris terpisah; README §6 sama. Padahal
json-copy.md menegaskan "Semua string di sini adalah yang dirender" — `Decoding` dan
`shared` adalah string rendered yang tidak ada di deck. Keputusan menggabungkan group
mungkin sah (group Parsing FROZEN hilang untuk JSON, Encoding perlu rumah), tetapi harus
menjadi keputusan yang tercatat di satu tempat kebenaran, bukan hanya implisit di HTML.

**Perbaikan:** pilih satu struktur (group Decoding eksplisit vs field FROZEN di tempat
semula), lalu selaraskan state-inventory §1, README §6, json-copy §2.3–2.4, dan a11y §2.1
(sekarang kebetulan konsisten dengan Decoding).

### R1-07 · **minor** — Sel null digambar sebagai teks `NULL`, bukan badge FROZEN `⊘ NULL`

CSS `.cell-null` sudah terbawa (identik FROZEN) tetapi tidak pernah dipakai: sample JI-02
dan prototype (varian JSON **dan** CSV) merender null sebagai `<td class="mono">NULL</td>`.
Dalam konvensi FROZEN, `⊘ NULL` adalah badge null; teks polos `NULL` ambigu dengan string
literal `"NULL"` — persis makna yang dibedakan banner info JI3 ("the text NA stays NA").
Gunakan badge FROZEN agar sample mendukung, bukan menyalahi, copy null.

### R1-08 · **minor** — ID state di lifecycle json-copy.md bergeser satu

json-copy.md §1 menulis "Banner error (JI-08, copy ada)" untuk dokumen tidak valid dan
"Banner error malformed (JI-07)"; state-inventory mendefinisikan JI-08 = malformed policy
dan JI-09 = dokumen tidak valid. Referensi melenceng satu nomor.

### R1-09 · **minor** — Penamaan bukti: "CROP-JE1" tidak eksist; ordinal frame bertabrakan dengan ID state

Traceability §6 menjadikan "CROP-JE1" bukti JE-08, tetapi tidak ada elemen/panel bernama
CROP-JE1 di wireframes maupun prototype — buktinya sesungguhnya banner demo inline
`p-exp-nonfinite` (prototype, "error path JE-08"). Selain itu, ordinal section wireframes
(JI-01/JI-02/JI-03) tidak identik dengan ID state (state JI-01 = CSV baseline FROZEN;
frame "JI-01" = state JI-02) — tabel traceability menyelesaikannya, tetapi label yang
sama-berbeda-makna mengundau salah baca reviewer/implementer berikutnya. Beri nama frame
berbeda (mis. F-JI-1) atau tambahkan disambiguasi.

### R1-10 · **minor** — Announcement demo berbahasa Indonesia ikut masuk channel AX prototype

`runExport()` memanggil `announce('Demo selesai di sini: guard destination, …')` — meta
demo tercampur ke channel announcement yang di §5 harus berisi copy UI English saja.
Jujur (A-M5 ✓) tetapi sebaiknya meta demo keluar dari channel announce (mis. elemen
status terpisah).

---

## 5. Yang sudah kuat (dipertahankan)

- Disiplin token: diff CSS byte-level hampir sempurna; tidak ada warna/ukuran baru.
- State inventory + traceability: tidak ada state tanpa bukti; state FROZEN dirujuk, bukan
  digambar ulang (kecuali regression R1-02 di prototype).
- Tanpa kontrol palsu (A-B5) dan penyembunyian DOM yang benar (A-B6).
- Announcement konsisten tri-artefak (A-B10).
- Keterbukaan prototype (A-M5) dan penandaan angka sebagai data desain (caption JI-02).

## 6. Langkah yang diusulkan ke owner

1. Tutup R1-01 dan R1-02 (blocking; keduanya perubahan kecil tapi mengubah bukti).
2. Putuskan R1-03 (keputusan layout note per-kolom) dan R1-06 (struktur group Encoding/
   Dates) sebagai pasangan keputusan — keduanya saling terkait di kolom form.
3. Perbaiki copy R1-04/R1-05 di json-copy.md + wireframes + prototype sekaligus.
4. Setelah revisi: review round 2 (delta) sebelum owner sign-off; entri FROZEN addendum
   dan pembukaan card `[UI]` tetap menunggu hasil itu.

## 7. Hasil review (untuk tabel §5 rubrik)

| Round | File laporan | Hasil | Temuan terbuka |
|---|---|---|---|
| r1 | `docs/design/p5/addendum-json-review-round1.md` | **FAIL** (2 blocking, 4 major, 4 minor) | R1-01…R1-10 |
