# P5 addendum — State inventory

> **Card:** `TASK-P5-DESIGN-2` · **Status: DRAFT — BUKAN FROZEN.**
> Matriks state untuk panel Guided Challenges (P5-006) dan selector Right/Full join (P5-007).
> Setiap state yang diklaim punya bukti: frame/crop di `wireframes.html`, layar di
> `prototype.html`, atau **referensi eksplisit ke state FROZEN yang tidak berubah**.
> Kolom **Source** = kontrak/model yang membuat state itu nyata, bukan state dekoratif.

---

## 1. Region & komponen baru

| Kode | Region | Komponen | Catatan |
|---|---|---|---|
| GC | Guided Challenges tray | header 32 px + body; bottom-docked, in-flow | Bukan region permanen; tertutup = 0 px |
| GCE | Entry | flag 24×24 di header Flow Outline + menu `Learn ▸ Guided challenges…` + `⌘⇧G` | Toolbar tidak berubah |
| GC-H | Panel header | title, progress, status chip, hints, reset, collapse, close | 32 px; target 24×24 |
| GC-B | Panel body | Objective / Expected outcome & checks / Hints | 3 kolom di 1280; 2 + full-width di 1100 |
| J | Join inspector | selector 4 opsi + copy/diagnostics right/full | Region FROZEN; hanya isi bertambah |

```text
Frame
├─ Toolbar (FROZEN, tidak berubah)
├─ Main
│  ├─ Sidebar: Data Sources + Flow Outline (flag entry di header Flow Outline)
│  ├─ Canvas (FROZEN)
│  └─ Inspector (FROZEN; join config berubah hanya untuk right/full)
└─ Guided Challenges tray (opsional, bottom, in-flow)
   ├─ header 32 px
   └─ body (empty / active / result / hints)
```

---

## 2. Guided Challenges — state

