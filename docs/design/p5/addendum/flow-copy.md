# P5 addendum — Flow, lifecycle & copy deck

> **Card:** `TASK-P5-DESIGN-2` · **Status: DRAFT — BUKAN FROZEN.**
> Copy deck final untuk panel Guided Challenges (P5-006) dan selector Right/Full join (P5-007).
> English, sentence case, istilah engine dipertahankan (FROZEN D17). Semua string di sini adalah
> yang dirender; parafrase di `[UI]` tidak diperbolehkan tanpa review.

---

## 1. Lifecycle — Guided Challenges

```text
Panel tertutup (default)
  │  klik flag di header Flow Outline / menu Learn ▸ Guided challenges… / ⌘⇧G
  ▼
Empty — "Guided challenges" + 3 challenge
  │  Start (konfirmasi bila flow berisi konten)
  ▼
Loading dataset ──Cancel──► Empty (tidak ada flow baru; dataset tidak dimuat)
  │  selesai
  ▼
Ready (Not checked) ─────────────────────────────────────────────┐
  │  Check result                                                │
  ▼                                                              │
Checking (running) ──Cancel──► Cancelled (Previous result tetap) ─┤
  │  selesai (epoch sama)                                        │
  ├── semua check lulus ──► Passed ──Next challenge──► Loading    │
  ├── ada check gagal ────► Not yet ──Check result───► Checking    │
  └── hasil berubah ──────► Result changed ──Check───► Checking    │
                                                                 │
Reset (konfirmasi) ──► Ready + flow awal + hints 0/3 + result clear
Collapse ──► header 32 px (state tetap) ──Expand──► panel sebelumnya
Close ──► Panel tertutup (challenge tetap aktif; flag menampilkan badge)
```

**Aturan lifecycle**

- Panel tidak pernah auto-terbuka; challenge tidak pernah auto-mulai; check tidak pernah
  auto-jalan.
- `Start`/`Reset` mengganti flow sebagai **satu langkah undo** (G3). Bila flow saat ini berisi
  konten, tampilkan konfirmasi; bila kosong, tidak perlu konfirmasi.
- `Close` hanya menutup panel; flow challenge tetap ada dan bisa dilanjutkan. Flag di header
  Flow Outline menampilkan titik status (`active`/`passed`/`not yet`).
- `Collapse` menyimpan state (challenge, hints, result); tidak mereset apa pun.
- `Change` (header) kembali ke daftar empty; progress/hints challenge aktif dibersihkan, flow tidak dihapus. Disabled saat loading/checking.
- `Next challenge` hanya muncul setelah `Passed`; memuat challenge berikutnya (loading).
- Challenge terakhir: tombol `Finish` menutup panel dan menyisakan flow; tidak ada “curriculum
  complete” modal.
- Learner Mode tidak berubah oleh lifecycle ini; challenge bisa dimainkan dengan Learner OFF.

---

## 2. Lifecycle — Join kind selector

```text
Inner/Left (FROZEN)
  │  pilih Right/Full
  ▼
Draft dirty — banner "Unapplied changes"; node belum berubah
  │  Preview join (opsional, tidak commit)
  ▼
Preview only — label "Preview only · nothing has run."
  │  Apply
  ▼
Applied — node + downstream stale; banner "Applied — run to update."
  │  Run
  ▼
Running → Succeeded / Succeeded with warnings / Failed / Cancelled
  │
  └─ ubah kind lagi → Draft dirty (hasil lama stale, bukan dihapus)
```

Tidak ada auto-run saat memilih kind. Inner/Left mengikuti lifecycle FROZEN yang sama.

---

## 3. Copy deck — Guided Challenges

### 3.1 Entry & header

| Konteks | Copy |
|---|---|
| Flow Outline flag button | accessible `Guided challenges`; tooltip `Practise on a curated dataset (⌘⇧G)` |
| Menu bar | `Learn ▸ Guided challenges…` (`⌘⇧G`) |
| Panel title | `Guided challenges` |
| Progress | `Challenge 1 of 3` (mono 12) |
| Empty header meta | `3 curated challenges` |
| Header actions | `Hints (0 of 3)` · `Change` · `Reset` · `Collapse` · `Close` |
| Collapsed header | `Guided challenges · Clean the retail orders` + status chip + `Hints (n of 3)` + `Change` + expand + close |
| Active challenge entry badge | tooltip `Challenge in progress: Clean the retail orders` |

