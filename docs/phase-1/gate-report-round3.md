# Gate Report Round 3 — Milestone P1 (TASK-P1-GATE)

**Tanggal:** 2026-11-30 · **Reviewer:** sesi independen "lead" (DeepSeek V4.1 Flash) — bukan penulis commit `7072c52`/`e49a791` (§7 protokol).
**HEAD saat review:** `e49a791` (tree bersih, tidak ada tag). **Scope:** verifikasi remediasi round 3 (`7072c52` kode + `e49a791` desain/ledger) terhadap syarat round 2 (`gate-report-round2.md` §8) + exit criteria P1.
**Metode:** baca diff & kode, jalankan suite resmi, probe perilaku di browser headless (Chrome 158, CDP — ukuran DOM terukur, bukan klaim), hitung kontras WCAG dari warna terkomposit.

---

## 1. Ringkasan

| Area | Hasil |
|---|---|
| Kode (N-1..N-4, N-8, N-9, N-10) | **TERTUTUP** — join/union save→open→validate utuh; severity, kompatibilitas port, alokasi port, recovery, komentar konsisten. Suite **64/64 hijau** (output nyata di §8). |
| Desain N-5 (toolbar/inspector) | **SEBAGIAN** — 1100×700 kini pas dan inspector bisa collapse; **tetapi 1280×820 (target desain) rusak**: theme toggle terhimpit 5,3 px & terpotong (N-14). |
| Desain N-6 (token/kontras) | **SEBAGIAN** — token mentah untuk teks sudah diganti; **tetapi teks di atas latar tint/seleksi tetap < AA** (4,09–4,34:1; N-15). |
| Desain N-7 (keyboard) | **SEBAGIAN** — rows fokusable, tab panah kiri/kanan + wrap berfungsi; Home/End & status terpilih tidak diekspos (N-16). |
| Temuan baru | N-14 (MAJOR), N-15 (MAJOR), N-16 (MINOR), N-17 (MINOR, kode), N-18 (MINOR). |
| **Verdict** | **`GATE FAIL`** — N-14 + N-15 belum tertutup; C6 (Visual QA) belum lolos. |

---

## 2. Status temuan round 2

| Temuan | Status | Bukti |
|---|---|---|
| N-1 (BLOCKER) asGraph membuang port | **TERTUTUP** | `ProjectModels.swift:159-162` memakai `addEdgeUnsafe(_ edge:)`; join 2-input & union 3-input round-trip lulus (`Tests/PersistenceTests/GateRemediationTests.swift:178-217`); port ID tetap `in-0/in-1` setelah open. |
| N-2 over-capacity warning → blocking | **TERTUTUP** | `FlowGraph.swift:29-31` (`found > required` → blocking); test `testSaveRejectsOverCapacityInputsAsBlocking` menolak save join 3-input. Under-capacity tetap warning (`testReopenReportsUnderConstructionWarningsWithoutBlocking`). |
| N-3 kompatibilitas port | **TERTUTUP** | `GraphValidator.swift:30-45`; test `testValidatorRejectsIncompatiblePortIDs`, `testSaveRejectsInvalidPortIDs`. Union tetap menerima indeks bebas. |
| N-4 reconnect membuat port duplikat | **TERTUTUP** | `FlowGraph.swift:112-118` (indeks kosong terkecil); test `testConnectAfterDisconnectReusesFreedPort` → `in-0`/`in-1`, validator bersih. |
| N-8 catatan atomicity/recovery | **TERTUTUP** | `ProjectStore.swift:164-195`: restore gagal → `return false` (backup dibiarkan), backup yatim dibuang hanya bila package ada; limitasi no-lock/no-fsync didokumentasikan. Test `testOrphanBackupCleanedWhenPackageExists`, `testRecoveryRestoresPackageAfterInterruptedSwap`. |
| N-9 gap test N-1 | **TERTUTUP** | 9 test baru (5 Domain + 4 Persistence, `GateRemediationTests`); asersi nyata (bukan tautologi); tidak ada test lama yang dilunakkan (diff `091f814..e49a791` hanya menambah file test). |
| N-10 komentar kontrak menyesatkan | **TERTUTUP** | `FlowGraph.swift:66-82`, `ProjectModels.swift:153-158`, `ProjectStore.swift:156-165` sesuai perilaku aktual. |
| N-11 ledger/board | **SEBAGIAN** | P1-003 ber-commit, reviewer round 2 dikoreksi, plan.md disinkronkan; **tetapi** STATE masih "round 3 review berjalan" dan mengklaim re-freeze "terukur" untuk 1280 yang kini gagal (lihat N-14). |
| N-12 save mengizinkan warning | TETAP (diterima) | DEC-BRIEF-4: under-construction = warning, boleh disimpan. |
| N-13 carry-over | TETAP (di luar remediasi) | close()/autosave/undo = slice 1.2. |