| ID | Region | State | Trigger nyata | Yang tampil | Aksi | Source | Bukti |
|---|---|---|---|---|---|---|---|
| GC-01 | GCE | Panel tertutup | default; `Close`; `Esc` saat fokus di panel | tidak ada tray; flag entry normal; tidak ada perubahan layout | buka panel | panel visibility session-only | **CROP-GC01** |
| GC-02 | GC-B | Empty | panel dibuka, belum ada challenge; `Change` dari challenge aktif | title `Practise on a curated dataset`; 3 baris challenge (judul, dataset mono, objective 1 baris, `Start`); helper “optional…replaces current flow after confirmation”; badge `Dataset pending` di C3 | Start / close | challenge catalog statis | **GC-01 frame** |
| GC-03 | GC-B | Loading dataset | `Start` challenge | header status `Loading`; body `Loading dirty.csv…` + spinner; `Cancel`; workspace tetap usable; tidak ada flow baru sampai load selesai | Cancel | dataset loader task | **GC-02 frame** |
| GC-04 | GC-B | Load error | fixture hilang/gagal import | status `Could not load`; banner error + `<reason>`; `Retry` / `Choose another challenge`; flow tidak berubah | Retry/choose | loader error | **CROP-GC15** |
| GC-05 | GC-B | Ready / Not checked | load selesai (flow awal terpasang) | status `Not checked`; Objective + Starting dataset + Expected outcome; target line; `Check result` aktif bila result ada | Check / hints / reset | challenge state + target selection | **GC-03 frame** |
| GC-06 | GC-B | Running check | `Check result` | status `Checking`; `Checking 19.024 rows…`; spinner; `Cancel check`; panel tetap in-flow; config/run workspace tidak diblokir (hanya Check yang sibuk) | Cancel | validator task + epoch | **GC-04 frame** |
| GC-07 | GC-B | Passed | validator selesai, semua check lulus | status `Passed` (success + checkmark); `All 6 checks passed.`; daftar check expected→actual; `Next challenge`/`Finish`; `Check again` | Next / check again / reset | validator result | **GC-05 frame, GC-12 dark** |
| GC-08 | GC-B | Not yet (fail) | validator selesai, ada check gagal | status `Not yet` (warning + `!`); `2 of 6 checks not met. Your flow is unchanged.`; daftar pass/fail; `Check result`; `Show hint 2 of 3` (tidak auto-reveal) | Check / hint / reset | validator result | **GC-06 frame** |
| GC-09 | GC-B | Cancelled | `Cancel check` saat running | status `Cancelled`; `Check cancelled. Your flow was unchanged.`; bila ada hasil sebelumnya: `Previous result` (tidak dihapus); `Check result` aktif | Check again / hint | cancel outcome | **GC-07 frame** |
| GC-10 | GC-B | Result changed | result node berubah saat check / setelah pass | status `Check again` (warning); `Result changed during the check. Check again.`; hasil lama dibuang; check list tidak diklaim | Check again | epoch mismatch | **CROP-GC16** |
| GC-11 | GC-B | Hints progressive | `Show hint n of 3` | hint 1..n terlihat in-flow; tombol berikutnya; `All hints shown.`; tidak ada timer; tidak auto-dismiss | Show next / reset | challenge hint state (session) | **GC-08 frame** |
| GC-12 | GC-H | Collapsed | `Collapse` | header 32 px: flag, `Guided challenges · Clean the retail orders`, status chip, `Hints (n of 3)`, `Change`, expand, close; body hilang; canvas kembali tinggi | Expand / close / change | panel collapsed flag | **GC-10 frame** |
| GC-13 | GC + dialog | Reset confirmation | `Reset` | native/mock alert `Reset this challenge?` + message + `Reset challenge` / `Cancel`; user-invoked; tidak ada trap di luar alert | Reset / Cancel | reset command | **GC-09 frame** |
| GC-14 | GC-B | Challenge 2 active (join) | Start C2 | Objective/expected C2; dataset `orders_400 + customers`; target `Join customers`; canvas 2 input + join; panel tetap sama strukturnya | Check / hints / reset | challenge C2 | **GC-13 frame** |
| GC-15 | GC-B | Challenge 3 active (unpivot+aggregate) | Start C3 | Objective/expected C3; dataset pending chip; target `Aggregate by month`; node Unpivot/Aggregate netral Q1 | Check / hints / reset | challenge C3 | **GC-14 frame** |
| GC-16 | Layout | 1100×700 | window minimum | panel body 2 kolom + hints full-width; tinggi ≤40%; body scroll; header actions utuh; inspector footer tetap terlihat; toolbar tidak berubah | collapse/scroll | layout §3.1 | **GC-11 frame** |
| GC-17 | Layout | Dark | appearance | semua token dark; chip/check/hint kontras sesuai token; dataset pending chip `warning-text`; tidak ada hard-code | toggle | FROZEN #4 | **GC-12 frame** |
| GC-18 | A11y | Keyboard-only | Tab/arrow/Enter | focus order header (Hints → Change → Reset → Collapse → Close) → objective → expected → checks → Check → hints; focus ring 2 px; no focus trap; `Esc` menutup panel saat fokus di dalam; `⌘⇧G` toggle | semua aksi | `a11y-keyboard.md` | **prototype + CROP-GC18** |
| GC-19 | GC + dialog | Start confirmation | `Start`/`Next challenge` saat flow berisi konten | native/mock alert `Replace the current flow?` + message + `Cancel` (default) / `Start challenge`; flow lama tetap di undo history | Start / Cancel | Start command | **CROP-GC19** |

**Catatan GC-01:** panel tertutup bukan state “kosong”; entry flag tetap ada. Jika challenge
aktif dan panel ditutup, flag menampilkan badge status; `⌘⇧G` membuka state terakhir
(GC-05/07/08), bukan reset.

---

## 3. Guided Challenges — content variants (bukan state terpisah)

| Challenge | Dataset | Expected | Target contoh | Bukti |
|---|---|---|---|---|
| C1 `retail-clean` | `dirty.csv` 20.000×5 | 19.024×5; 6.394 NULL date; 1.938 NULL amount | `Dedupe orders` | GC-03…GC-10 |
| C2 `orders-customers` | `orders_400` 400×12 + `customers` 180×8 | 400×19; 153 matched; 247 NULL right; 27 excluded | `Join customers` | GC-13 |
| C3 `monthly-expenses` | `monthly_expenses.csv` 12×14 (**pending**) | 144→12×3; 12 per month; grand 76.458,22 | `Aggregate by month` | GC-14 |

Angka C1/C2 dapat dihitung ulang dari fixture; C3 design data (Q-C1). Tidak ada state
“progress 2/3” yang diklaim tersimpan; progress adalah sesi.

