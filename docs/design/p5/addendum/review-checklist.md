# P5 addendum — Review checklist, decisions & owner sign-off

> **Card:** `TASK-P5-DESIGN-2` · **Status: DRAFT — BUKAN FROZEN.**
> Reviewer independen (§7) memakai dokumen ini sebagai rubrik. Tulis temuan di file review
> terpisah pada sesi berikutnya (S2), **jangan edit artefak addendum**. Owner visual sign-off →
> entri FROZEN addendum dibuat S2/owner di `docs/design/FROZEN.md`; addendum ini tidak
> mengklaim FROZEN.

---

## 1. Keputusan yang diminta direview

### 1.1 Guided Challenges (G1–G14)

| # | Keputusan | Alasan | Alternatif yang ditolak |
|---|---|---|---|
| G1 | Panel = **bottom tray in-flow**, collapsed 32 px, expanded ≤40%, bukan overlay/modal | FROZEN P5-D4; 1100×700; workspace tetap terlihat | Drawer kanan (menutupi inspector), modal/sheet (memblokir), tab keempat (jauh dari flow) |
| G2 | Entry = flag 24×24 di header **Flow Outline** + menu `Learn ▸ Guided challenges…` (`⌘⇧G`) | Toolbar 1100×700 sudah penuh; entry tetap saat sidebar collapse lewat menu | Ikon toolbar (risiko overflow), panel otomatis (mengganggu) |
| G3 | Start/Reset mengganti flow sebagai **satu langkah undo**, dengan dialog `Replace the current flow?` (CROP-GC19) bila ada konten | Mencegah data-loss; P4 undo tersedia | Dokumen/sesi terpisah (lebih besar; P5-006), replace tanpa konfirmasi (berisiko) |
| G4 | Validator = **output-only**, target node non-input terpilih/terminal | Spek §7.3; tidak menilai klik | Graph/operation history (melanggar spesifikasi), hanya cek jumlah baris (terlalu lemah) |
| G5 | Snapshot epoch; hasil berubah → `Check again`, bukan pass/fail | Kejujuran correctness | Pass berdasarkan hasil lama (false positive) |
| G6 | 3 hints/challenge, progressive, session-only, tanpa timer | Spek §7.3; anti-kebisingan | Hint otomatis saat gagal (mengganggu), hint tak terbatas (bocor jawaban) |
| G7 | State minimum + load error/result changed/collapsed/reset | Kejujuran state; requirement card | Hanya happy path (tidak cukup) |
| G8 | Empty state = 3 baris ringkas, bukan kartu besar | 1100×700; cepat dipindai | Grid kartu besar (memakan tinggi panel) |
| G9 | Panel tidak memblokir config/run; hanya tombol Check yang sibuk | “tidak memblokir mode normal” | Disable seluruh workspace saat check (memblokir) |
| G10 | `Check result` disabled dengan alasan spesifik (no result/stale/input/multiple terminal) | Mencegah check salah target | Check tombol selalu aktif (membingungkan) |
| G11 | Challenge 3 memakai dataset **pending** yang ditandai jujur | Tidak ada monthly expenses di Phase 0 | Mengarang “Phase 0” (melanggar C4/honesty) |
| G12 | Progres session-only; Learner Mode independen | Q6/Q7 FROZEN; challenge bukan pelajaran wajib | Progress project/cloud (di luar scope) |
| G13 | Reset/Start memakai alert user-invoked (native di `[UI]`; mock `alertdialog` di prototipe), bukan overlay panel | Pattern FROZEN untuk aksi destruktif | Inline “Reset?”/“Start?” (state tambahan; salah klik) |
| G14 | Copy English, tanpa emoji/confetti | FROZEN D17; tenang | Copy Indonesia (tidak konsisten), animasi selebrasi (tidak perlu) |
| G15 | Header `Change` mengembalikan ke empty tanpa menutup panel; progress dihapus, flow tetap | Menghindari jebakan satu challenge; non-blocking | Menu tersembunyi/close-reopen (tidak ditemukan) |

### 1.2 Join selector (J1–J8)

| # | Keputusan | Alasan | Alternatif yang ditolak |
|---|---|---|---|
| J1 | Segmented 4 opsi `Inner / Left / Right / Full`, tinggi 24 | Konsisten FROZEN; muat 280 px | Menu dropdown (satu klik lebih), radio list (memakan tinggi) |
| J2 | `Inner`/`Left` **tidak berubah** (label, copy, stats, footer) | Requirement card | Menambah copy “keeps all rows” untuk left (mengubah FROZEN) |
| J3 | `Right`/`Full` menambah satu baris semantik + nullability; `Full` = full outer | Menjelaskan akibat tanpa jargon | Hanya ganti label (pengguna tidak tahu NULL) |
| J4 | Right/full memakai 8 stats (`Matched left/right`), inner/left 7 stats | Menampilkan kedua sisi; inner/left tetap | Menambah `matchedPairs` field engine (tidak perlu) |
| J5 | `Matched right` diturunkan (`rightRows − unmatchedRightRows`) | Exact dari counter yang ada; tidak ada kontrak baru | Menambah `JoinDiagnostics.matchedRightRows` (bisa, tapi tidak perlu) |
| J6 | Output label `all right`/`both sides`; formula teks tanpa angka palsu | Mencegah salah tafsir output | Venn diagram (menyesatkan untuk duplicate keys) |
| J7 | Kind change = draft staged; no auto-run | FROZEN W2; biaya join | Auto-preview (mahal/berisiko) |
| J8 | Schema v5 hanya catatan; migrasi/backup di P5-007 | Sesi terpisah §S5 | Addendum mendefinisikan migrasi (di luar mode desain) |