### 3.2 Empty state

| Konteks | Copy |
|---|---|
| Title | `Practise on a curated dataset` |
| Helper | `Challenges are optional. Starting one replaces the current flow after confirmation; the previous flow stays in undo history.` |
| Row 1 | `Clean the retail orders` · `dirty.csv · 20,000 × 5` · `Trim, dedupe, convert, keep NULLs` · `Start` |
| Row 2 | `Match orders to customers` · `orders_400 + customers · 400 × 12 · 180 × 8` · `Left join, keep unmatched orders` · `Start` |
| Row 3 | `Turn monthly expenses into a tidy table` · `monthly_expenses.csv · 12 × 14` · `Unpivot months, aggregate totals` · `Start` · chip `Dataset pending` |
| Dataset pending tooltip | `Needs a 12×14 fixture; see Q-C1` |

### 3.3 Active challenge — objective column

| Konteks | Copy |
|---|---|
| Section label | `Objective` |
| C1 objective | `Turn the messy retail export into a clean table: trim and normalise category, remove duplicate ids, convert num and date, and keep missing values as NULL.` |
| C2 objective | `Left-join every order to its customer. Keep all 400 orders, leave customer columns NULL when no customer matches, and keep customers with no orders out of the result.` |
| C3 objective | `Unpivot the twelve month columns into month and amount, then aggregate the long table to one row per month with the total and the number of expenses.` |
| Starting dataset label | `Starting dataset` |
| C1 dataset | `dirty.csv · 20,000 rows × 5 columns` |
| C2 dataset | `orders_400.csv · 400 × 12` + `customers.csv · 180 × 8` |
| C3 dataset | `monthly_expenses.csv · 12 × 14` + chip `Dataset pending` |

### 3.4 Active challenge — expected outcome & check

| Konteks | Copy |
|---|---|
| Section label | `Expected outcome` |
| C1 expected | `19,024 rows × 5 columns · only apple and banana · 6,394 NULL dates · 1,938 NULL amounts` |
| C2 expected | `400 rows × 19 columns · 153 matched orders · 247 orders with NULL customer fields · 27 customers with no orders excluded` |
| C3 expected | `144 long rows → 12 rows × 3 columns · jan_2025…dec_2025 · 12 expenses per month · sum_amount matches the fixture` |
| Target line | `Checking: <node title> · <rows> × <columns>` |
| Target line (no selection) | `No step selected. The check uses the last terminal step.` |
| Check button | `Check result` |
| Check button help | `Check the selected result against this challenge. Nothing is applied or run.` |
| Check running | `Checking 19,024 rows…` + `Cancel check` |
| Check disabled (no result) | `Run the step first, then check its result.` |
| Check disabled (stale) | `This result is stale. Run to update it.` |
| Check disabled (input) | `Select a step after the input. Inputs are not checked.` |
| Check disabled (multiple terminals) | `Select the step whose output you want to check.` |
| Check disabled (failed) | `This step failed. Fix the error, then run it.` |

### 3.5 Result states

| State | Header chip | Body copy | Primary | Secondary |
|---|---|---|---|---|
| Not checked | `Not checked` | `Check result when your flow is ready.` | `Check result` | — |
| Checking | `Checking` | `Checking 19,024 rows…` | `Cancel check` | — |
| Passed | `Passed` | `All 6 checks passed.` + check list | `Next challenge` (C1; C2 disabled until Q-C1 resolves) / `Finish` (C3) | `Check again` |
| Not yet | `Not yet` | `2 of 6 checks not met. Your flow is unchanged.` + check list | `Check result` | `Show hint 2 of 3` |
| Cancelled | `Cancelled` | `Check cancelled. Your flow was unchanged.` + `Previous result` label bila ada | `Check result` | `Show hint 2 of 3` |
| Result changed | `Check again` | `Result changed during the check. Check again.` | `Check result` | — |
| Load error | `Could not load` | `Couldn't load the starting dataset. <reason>` | `Retry` | `Choose another challenge` |