---

## 3. Verifikasi kode (probe, bukan hanya test)

| Probe | Hasil |
|---|---|
| join 2-input + union 3-input save→open→validate | **LULUS** — `edges` identik, `GraphValidator.validate` kosong (test + kode `asGraph`). |
| Port tak dikenal / out-of-range saat open | **LULUS** — `invalidGraph` blocking, bukan crash (test `testReopenRejectsCorruptedGraphIntegrity` + probe `in-7`). |
| Over-capacity (filter 2 input, join 3 input) | **LULUS** — blocking; save menolak, package tidak dibuat. |
| `connect()` setelah `disconnect()` | **LULUS** — port bebas terkecil dipakai ulang. |
| Recovery backup yatim + staging | **LULUS** — backup dihapus hanya bila package ada; restore gagal → `false` dan backup tetap ada. |
| Canonicalisasi port | **GAGAL (N-17)** — `in-00` dan `in-+1` diterima; dua edge ke `in-0` + `in-00` lolos tanpa `duplicateTargetPort`. |

---

## 4. QA desain terukur (C6)

### 4.1 N-5 — toolbar & collapse

Diukur di DOM (`document.scrollWidth`, `toolbar.scrollWidth/clientWidth`, `getBoundingClientRect`). Chrome 158 headless, viewport = ukuran jendela.

| Viewport | doc.scrollW | toolbar client/scroll | lebar `.theme-toggle` | label Light terlihat | chip | Hasil |
|---|---|---|---|---|---|---|
| 1100×700 | 1100 | 1100/1100 | 93,6 px | 47,2 px | none | **PASS** |
| 1181 | **1261** | 1166/1261 | 2 px | 1 px | block | **FAIL** (scroll horizontal) |
| 1200 | **1261** | 1185/1261 | 2 px | 1 px | block | **FAIL** |
| **1280×820** | 1280 | 1280/1280 | **5,3 px** | **~4 px** | block | **FAIL** (target desain) |
| 1300 | 1300 | 1300/1300 | 24,7 px | 23,7 px | block | **FAIL** |
| 1360 | 1360 | 1360/1360 | 82,8 px | 47,2 px | block | SEBAGIAN (Dark terpotong ±10 px) |
| 1380 | 1380 | 1380/1380 | 94,3 px | 47,2 px | block | PASS |

**Akar masalah:** `.prototype-chip` baru disembunyikan ≤1180 px (`shell.html:126-131`), padahal konten toolbar dengan chip butuh ±1376 px (2 tb-btn + chip 199 px + judul + status + 4 tombol + theme toggle). `.theme-toggle` (`shell.html:168`) ikut menyusut (`flex-shrink` default) dan `overflow:hidden` memotong labelnya. Tombol `#btn-inspector` yang ditambahkan di r3 menambah ±39 px — itulah yang menjatuhkan 1280.

