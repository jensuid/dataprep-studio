# P5 addendum JSON — Review checklist, decisions & owner sign-off

> **Card:** `TASK-P5-008-UI-DESIGN` · **Status: DRAFT — BUKAN FROZEN.**
> Reviewer independen (§7) memakai dokumen ini sebagai rubrik. Tulis temuan di file review
> terpisah pada sesi berikutnya (S2/S6), **jangan edit artefak addendum**. Owner visual
> sign-off → entri FROZEN addendum dibuat S2/owner di `docs/design/FROZEN.md`; addendum ini
> tidak mengklaim FROZEN.

---

## 1. Keputusan yang diminta direview

### 1.1 Import JSON (JI1–JI9)

| # | Keputusan | Alasan | Alternatif yang ditolak |
|---|---|---|---|
| JI1 | Format mengikuti **ekstensi file**; tanpa dropdown format manual | Konsisten deteksi TSV; format = properti file; mismatch tetap tertangani engine | Dropdown CSV/TSV/JSON manual (redundan, bisa lepas dari file nyata) |
| JI2 | Section CSV-only **disembunyikan dari DOM** (parsing, numbers, missing values) | Engine mendokumentasikan field itu diabaikan untuk JSON; kontrol tanpa efek = kebohongan UI | Disabled/collapsed (fokus mati, DOM berisik, kesan "ada yang rusak") |
| JI3 | Missing values → **banner info tetap** tentang null/`""` di JSON | DEC-BRIEF-22; mencegah salah paham null tokens "hilang" | Menyembunyikan tanpa penjelasan (pengguna mencari field yang dikenal) |
| JI4 | Encoding **tetap picker** UTF-8/16/32 | Engine honour `config.encoding`; RFC 8259; Q-J1 | UTF-8 saja (membatasi engine tanpa alasan UI) |
| JI5 | Dates tetap (format + locale) dengan hint all-values-parse | `dateFormats` otoritatif untuk JSON; inferensi konservatif | Menyembunyikan dates (menghilangkan kontrol yang benar-benar berlaku) |
| JI6 | Nested policy = **copy statis**, tanpa kontrol | `NestedValuePolicy` satu case (`compactJSONString`); picker satu opsi = kontrol palsu | Picker disabled (dompet DOM), radio tunggal (menyarankan pilihan) |
| JI7 | Warning JSON = **note per-kolom + chip counted**, tanpa banner kind baru | Report/issues FROZEN sudah counted & bounded; pola quarantine/skip | Banner baru per warning (berisik; mengubah pola report FROZEN) |
| JI8 | Malformed rows tidak berubah + hint "array items that are not objects" | Polisi shared, objek beda | Radio terpisah khusus JSON (duplikasi kontrol) |
| JI9 | Error dokumen memakai copy `Formatting.swift` yang sudah ada | Sudah terlandi dan teruji | Menulis ulang copy (drift) |

### 1.2 Export JSON (JE1–JE5)

| # | Keputusan | Alasan | Alternatif yang ditolak |
|---|---|---|---|
| JE1 | Segmented `CSV · JSON` menggantikan chip statis di section Format; CSV default | Section sudah ada; satu kontrol baru saja | Sheet export terpisah untuk JSON (duplikasi), menu export baru (jalur I/O kedua) |
| JE2 | JSON **tanpa opsi** — semantik tetap sebagai copy | DEC-BRIEF-22 menetapkan semantik; opsi = kontrak engine baru | Picker null-repr/date-format untuk JSON (kontrak baru, schema drift) |
| JE3 | Destination default berganti ekstensi `.json` | Mencegah `.csv` berisi JSON | Ekstensi tetap `.csv` (salah nama file) |
| JE4 | Overwrite/source-protection/artifact **tidak berubah** (referensi FROZEN) | Guard engine dipakai bersama; tidak ada polisi baru | Konfirmasi terpisah khusus JSON (duplikasi) |
| JE5 | Tidak ada entry point JSON lain (menu/drag-drop/toolbar) | Import/export sheet = satu-satunya jalur I/O FROZEN | Drag-drop `.json` ke sidebar (scope baru) |

### 1.3 Open questions untuk owner (Q-J1/Q-J2) — **diputuskan DEC-BRIEF-24, keduanya Opsi A**

| # | Pertanyaan | Keputusan (DEC-BRIEF-24, 2026-12-05) |
|---|---|---|
| Q-J1 | Encoding JSON: 3 opsi vs UTF-8 saja | **3 opsi** (engine-support nyata; salah pilih gagal clean) |
| Q-J2 | Chip report nested + note per-kolom, atau salah satu | **Keduanya** (counted + lokasi + akibat) |