Check row copy:

- Passed: `Row count · expected 19,024 · actual 19,024` + `Passed`
- Failed: `Amounts · expected decimal, 1,938 NULL · actual string, 0 NULL` + `Not met`
- Icon + text, never color only.

### 3.6 Hints

| Konteks | Copy |
|---|---|
| Section label | `Hints` |
| No hint shown | `Show hint 1 of 3` |
| Hint 1 shown | hint text + `Show hint 2 of 3` |
| Hint 2 shown | hint text + `Show hint 3 of 3` |
| All shown | all hint text + `All hints shown.` |
| Helper | `Hints are progressive and stay available after a failed check.` |
| Dismiss? | **Tidak ada** dismiss per hint; panel collapse/close menyimpan hints. `Reset` menghapus hints. |

### 3.7 Start confirmation

Native alert (implementasi; prototipe memakai mock `role=alertdialog`), user-invoked hanya bila flow berisi konten:

- Title: `Replace the current flow?`
- Message: `Starting “Clean the retail orders” loads its starting dataset and replaces the current flow. The previous flow stays in undo history.`
- Buttons: `Cancel` (default) · `Start challenge`
- Setelah konfirmasi: announcement `Starting challenge Clean the retail orders. Loading dirty.csv.`
- Tidak ada Start tanpa langkah ini bila flow berisi konten. Prototipe **selalu** menampilkan dialog karena flow latihan selalu berisi konten; `[UI]` boleh melewati dialog hanya bila flow benar-benar kosong, dan copy tetap menyebut konsekuensi. Jangan biarkan copy menjanjikan “boleh langsung” sementara UX selalu bertanya.
- Mock `role=alertdialog` di prototipe tidak menahan Tab (native alert di `[UI]` akan menahan); ini batasan mock, bukan kontrak produk.

### 3.8 Reset confirmation

Native alert (implementasi; prototipe memakai mock `role=alertdialog`); user-invoked, bukan overlay panel:

- Title: `Reset this challenge?`
- Message: `This restores the starting dataset and clears your hints and check result. Your current flow can be undone with ⌘Z.`
- Buttons: `Reset challenge` (destructive) · `Cancel`
- Setelah reset: announcement `Challenge reset. The starting dataset is loaded.`

### 3.9 Challenge finish

- C1 `Next challenge`: konfirmasi yang sama dengan Start (mengganti flow), lalu loading C2. C2 `Next challenge` **disabled** selama dataset C3 pending (tooltip `Challenge 3 needs a 12×14 fixture (Q-C1).`); setelah Q-C1 diputuskan, aktif.
- C3 `Finish`: panel tertutup; announcement `Challenge finished. Your flow is unchanged.`
- Tidak ada skor total, badge, atau progress yang diklaim tersimpan.

---

## 4. Copy deck — Join selector

### 4.1 Selector

| Konteks | Copy |
|---|---|
| Section label | `Join type` |
| Options | `Inner` · `Left` · `Right` · `Full` |
| AX labels | `Inner join` · `Left join` · `Right join` · `Full outer join` |
| Right helper | `Right join keeps every row from the right input. 27 right-only rows get NULL left columns.` |
| Right helper 2 | `Left columns become nullable.` |
| Full helper | `Full outer join keeps every row from both inputs. 153 matched + 247 left-only + 27 right-only = 427 rows.` |
| Full helper 2 | `Every output column becomes nullable.` |
| Inner/Left | **no new copy** — FROZEN WF-04 line only: `NULL keys never match. Rows with a NULL key count as unmatched on both sides.` |

### 4.2 Diagnostics labels

| Kind | Output label | Matched rows |
|---|---|---|
| Inner | `Output rows (actual)` | `Matched rows` |
| Left | `Output rows (actual)` | `Matched rows` |
| Right | `Output rows (all right)` | `Matched left` + `Matched right` |
| Full | `Output rows (both sides)` | `Matched left` + `Matched right` |

Helper formula (right/full only):

