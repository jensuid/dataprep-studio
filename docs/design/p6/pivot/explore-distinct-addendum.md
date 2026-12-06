# Explore — `distinct` sampled = lower bound (P6-005 copy addendum)

> **Card:** `TASK-P6-005` (follow-up DEC-BRIEF-27 R3) · **Di-desain di:** `TASK-P6-009`
> · **Status: DISETUJUI OWNER 2026-12-06 (Q-P4) — FROZEN menyusul.**
> Layar Explore **FROZEN** (`docs/design/explore/`) tidak didesain ulang. Addendum ini
> hanya mengubah **teks** satu statistik: `distinct` pada profil **sampled** menjadi lower
> bound (`≥`), plus tooltip. Tidak ada layout, token, kontrol, atau alur baru.
>
> Kontrak: DEC-BRIEF-27 R3 — *"`distinct` sampled ditandai lower bound `≥` + tooltip;
> deficit 99 % di kolom unik"*. Engine `ProfileStatistic`/`ProfileLabel` tidak berubah;
> `ColumnProfile.distinctCount` tetap nilai sample.

---

## 1. Mengapa

Quick profile memindai sampel (default 10.000 baris). `distinctCount` adalah jumlah nilai
unik **di dalam sampel**, sehingga selalu **≤** jumlah sebenarnya; untuk kolom unik deficit
terukur 99 % (benchmark 1M). Menampilkan `3,412` tanpa penanda membuat analis membaca angka
sample sebagai populasi — persis kesalahan yang D10/P2 coba cegah untuk min/max
(`sampledValue`). Perbaikannya copy-only: `≥` + basis sampel + tooltip.

## 2. Copy (verbatim)

| Konteks | Sekarang (FROZEN) | Baru (proposal) |
|---|---|---|
| Meta baris kolom, sampled | `decimal · missing 0 (sample) · distinct 3,412` | `decimal · missing 0 (sample) · distinct ≥ 3,412` (tanpa `· sampled`; `(sample)` sudah ada) |
| Meta baris kolom, full | `decimal · missing 0 · distinct 3,412` | **tidak berubah** |
| Detail `Distinct`, sampled | `3,412 · sample` | `≥ 3,412 · sampled` |
| Detail `Distinct`, full | `3,412` | **tidak berubah** |
| Tooltip/help sampled | — | `Lower bound from a sample of 10,000 of 248,310 rows.` (tooltip/`help`, bukan caption) |
| Hint detail | — | **tidak ada baris/caption baru** — tooltip/`help` saja (`Lower bound from a sample…`) |
| Accessible value sampled | `Distinct 3,412, sample` | `Distinct at least 3,412, sampled from 10,000 of 248,310 rows.` |
| Accessible value full | `Distinct 3,412` | **tidak berubah** |

Aturan:
1. `≥` **hanya** saat `statLabel.isSampled == true`; full profile tidak pernah `≥`.
2. `sampled` hanya pada **detail** `Distinct`; meta tetap memakai `(sample)` yang sudah ada,
   tanpa `· sampled` kedua. Label chip `~ sampled` tetap FROZEN.
3. Angka tetap mono 12; `≥` memakai glyph teks (bukan ikon), jadi terbaca VoiceOver sebagai
   "at least".
4. Jangan menambahkan `≥` pada min/max/top values; itu statistik dengan kontrak sendiri.
5. Low-cardinality sampled **tetap** `≥ 5` — sampel tidak membuktikan 5 adalah total.
6. `rowsScanned`/`rowsTotal` diambil dari `ProfileResult.basis` (bukan angka hard-code).
7. **Tooltip-only:** jangan menambah caption/hint line baru; `lineLimit(1)` di meta tidak boleh
   terpotong. Tambahan hanya `≥ ` (2 karakter) pada meta — ukur snapshot 320 px; bila terpotong,
   pertahankan `distinct 3,412` di meta dan taruh lower bound di detail/tooltip.

## 3. Di mana (tanpa layout baru)

| Lokasi | File | Perubahan |
|---|---|---|
| Meta baris kolom | `Sources/ExploreUI/InspectorView.swift` `metaLine` | ganti `distinct \(count)` → `distinct \(presentation.metaDistinctText(profile))`; tambah `.help` di baris |
| Detail key-value | `Sources/ExploreUI/InspectorView.swift` `detail` (`KeyValueRow("Distinct", …)`) | tetap memakai `distinctText`; `.help` (tooltip) — **tanpa caption/hint line** |
| Presentasi teks | `Sources/ExploreUI/Formatting.swift` | **dua** fungsi: `metaDistinctText` → `isSampled ? "≥ \(count)" : count`; `distinctText` → `isSampled ? "≥ \(count) · sampled" : count` |
| Accessible label/value | baris & detail | value eksplisit "at least … sampled from N of M rows" |

Tidak ada perubahan pada `ProfileStatistic`, `ProfileLabel`, engine, schema, layout, atau
`docs/design/explore/` selain catatan addendum ini. Satu-satunya perubahan visual = teks
`≥ ` pada meta (diuji `lineLimit(1)` 320 px) dan `· sampled` pada detail; tanpa baris baru.

## 4. Bukti yang wajib saat `[UI]` P6-005

- Unit test copy: meta sampled → `distinct ≥ 3,412` (tanpa `· sampled`); detail sampled →
  `≥ 3,412 · sampled`; full (keduanya) → `3,412` (tidak ada `≥`).
- Test low-cardinality sampled (5 nilai) tetap `≥ 5`.
- AX audit native: nilai terbaca "at least …", tooltip/help tersedia.
- Snapshot light/dark list + detail di 320 px; pastikan meta `lineLimit(1)` tidak terpotong;
  tidak ada baris/caption baru.
- Tidak ada perubahan pada sorting/filter/selection.

## 5. Open question

| # | Pertanyaan | Rekomendasi |
|---|---|---|
| Q-P4 | Apakah copy `≥N · sampled` disetujui (menggantikan `N · sample`)? | **DIRATIFIKASI** — meta `≥N`, detail `≥N · sampled`, tooltip-only |