**Collapse inspector:** berfungsi — 1100 px: grid `200px 620px 280px` → klik inspector → `200px 900px 0px`, canvas 620→900, `aria-expanded` true→false, tanpa overflow. **Collapse keduanya** (N-18): grid `200px 900px 0px` dengan sidebar `display:none` → 200 px kolom kosong terbuang (canvas 900, seharusnya 1100); aturan `.app.collapsed-inspector .main` (`shell.html:122-124`) menang atas `.app.collapsed-sidebar .main`.

### 4.2 N-6 — kontras (teks terkomposit di atas latar sebenarnya)

Ambang WCAG AA teks normal < 18 pt = **4,5:1**. Semua angka di bawah dihitung dari warna efektif (alpha dikomposit berlapis), bukan warna token di atas putih.

| Elemen | Light | Dark | Status |
|---|---|---|---|
| chip `OK` di baris terpilih (success-text di atas success 16% + accent-muted 12%) | **4,14** | 5,57 | **GAGAL** (light) |
| chip `OK` baris biasa (success 16% di atas surface) | 4,74 | 5,57 | lulus marginal |
| chip `—` idle (text-secondary di atas netral 14%) | **4,34** | 5,37 | **GAGAL** (light) |
| chip `⚠ 2 baris` | 5,47 | 7,18 | lulus |
| `src-sub` di baris terpilih (text-secondary di atas accent-muted) | **4,34** | 4,89 | **GAGAL** (light) |
| `src-sub` biasa / hint panel / label sumbu | 5,07 | 6,39 | lulus |
| canvas hint (di atas surface-muted) | 4,65 | 5,34 | lulus |
| tab aktif `Configuration` | 4,97 | **4,09** | **GAGAL** (dark) |
| label putih di toggle/pager (accent-control) | 5,59 | 5,13 | lulus |
| status node di inspector (success-text di atas surface) | 5,40 | 9,58 | lulus |
| `td.null` (text-tertiary) | 2,46 | 2,79 | di luar AA (CATATAN: "null" adalah nilai data, bukan placeholder — dokumen token hanya mengizinkan tertiary untuk placeholder/disabled) |

Klaim `tokens.md` §1 ("success-text 5,40 / accent-text 5,35 / dst. AA ✓") benar **hanya untuk teks di atas surface**, bukan di atas tint/selection. FROZEN re-freeze #2 menyatakan N-6 tertutup — klaim itu belum akurat.

Selain itu chip memakai warna hard-code (`rgba(52,199,89,.16)`, `rgba(255,149,0,.16)`, `rgba(128,128,128,.14)` — `shell.html:226-228`), melanggar kunci FROZEN #1 ("tidak ada hard-code warna di view"); sementara glyph node sudah memakai `color-mix` dari token.

### 4.3 N-7 — keyboard-only walkthrough

Tab dari awal dokumen (21 langkah, urutan fokus nyata): 2 tombol panel → 4 tb-btn → primary → tb-btn → input → Light → Dark → 2 src-row → 5 flow-row → 2 pager → 3 tab. Semua berhenti di kontrol non-teks? Tidak ada jebakan fokus, focus ring `solid 2px rgb(0,122,255)` terlihat pada setiap perhentian.

| Item | Hasil |
|---|---|
| src-row/flow-row = `<button tabindex=0>` | **PASS** (7 baris) |
| tablist role + `aria-controls` + panah kiri/kanan + wrap | **PASS** (Configuration→Preview→Profile→Configuration; panel ikut berpindah) |
| Home/End di tablist | **TIDAK ADA** (no-op) — MINOR |
| `role="tabpanel"` + `aria-labelledby` di panel | **TIDAK ADA**; tab juga tanpa `id` → MINOR |
| Roving tabindex (satu tab di Tab-order) | **TIDAK ADA** (ketiga tab tabIndex 0) — MINOR |
| Status terpilih baris diekspos | **TIDAK ADA** (`aria-selected`/`aria-current` absen) — MINOR |
| Aktifasi baris (Enter/Space) | no-op (prototype statis) — CATATAN |