- Right: `Output = matched pairs + unmatched right. Duplicate keys can make matched pairs exceed matched right rows.`
- Full: `Output = matched pairs + unmatched left + unmatched right. Duplicate keys can make matched pairs exceed matched left or right rows.`

### 4.3 Edge-case copy

| Konteks | Copy |
|---|---|
| Right, empty left | `The left input has 0 rows. Every right row is kept with NULL left columns.` |
| Full, one side empty | `One input has 0 rows. Every row from the other side is kept; missing columns are NULL.` |
| Full, both empty | `Both inputs have 0 rows. The output has 0 rows.` |
| All keys NULL | `All keys are NULL. NULL keys never match, so every row is unmatched on its side.` |
| Many-to-many | `At least one key matches multiple rows on both sides; join output can expand beyond both inputs.` + `Applies to right and full joins too.` |
| Kind changed | `Unapplied changes` / `Preview them without changing the flow, or Apply.` (FROZEN) |
| After Apply | `Applied — run to update.` (FROZEN) |
| Preview | `Preview only · nothing has run.` (FROZEN) |

### 4.4 Missing input / disabled / running (tidak berubah)

| Konteks | Copy (FROZEN) |
|---|---|
| Missing second input | `Needs 2 inputs` / `Connect a second input.` |
| Disabled bypass | `disabled` / `Bypassed: data passes through unchanged.` |
| Running | `Running 2 of 4 · Join customers` + `Cancel` |
| Failed upstream | `blocked — upstream failed` |
| No selection | `Select a node to configure it.` |

Addendum **tidak** mengubah string di tabel ini.

---

## 5. Announcement (live region)

| Event | Announcement | Politeness |
|---|---|---|
| Panel dibuka | `Guided challenges opened. 3 challenges available.` / `Challenge in progress: Clean the retail orders.` | polite |
| Start (dialog) | `Replace the current flow? Starting Clean the retail orders replaces the current flow; it stays in undo history.` | polite |
| Start (confirmed) | `Starting challenge Clean the retail orders. Loading dirty.csv.` | polite |
| Load selesai | `Challenge ready. 20,000 rows loaded.` | polite |
| Load gagal | `Couldn't load the starting dataset.` | assertive |
| Check mulai | `Checking your result.` | polite |
| Check selesai (pass) | `Challenge passed. 6 of 6 checks passed.` | polite |
| Check selesai (fail) | `2 of 6 checks not met. Your flow is unchanged.` | polite |
| Check cancelled | `Check cancelled. Your flow was unchanged.` | polite |
| Result changed | `Result changed during the check. Check again.` | polite |
| Hint | `Hint 1 of 3. <text>` | polite |
| All hints | `All hints shown.` | polite |
| Reset | `Challenge reset. The starting dataset is loaded.` | polite |
| Challenge finished | `Challenge finished. Your flow is unchanged.` | polite |
| Join kind | `Join type Right. Right join keeps every row from the right input.` | polite |
| Change challenge | `Choose another challenge. Current challenge progress is cleared.` | polite |
| Join draft | `Join type changed. Unapplied changes.` | polite |

Tidak ada announcement untuk perubahan fokus biasa; spinner tidak diumumkan berulang.

---

## 6. String yang tidak boleh diparafrase

- `Challenges are optional. Starting one replaces the current flow after confirmation; the previous flow stays in undo history.`
- `Check the selected result against this challenge. Nothing is applied or run.`
- `All 6 checks passed.` / `2 of 6 checks not met. Your flow is unchanged.`
- `Check cancelled. Your flow was unchanged.`
- `Result changed during the check. Check again.`
- `Reset this challenge?`
- `This restores the starting dataset and clears your hints and check result. Your current flow can be undone with ⌘Z.`
- `Right join keeps every row from the right input. 27 right-only rows get NULL left columns.`
- `Full outer join keeps every row from both inputs. 153 matched + 247 left-only + 27 right-only = 427 rows.`
- `Left columns become nullable.` / `Every output column becomes nullable.`
- `NULL keys never match, so a NULL key row is kept as unmatched on its side.`
- `Applies to right and full joins too.`
- `Output rows (all right)` / `Output rows (both sides)`