---

## 2. Blocking — reviewer harus FAIL bila salah satu

| ID | Cek | Cara membuktikan |
|---|---|---|
| A-B1 | **Tidak ada token/warna/ukuran baru**; hanya ukuran tipografi FROZEN 11/12/13/16 (20 hanya judul dokumen HTML); Q1 tetap netral (tidak ada warna/ikon Aggregate/Unpivot proposal) | Bandingkan CSS/HTML dengan `tokens.md`; cari hex/rgba di luar blok token; cari `font-size:` selain 11/12/13/16/20; cari `--prop-`/slate/plum; node reshape harus bar `text-secondary` + label |
| A-B2 | Panel **in-flow**, bukan modal/overlay, tidak menutupi Apply/Preview/Run di 1100×700; collapsed 32 px | Buka GC-01/GC-11 + prototype; cek `position`, `z-index`, `accessibilityViewIsModal` (tidak ada), footer inspector terlihat |
| A-B3 | **Tidak ada focus trap**; Tab keluar panel; `Esc` hanya menutup saat fokus di dalam; fokus tidak berpindah diam-diam saat check selesai | `a11y-keyboard.md` §2–§3 + prototype keyboard walkthrough |
| A-B4 | State wajib **empty/loading/running/passed/not-yet/cancelled** semuanya punya trigger nyata + bukti | Cocokkan `state-inventory.md` §2–§3 dengan frame/crop GC-01…GC-14 |
| A-B5 | Validator **output-only**, bukan klik/urutan node; target jelas; epoch handling | `challenge-content.md` §1, §2.3/§3.2/§4.2; tidak ada check yang membaca `NodeKind`/riwayat |
| A-B6 | Angka C1/C2 **dapat dihitung ulang** dari fixture Phase 0; C3 ditandai pending/design data | Hitung ulang `dirty.csv` (19.024, 6.394, 1.938, 849.040,38) dan C2 (400/153/247/27); cari klaim “Phase 0” untuk C3 |
| A-B7 | `Inner`/`Left` **tidak berubah** — label, copy, 7 stats, footer, key pairs, missing-input/disabled/running | Diff J-01/J-02 vs `docs/design/workspace/wireframes.html` WF-04; dua opsi selector bertambah; blok example many-to-many ada di J-05 |
| A-B8 | Right/full diagnostics benar: output 180/427, unmatched 247/27, matched 153, `_right`/drop key tetap | `join-selector.md` §2–§3; hitung dari fixture C2; cek label `all right`/`both sides` |
| A-B9 | Setiap aksi punya keyboard path + AX label/value; target ≥24×24 | `a11y-keyboard.md` §3–§7; tab melalui prototype; cek target |
| A-B10 | **Tidak ada klaim FROZEN/owner sign-off**; `tokens.md`, `FROZEN.md`, artefak FROZEN tidak diubah; git status hanya addendum | `git status`/`git diff --stat`; header status; cari kata “FROZEN” yang diklaim |
| A-B11 | HTML self-contained (tanpa CDN/font/network), dapat dibuka offline | Cari `http://`/`https://`/`<link>` eksternal; buka lokal |
| A-B12 | Tidak ada auto-apply/auto-run: Start/Next tidak mengganti flow tanpa dialog konfirmasi; Check tidak run/apply; kind change tidak auto-run | Prototype + copy; cek event handler; CROP-GC19 |

---

## 3. Non-blocking — caveat yang harus dicatat

| ID | Cek |
|---|---|
| A-N1 | Copy English konsisten (sentence case, istilah engine dipertahankan) |
| A-N2 | 1100×700: panel body 2 kolom + hints full-width; header actions utuh; footer inspector terlihat; tidak ada clipping |
| A-N3 | Dark: chip/check/hint/selector terbaca; `NULL` vs `""` dibedakan; tidak ada warna mentah sebagai teks |
| A-N4 | Empty state memindai 3 challenge dalam <5 detik; dataset pending jelas |
| A-N5 | Panel tidak terlalu padat: objective ≤3 baris, expected ≤4 baris, hints scroll |
| A-N6 | Check list expected→actual mudah dibaca; failed row menonjol tanpa warna saja |
| A-N7 | Hints tidak membocorkan jawaban di hint 1–2; hint 3 menyebut operasi, bukan config persis |
| A-N8 | Reset alert copy jelas; Cancel default; undo disebut |
| A-N9 | Join helper right/full tidak menakut-nakuti; nullability dijelaskan |
| A-N10 | `Full` vs `Full outer` konsisten (segmen vs kind line/AX) |
| A-N11 | Prototype simulation controls diberi label “Prototype only”, tidak terlihat seperti fitur produk |
| A-N12 | Tidak ada screenshot PNG yang diklaim; frame HTML cukup untuk S2 |
| A-N13 | Angka C3 konsisten di README/frame/prototype (7.197,87 … 76.458,22) |
| A-N14 | `state-inventory.md` tidak memuat state dekoratif; referensi FROZEN eksplisit untuk yang tidak berubah |