---

## 2. Blocking — reviewer harus FAIL bila salah satu

| ID | Cek | Cara membuktikan |
|---|---|---|
| A-B1 | **Tidak ada token/warna/ukuran baru**; sheet memakai CSS identik `docs/design/explore/wireframes.html`; ukuran sheet tetap 920×668 / 720×660 | Diff `<style>` addendum vs explore; cari hex/rgba/font-size di luar set FROZEN (11/12/13/16; 18/20 hanya judul dokumen HTML) |
| A-B2 | **Varian CSV/TSV tidak berubah** — tidak ada frame yang menggambar ulang sheet CSV; state CSV dirujuk FROZEN | Cek `state-inventory.md` §6: JI-01/JE-01/JI-10/JI-11/JE-06/07/09/12 bertanda reference; diff markup frame vs W1/W2/W7 hanya konten JSON |
| A-B3 | Setiap state yang diklaim punya **trigger nyata + bukti** (frame/crop/prototype/reference FROZEN) | Cocokkan `state-inventory.md` §2–§3 dengan frame JI-01…JI-03, JE-01…JE-02, crop |
| A-B4 | Copy sesuai **perilaku engine nyata** — tidak ada klaim yang belum diimplementasikan | Bandingkan `json-copy.md` dengan `docs/phase-5/p5-008-json.md` §1–§2 dan `Sources/DataEngine/JSONImport.swift`/`JSONExport.swift`; setiap string harus bisa dipetakan ke perilaku teruji (517/517) |
| A-B5 | **Tidak ada kontrol palsu**: tidak ada picker/radio untuk nested policy; tidak ada opsi JSON export di luar format selector | Inspeksi wireframes/prototype: Structure group hanya teks; JSON values hanya kv + hint |
| A-B6 | **Tidak ada fokus ke field yang disembunyikan**; section disembunyikan dari DOM, bukan disabled | Prototype: Tab melalui varian JSON; hitung stop vs §2 a11y; cari `disabled` pada section CSV di varian JSON |
| A-B7 | **Angka di frame berasal dari fixture/data nyata** atau ditandai example state (C4); report memakai angka konsisten dengan sample yang digambar | Hitung konsistensi angka di JI-02 (rows loaded/not loaded, counts chip) vs tabel sample |
| A-B8 | **Tidak ada klaim bukti native**: addendum tidak mengaku AX/keyboard/snapshot sudah lulus | Cari kata "PASS/bukti native" pada artefak — hanya boleh muncul sebagai kewajiban `[UI]` |
| A-B9 | Non-goals dijaga: tidak ada JSON Lines/streaming/nested relational/schema v7/entry point baru di artefak | Grep artefak untuk "JSON Lines" (hanya sebagai non-goal), "schema v7", menu/drag-drop |
| A-B10 | Announcement & label AX sesuai §4–§5 a11y; perubahan format tidak diam-diam | `a11y-keyboard.md` §4–§5 vs prototype behavior |

---

## 3. Major — reviewer menilai bobot

| ID | Cek |
|---|---|
| A-M1 | Hint/copy cukup untuk mencegah salah paham null/`""`/nested tanpa membuka dokumentasi |
| A-M2 | Note per-kolom tidak meluap pada nama kolom panjang (ellipsis FROZEN) dan tetap terbaca |
| A-M3 | Format switch tidak merusak draft/preview yang sedang berjalan (jalur discard FROZEN dirujuk) |
| A-M4 | Destination `.json` + overwrite copy konsisten dengan guard engine (folder/source/existing) |
| A-M5 | Prototype jujur: interaksi yang belum ada di kode diberi label sebagai desain, bukan simulasi hasil engine palsu |

---

## 4. Bukti yang wajib saat card `[UI]` JSON menyusul

- AX tree native kedua sheet varian JSON + snapshot PNG light/dark (daftar minimum di
  `a11y-keyboard.md` §7).
- Regression varian CSV: snapshot FROZEN lama tetap pembanding; diff nol.
- Test chrome: format detection ekstensi, section visibility per format, destination
  ekstensi, announcement, focus order tanpa stop kosong.
- `verify.sh` hijau (baseline 517/517 + test chrome baru).

---

## 5. Hasil review (diisi reviewer, sesi terpisah)

| Round | File laporan | Hasil | Temuan terbuka |
|---|---|---|---|
| r1 | *(belum ada)* | — | — |

Owner visual sign-off + entri FROZEN addendum: **belum**. Card `[UI]` JSON **belum boleh
dibuka**.