---

## 4. Join selector & diagnostics — state

| ID | Region | State | Trigger nyata | Yang tampil | Aksi | Source | Bukti |
|---|---|---|---|---|---|---|---|
| J-01 | J | Inner (baseline) | default / pilih Inner | 4 opsi; `Inner` aktif; kind line `Join · inner · 2 inputs`; 7 statistik FROZEN; output 153; copy null-key FROZEN | pilih kind / preview / apply | `JoinKind.inner` | **J-01 frame** |
| J-02 | J | Left (baseline) | pilih Left | `Left` aktif; kind line `Join · left · 2 inputs`; 7 statistik FROZEN; output 400; **tidak ada copy baru** | pilih kind | `JoinKind.left` | **J-02 frame** |
| J-03 | J | Right selected | pilih Right | `Right` aktif; kind line `Join · right · 2 inputs`; 8 statistik (`Matched left/right`); output `180 (all right)`; helper right + nullability + NULL-key sentence | preview/apply | `JoinKind.right` (P5-007) + diagnostics | **J-03 frame** |
| J-04 | J | Full selected | pilih Full | `Full` aktif; kind line `Join · full outer · 2 inputs`; 8 statistik; output `427 (both sides)`; helper full + nullability | preview/apply | `JoinKind.full` (P5-007) + diagnostics | **J-04 frame** |
| J-05 | J | Many-to-many warning (right/full) | duplicate group >1 di kedua sisi; frame memakai **example state** (C2 fixture 0/0) | banner warning FROZEN + `Applies to right and full joins too.`; frame menampilkan duplicate 0/0 dengan label `example state`; saat nyata, nilai duplicate dan output mengikuti engine | Show details | `join.manyToMany` (tidak berubah) | **J-05 frame** + prototype duplicate toggle |
| J-06 | J | Right join, empty left input | input kiri 0 baris | `Left rows 0`; output `180 (all right)`; helper `The left input has 0 rows. Every right row is kept with NULL left columns.`; Preview enabled; tidak ada diagnostic baru | preview/run | engine right/full | **J-06 frame** |
| J-07 | J | Full, one side empty | salah satu input 0 baris | helper `One input has 0 rows…`; output = jumlah sisi yang berisi; semua kolom missing NULL | preview/run | engine full | **CROP-J11** |
| J-08 | J | All keys NULL | semua key NULL | `All keys are NULL…`; unmatched left/right = semua baris; output right/full sesuai sisi; copy tegas | preview/run | join semantics | **CROP-J10** |
| J-09 | J | Draft dirty after kind change | pilih Right/Full | banner `Unapplied changes`; node belum berubah; `Preview join`/`Apply`; kind line berubah; tidak auto-run | preview/apply/revert | staged draft FROZEN | **CROP-J09** |
| J-10 | Layout | 1100×700 | window minimum | selector 4 opsi muat; 8 stats 2 kolom; helper wrap; footer terlihat; tidak ada clipping | scroll | §3.1 | **J-07 frame** |
| J-11 | Layout | Dark | appearance | dark token; `NULL` mono secondary; warning/success text; warning banner; tidak ada warna mentah sebagai teks | toggle | FROZEN #4 | **J-08 frame** |
| J-12 | A11y | Keyboard/AX selector | Tab/arrow/Enter | segmented control native; label `Join type`, value `Full outer join`; announcement saat berubah; focus tetap; target 24; no trap | semua aksi | `a11y-keyboard.md` | **prototype + CROP-J12** |
| J-13 | J | Missing input (unchanged) | salah satu input belum terhubung | badge `Needs 2 inputs`; port kosong; copy `Connect a second input.`; selector tetap bisa dilihat | connect | FROZEN WF-04/state WS | **reference FROZEN** |
| J-14 | J | Disabled/bypass (unchanged) | toggle disable | inspector read-only; selector disabled; output = input 1; diagnosis `disabled.bypass` | Enable | FROZEN W8 | **reference FROZEN** |
| J-15 | J | Running/cancel (unchanged) | Run | node running/queued; toolbar Cancel; draft editable; Preview/Apply disabled; hasil selesai dipertahankan | Cancel | FROZEN W7/P5-D5 | **reference FROZEN** |
| J-16 | — | Schema v5 / persistence note | save project dengan right/full | bukan state visual; format v5; v4 inner/left terbuka tanpa perubahan; backup sibling (P5-007) | save/open | schema v5 (P5-007) | **bukan frame** — catatan implementasi |