---

## 5. Temuan baru

### N-14 (MAJOR) — Toolbar rusak di 1181–1375 px; theme toggle tak terbaca di 1280×820

Lihat §4.1. Pada 1280×820 — ukuran target desain — `.theme-toggle` hanya 5,3 px dari 94,3 px, label Light/Dark terpotong total (klik praktis mustahil). Pada 1181–±1260 dokumen ikut scroll horizontal (`scrollWidth` 1261 > viewport). FROZEN re-freeze #2 ("terukur 1280…") dan re-freeze #1 ("Diverifikasi 1280 & 1100") tidak akurat untuk kondisi sekarang.
**Perbaikan minimum:** sembunyikan chip sampai toolbar benar-benar muat (±1376 px; `@media (max-width:1375px)`), beri `.theme-toggle { flex: 0 0 auto }`, lalu ukur ulang 1100/1181/1280/1366/1440.

### N-15 (MAJOR) — Kontras teks di atas tint/seleksi < AA

Lihat §4.2: chip OK terpilih 4,14; chip idle 4,34; metadata baris terpilih 4,34 (light); tab aktif 4,09 (dark). Ini persis kelas temuan yang diminta N-6 ("hitung ulang") — perhitungan r3 hanya memakai warna token di atas surface.
**Opsi perbaikan (butuh ratifikasi owner, C5):**
- `text-secondary` light `#6E6E73` → `#5F5F64` (5,44 di accent-muted; 6,35 di surface).
- `success-text` light `#1F7A32` → `#1A6B2B` (5,06 di chip terpilih; 5,79 di surface).
- `accent-text` dark `#409CFF` → `#5CB0FF` (5,02 di accent-muted 22%).
- Chip background memakai `color-mix(in srgb, var(--ds-*) N%, transparent)` agar tidak hard-code.

### N-16 (MINOR) — Kepatuhan WAI-ARIA tabs & state baris belum lengkap

Panel tab tanpa `role="tabpanel"`/`aria-labelledby`, tab tanpa `id`, tanpa roving tabindex, Home/End no-op, baris terpilih tanpa `aria-current`/`aria-selected` (§4.3).

### N-17 (MINOR, kode) — Port ID non-kanonik diterima; duplikat logis lolos

`GraphValidator.parseInputPortIndex` (`GraphValidator.swift:82-87`) memakai `Int(dropFirst(3))` sehingga `in-00` → 0 dan `in-+1` → 1. Probe: dua edge ke join dengan `in-0` + `in-00` menghasilkan `[]` (tidak ada `duplicateTargetPort`, tidak ada `incompatiblePort`), padahal keduanya menempati port logis yang sama. `connect()` juga memakai parse longgar yang sama. Perbaikan: regex kanonik `^in-(0|[1-9][0-9]*)$` + test duplikat logis.

### N-18 (MINOR) — Collapse sidebar+inspector menyisakan kolom kosong 200 px

§4.1: grid `200px 900px 0px` saat kedua panel ditutup; canvas 900 px, bukan 1100 px. Aturan gabungan belum ada.

---

## 6. Exit criteria P1

| Exit criterion (Spek 1212-1214) | Status | Bukti |
|---|---|---|
| A project can be saved, closed, reopened, and validated | **TERPENUHI** untuk operasi MVP | join/union round-trip + validasi open/save (test + probe). `close()` belum ada API eksplisit — CATATAN slice 1.2 (tetap). |
| Graph configuration independent from runtime data | **TERPENUHI** | `ProjectSnapshot` hanya manifest/sources/workflow; `NodeExecutionStatus` non-Codable; tidak ada DataFrame/handle di model. |
| C6 Visual QA (screenshot + keyboard + aksesibilitas) | **GAGAL** | N-14 (1280 rusak), N-15 (kontras < AA), N-16 (ARIA). Screenshot 4 varian tersedia (lampiran) tetapi review visual manusia tetap pending. |
| Layout minimum 1100×700 | **TERPENUHI** | 1100/1100, toolbar tanpa overflow, chip hidden, collapse bekerja. |
| Layout target 1280×820 | **GAGAL** | theme toggle 5,3 px (N-14). |
| Keyboard-only walkthrough | **SEBAGIAN** | 21 perhentian, panah tab bekerja; Home/End & state baris belum. |
| VoiceOver / dynamic type / app native | TIDAK TERVERIFIKASI | App target baru ada di slice 1.3 (tetap seperti round 2). |