---

## 4. Pertanyaan wajib untuk reviewer

1. Apakah pengguna dapat menemukan panel challenges tanpa membaca dokumentasi, mengingat entry
   ada di header Flow Outline + menu, bukan toolbar?
2. Apakah panel 32 px collapsed / 228 px expanded cukup “tidak memblokir” di 1100×700, atau
   apakah expanded masih terlalu tinggi?
3. Apakah “selected result” sebagai target validator adil, atau harus selalu terminal/output?
   Lihat Q-C3.
4. Apakah challenge 1 (20.000 baris) terlalu berat untuk check pertama, dibanding C2 (400 baris)?
5. Apakah tiga hints per challenge cukup untuk C1 yang punya dua jebakan NULL (date + amount)?
6. Apakah Reset yang mengganti flow (dengan undo) dapat diterima, atau harus sesi terpisah?
7. Apakah right/full **tidak** memerlukan visualisasi overlap (bar/venn), hanya angka?
8. Apakah `Full` cukup jelas di segmen, atau harus `Full outer` walau sempit?
9. Apakah `Matched right` turunan dapat diterima sebagai angka exact?
10. Apakah copy `Not yet` + warning (bukan error) tepat untuk check yang belum lulus?
11. Apakah panel challenges sebaiknya menghormati Learner Mode (mis. hanya tampil saat ON), atau
    tetap independen seperti diusulkan?
12. Apakah dataset pending C3 harus memblokir FROZEN addendum, atau cukup caveat yang dikunci?

---

## 5. Bukti yang wajib dihasilkan `[UI]` P5-006/P5-007 (setelah FROZEN addendum)

### 5.1 P5-006

1. Screenshot 1280×820 + 1100×700 light/dark: empty, loading, ready, running, passed, not-yet,
   cancelled, collapsed, reset confirmation.
2. Keyboard-only walkthrough (tanpa mouse) untuk start → check → cancel → pass/fail → hints →
   reset → collapse/close.
3. AX audit: label status/check/hint; announcement sekali; panel tidak menangkap fokus; target
   24×24; `accessibilityViewIsModal` tidak ada.
4. Test validator: pass fixture benar; fail untuk satu nilai/tipe/row; reset; epoch/result
   changed; input/stale/multiple-terminal disabled.
5. Bukti output-only: dua urutan step berbeda yang menghasilkan tabel sama → pass.
6. Test panel: tidak auto-apply/run; flow diganti hanya via Start/Reset dengan konfirmasi.
7. `verify.sh` hijau; tidak ada perubahan schema untuk P5-006.

### 5.2 P5-007

1. Screenshot join inspector inner/left/right/full + 1100/dark; diff inner/left vs FROZEN.
2. Test engine right/full: unmatched kiri/kanan, NULL key, duplicate key, many-to-many, empty
   input; parity inner/left.
3. Test diagnostics: output 153/400/180/427 pada fixture C2; `Matched left/right`; `_right`
   collision; key kanan dibuang.
4. Test schema v4→v5 + backup sibling; project v4 inner/left terbuka tanpa perubahan.
5. AX selector: label/value, arrow keys, announcement; target 24; tidak ada trap.
6. `verify.sh` hijau; source safety/export unchanged.

---

## 6. Format laporan review (S2)

Tulis `docs/design/p5/addendum/design-review-round1.md` (read-only terhadap artefak) dengan:

```text
Verdict: PASS / PASS-WITH-CAVEATS / FAIL
Blocking: A-B1..A-B12 (status + bukti file/frame/section)
Non-blocking: A-N1..A-N14
Open questions: Q-C1..Q-J1 (jawaban/rekomendasi reviewer)
Yang tidak bisa diverifikasi dari artefak: ...
Rekomendasi owner: ...
```

Hanya setelah owner visual sign-off:

1. Catat entri FROZEN addendum di `docs/design/FROZEN.md` (tanggal, alasan, caveat, link
   artefak; dibuat S2/owner, bukan addendum).
2. Update `docs/implementation/TASKS.md`/`STATE.md` (di luar sesi desain ini).
3. Buka card `[UI]` P5-006/P5-007 (C1).

---

## 7. Yang tidak diklaim addendum ini

- FROZEN, owner sign-off, ratifikasi Q1/Q-C/Q-J.
- Implementasi UI/engine, validator nyata, fixture C3, schema v5/migrasi.
- Bukti AX/VoiceOver native, screenshot PNG, hasil `verify.sh` baru.
- Perubahan `tokens.md`, `FROZEN.md`, `Sources/`, `Tests/`, atau artefak FROZEN lain.