**J-01/J-02 unchanged:** layout, label `Join type`, urutan 7 statistik, copy null-key, footer,
missing-input, disabled, running, failed, cancelled, stale — semuanya persis FROZEN WF-04.
Satu-satunya perbedaan adalah dua opsi tambahan di segmented control. Reviewer harus bisa
membuktikan ini dengan diff markup vs `docs/design/workspace/wireframes.html` WF-04.

---

## 5. Transisi penting

```text
Guided challenges
  closed ──open──► empty ──start──► loading ──ok──► ready
      ▲              │                 │             │
      │              │                 └──cancel──► empty
      │              └──cancel/close──► closed
      │                                          check
      │                                            ▼
      │                                         running ──cancel──► cancelled
      │                                            │
      │                         ┌──────────────────┼──────────────────┐
      │                         ▼                  ▼                  ▼
      │                      passed             not yet          result changed
      │                         │                  │                  │
      │                         └──── check again ─┴──────────────────┘
      │
      └── reset (confirm) ──► ready (flow awal, hints 0/3, result clear)

Join
  inner/left (FROZEN) ──kind change──► draft dirty ──preview──► preview only
       ▲                                      │
       │                                      ├──apply──► applied/stale ──run──► running
       │                                      │                                   │
       └──────── revert ◄────────────────────┘                     succeeded/warnings/failed/cancelled
```

---

## 6. State yang **tidak** diklaim

- Progress kurikulum lintas sesi, skor total, badge, leaderboard, analytics, cloud sync.
- Challenge yang menyentuh Pivot, JSON, cross join, atau expression language.
- Validator yang menilai graph/urutan klik, atau “auto-fix” hasil.
- Panel sebagai modal/overlay/focus trap; auto-open saat launch; auto-run join.
- Perubahan pada node Aggregate/Unpivot berwarna proposal (Q1) atau `tokens.md`.
- Migrasi schema v5 (mekanisme) — hanya catatan; implementasi P5-007.
- Bukti AX/VoiceOver native — rencana di `a11y-keyboard.md`; bukti wajib saat `[UI]`.

---

## 7. Traceability state → bukti

| State | Bukti | State | Bukti |
|---|---|---|---|
| GC-01 closed | CROP-GC01 | J-01 inner | J-01 frame |
| GC-02 empty | GC-01 frame | J-02 left | J-02 frame |
| GC-03 loading | GC-02 frame | J-03 right | J-03 frame |
| GC-04 load error | CROP-GC15 | J-04 full | J-04 frame |
| GC-05 ready | GC-03 frame | J-05 many-to-many | J-05 frame |
| GC-06 running | GC-04 frame | J-06 right empty left | J-06 frame |
| GC-07 passed | GC-05 frame + GC-12 dark | J-07 full one side empty | CROP-J11 |
| GC-08 not yet | GC-06 frame | J-08 all keys NULL | CROP-J10 |
| GC-09 cancelled | GC-07 frame | J-09 draft dirty | CROP-J09 |
| GC-10 result changed | CROP-GC16 | J-10 1100×700 | J-07 frame |
| GC-11 hints | GC-08 frame | J-11 dark | J-08 frame |
| GC-12 collapsed | GC-10 frame | J-12 keyboard/AX | prototype + CROP-J12 |
| GC-13 reset confirm | GC-09 frame | J-13 missing input | **FROZEN reference** |
| GC-14 C2 active | GC-13 frame | J-14 disabled | **FROZEN reference** |
| GC-15 C3 active | GC-14 frame | J-15 running | **FROZEN reference** |
| GC-16 1100×700 | GC-11 frame | J-16 schema v5 | catatan (bukan frame) |
| GC-17 dark | GC-12 frame | — | — |
| GC-18 keyboard | prototype + CROP-GC18 | — | — |
| GC-19 start confirmation | CROP-GC19 | — | — |

**Tidak ada state tanpa bukti.** State FROZEN yang tidak berubah dirujuk eksplisit, bukan
digambar ulang agar reviewer bisa melihat “tidak ada perubahan” dari diff.