---

## 7. Verdict & syarat round 4

**`GATE FAIL`.**

Kode inti P1 sudah memenuhi exit criterion pertama (join/union tersimpan & tervalidasi); yang menahan gate adalah **desain**: N-14 (toolbar rusak di target 1280) dan N-15 (kontras < AA) adalah MAJOR yang diminta tertutup oleh §8 round 2.

**Syarat minimum round 4 (semua harus terlihat di laporan berikutnya, dengan angka):**

1. **N-14:** chip disembunyikan sampai toolbar muat; `.theme-toggle` tidak shrink; ukur `document.scrollWidth == innerWidth` dan lebar efektif theme toggle pada 1100/1181/1280/1366/1440. 1280 wajib PASS.
2. **N-15:** perbaiki kontras terkomposit; sertakan tabel hitung ulang (light+dark) untuk chip OK/idle, metadata baris terpilih, tab aktif; klaim `tokens.md` diperbarui + re-freeze #3 (ratifikasi owner untuk perubahan nilai token).
3. **N-16:** `role="tabpanel"`/`aria-labelledby`/`id`, roving tabindex, Home/End, state baris terpilih; chip bg dari token (tanpa hard-code).
4. **N-17:** parse port kanonik + test `in-0`/`in-00` dan `in-+1`.
5. **N-18:** aturan collapse gabungan (canvas 1100 pada 1100×700).
6. Jalankan `bash scripts/verify.sh` (output nyata) dan harness browser; round 4 oleh sesi/agent berbeda dari yang memperbaiki (protokol §7).

---

## 8. Lampiran — perintah & bukti

```text
git log --oneline -3                 # e49a791, 7072c52, 091f814
git status --short                   # bersih; git tag -l kosong
bash scripts/verify.sh               # EXIT=0
swift test --disable-sandbox         # Executed 64 tests, 0 failures
  DomainTests.DomainTests 23 · GateRemediationDomainTests 9 · TestMatrixP1Tests 12
  ProjectStoreTests 8 · GateRemediationPersistenceTests 12
# probe /tmp: port non-kanonik in-00 / in-+1 → errors == [] (N-17)
# browser (Chrome 158 headless, CDP):
#   viewport 1100x700 & 1280x820, light & dark (setTheme manual)
#   doc.scrollWidth, toolbar.scrollWidth/clientWidth, theme-toggle rect + clip
#   kontras komposit alpha berlapis (WCAG relative luminance)
#   Tab walkthrough 21 langkah, panah kiri/kanan + wrap, Home/End
# harness: /Volumes/JensData/.dsh-qa/measure3.mjs → report3.json + 4 screenshot
```

Catatan lingkungan: volume sistem saat review hanya tersisa ±64 MB; harness browser dijalankan dengan profil di `/Volumes/JensData/.dsh-qa/` (di luar repo) dan screenshot disimpan di sana, bukan di repo. `scripts/verify.sh` lulus pada mode akses penuh; pada sandbox bertingkat SwiftPM gagal karena `sandbox-exec` bersarang — artefak lingkungan, bukan kegagalan repo.

Tidak ada file repo yang diubah oleh review ini selain laporan ini (dan sinkronisasi STATE.md/TASKS.md pada commit terpisah).

**VERDICT: `GATE FAIL`** — N-14 + N-15 wajib tertutup sebelum tag `p1-gate`.
