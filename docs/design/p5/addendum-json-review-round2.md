# P5 Addendum JSON — Independent Review Round 2 (delta)

> **Reviewer:** reviewer independen §7 (sesi berikutnya setelah round 1) · **Tanggal:**
> 2026-12-05 (Asia/Jakarta) · **Baseline review:** commit kerja setelah revisi round 1
> (belum di-commit; diff lokal terhadap `e804c92`).
> **Scope:** delta revisi terhadap temuan round 1 (`docs/design/p5/addendum-json-review-round1.md`,
> R1-01…R1-10) + regresi rubrik blocking A-B1…A-B10 pada artefak yang berubah.
> **Mode:** read-only terhadap laporan; artefak addendum direvisi oleh sesi kerja (bukan
> reviewer) dan direview ulang di sini. Tidak ada `git add`/commit.
> **Metode:** diff `<style>` byte-level; grep klaim vs engine; pengukuran headless Chrome
> (`--headless=new`) pada `wireframes.html` §JI-02 dan `prototype.html` (interaksi
> `pickFile`/`runPreview`/`pickFormat`/`nonFiniteDemo`/`runExport` dijalankan nyata dalam
> iframe, hasil diukur dari DOM).

---

## 1. Verdict

**PASS** — seluruh temuan round 1 tertutup (R1-01…R1-10); tidak ada regresi pada rubrik
blocking. Dua **open questions owner** (Q-J1/Q-J2) tetap terbuka sesuai desain rubrik —
bukan defect, dan keduanya hanya memilih antara copy yang sudah disiapkan.

| Severity | Terbuka | ID |
|---|---:|---|
| **blocking** | **0** | — |
| **major** | **0** | — |
| **minor** | **0** | — |
| open question owner | 2 | Q-J1 (encoding picker), Q-J2 (chip + note) |

Konsekuensi per rubrik §5: **reviewer merekomendasikan owner visual sign-off**; setelah
entri FROZEN addendum dibuat di `docs/design/FROZEN.md`, card `[UI]` JSON boleh dibuka
dengan bukti wajib §4 rubrik (AX tree native, snapshot light/dark, test chrome,
`verify.sh` hijau).

---

## 2. Status temuan round 1

| ID | Sev r1 | Status r2 | Bukti penutupan |
|---|---|---|---|
| R1-01 | blocking | **TERTUTUP** | Sample `event_id` kini `9223372036854775808…811` (> Int64 max …807) di JI-02 wireframes + prototype `JSON_ROWS`; chip/note menjadi `4 values beyond 64-bit kept as text` / `4 beyond 64-bit → text` — konsisten dengan 4 baris yang digambar. Kolom all-largeInteger → `string` + `json.numberOutOfRange` saja (tanpa `json.mixedTypes`), sesuai `JSONImport.inferType` (:409–411) dan `JSONContractTests.testJSONMixedTypesAndLargeIntegersStayStrings`; caption JI-02 kini menyitir kontrak itu. |
| R1-02 | blocking | **TERTUTUP** | Group `Decoding` di prototype kini `json-only hidden`. Ukur interaktif: varian CSV → Encoding ×1 (di Parsing), Date format ×1 (di Numbers & dates) — persis FROZEN W1, tanpa duplikasi; varian JSON → Structure ×1, Decoding ×1, Encoding ×1. |
| R1-03 | major | **TERTUTUP (terukur)** | Note peringatan pindah ke baris kedua sel nama kolom; kolom glyph ketiga grid FROZEN (16 px) kembali untuk ✓/⚠. Ukuran pasca-revisi: semua note **332×15 px satu baris** (sebelumnya 16×59–89 px). Grid `1fr 104px 16px` tidak diubah; diff CSS tetap nol. |
| R1-04 | major | **TERTUTUP** | Hint export kini "Cells that are null are written as JSON null. …" di json-copy §4.2, wireframes JE-01, dan prototype — selaras `JSONExport` (setiap sel null → null) dan baris kv `Null → JSON null`. Grep "Only recorded null tokens": nol. |
| R1-05 | major | **TERTUTUP** | CROP-JI2 memakai copy engine persis: `Unexpected value at array item 214` / `Every array item must be a JSON object.` (Formatting.swift:471–475); detail `invalidJSON` kini contoh `reason` JSONSerialization nyata ("The data couldn’t be read because it is in the wrong format.") dan dideklarasikan sebagai engine-reason di caption + deck. json-copy §2.8 baru menampung ketiga banner (title + detail) sehingga klaim "semua string rendered ada di deck" kembali benar. |
| R1-06 | major | **TERTUTUP** | Group `Decoding` + chip `shared` kini terdokumentasi: json-copy §2.0 (baru) + baris group di §2.3/§2.4; state-inventory §1 tree (`Decoding (JSON saja…)`, Parsing "termasuk Encoding"); README §6 tree. Ketiga sumber kini sepakat; varian CSV dinyatakan eksplisit tidak mengenal Decoding. |
| R1-07 | minor | **TERTUTUP** | Sel null JI-02 memakai badge FROZEN `⊘ NULL` (`.cell-null`, CSS sudah ada — tanpa CSS baru); prototype merender badge untuk sel `NULL` di varian JSON dan CSV (ukur: badge ter-render). |
| R1-08 | minor | **TERTUTUP** | json-copy §1 lifecycle kini menyebut JI-09 (dokumen tidak valid) dan JI-08 (malformed) — selaras state-inventory. |
| R1-09 | minor | **TERTUTUP** | JE-08 kini terpetakan ke bukti nyata: `data-ex-id="CROP-JE1"` pada banner demo non-finite prototype (diverifikasi ter-render saat toggle demo); traceability §6 menyebut lokasinya. Catatan penamaan ordinal-frame vs ID state ditambahkan di state-inventory §6. |
| R1-10 | minor | **TERTUTUP** | Meta demo `runExport` tidak lagi memanggil `announce()`; masuk elemen status visible `#p-demo-note`. Channel AX kini hanya copy UI English (diverifikasi: setelah runExport, `#announce` tetap berisi announcement non-finite yang sah). |

---

## 3. Regresi rubrik blocking (A-B1…A-B10) pasca-revisi

| ID | Hasil | Bukti ringkas |
|---|---|---|
| A-B1 | **PASS** | Diff `<style>` addendum vs `explore/wireframes.html` masih **1 baris kosong** (byte-level); tidak ada hex/font-size baru; revisi hanya memakai class CSS yang sudah ada (`.cell-null`, `.warn-mark`, `.hint`, `.ok-mark`) + inline style layout. |
| A-B2 | **PASS** | Wireframes tetap tidak menggambar ulang CSV; prototype CSV kini persis FROZEN (Encoding ×1, dates ×1 — terukur); JE-02b crop CSV tidak berubah. |
| A-B3 | **PASS** | Traceability §6 tetap lengkap; JE-08 kini menunjuk bukti yang benar-benar eksist. |
| A-B4 | **PASS** | Semua string rendered kini terpetakan: banner error = copy `Formatting.swift` persis; hint export null = perilaku `JSONExport`; contoh angka = kontrak `JSONContractTests`; deck §2.8 menampung banner; tidak ada string yatim (grep bersih). |
| A-B5 | **PASS** | Tidak ada kontrol baru; Structure tetap teks statis; glyph ✓/⚠ bukan kontrol. |
| A-B6 | **PASS** | `.hidden{display:none!important}` tetap; Decoding kini json-only (tidak ada stop CSV bocor ke varian JSON — terukur via label visible). |
| A-B7 | **PASS** | Angka JI-02 konsisten secara semantik dengan warning yang digambar (4 nilai > Int64; chip 4; tipe `text` tanpa mixedTypes). |
| A-B8 | **PASS** | Tidak ada klaim bukti native baru; a11y tetap "rencana". |
| A-B9 | **PASS** | Non-goals tetap terjaga; tidak ada entry point baru. |
| A-B10 | **PASS** | Announcement tidak berubah dan tetap verbatim di tiga artefak; channel AX prototype kini bersih (R1-10). |

Major A-M1…A-M5: semuanya PASS (A-M2 kini terukur lulus; A-M1 menguat lewat badge null +
hint export yang benar; A-M3/A-M4/A-M5 tidak tersentuh revisi).

---

## 4. Yang tidak diverifikasi round ini (batas)

- Bukti AX/keyboard/snapshot native tetap **belum ada** — memang bukan scope addendum;
  wajib dihasilkan saat card `[UI]` (rubrik §4, a11y §7).
- Fokus order dan perilaku segmented `←`/`→` diverifikasi sebatas pembacaan kode prototype
  + rencana a11y, bukan walkthrough native.
- Dark frame JI-03/JE-02 tidak diubah round ini; verifikasi pasangan token dark tetap
  mengandalkan frame yang ada.

## 5. Langkah berikutnya (keputusan owner)

1. Jawab Q-J1 (encoding picker: rekomendasi addendum = 3 opsi) dan Q-J2 (rekomendasi =
   chip counted + note per-kolom, keduanya).
2. Owner visual sign-off → entri FROZEN addendum di `docs/design/FROZEN.md` (dibuat S2/owner).
3. Baru buka card `[UI]` JSON dengan bukti wajib rubrik §4.

## 6. Hasil review (untuk tabel §5 rubrik)

| Round | File laporan | Hasil | Temuan terbuka |
|---|---|---|---|
| r1 | `docs/design/p5/addendum-json-review-round1.md` | FAIL (2B/4M/4m) | R1-01…R1-10 (semua tertutup di r2) |
| r2 | `docs/design/p5/addendum-json-review-round2.md` | **PASS** | — (Q-J1/Q-J2 menunggu owner) |
