# Workspace — Token Mapping

> **Card:** TASK-P3-DESIGN · Semua nilai dari `docs/design/tokens.md` (FROZEN). **Tidak ada token
> baru, tidak ada hard-code warna.** Node color/icon table diambil persis dari `tokens.md` §2–§3.
> Verifikasi nama SF Symbol dilakukan saat implementasi (A1), bukan diingat.

---

## 1. Region & permukaan

| Elemen | Token | Catatan |
|---|---|---|
| Window background | `color/background` | di belakang toolbar/panel |
| Toolbar | `color/surface` + border bawah `color/border` | tinggi `control/toolbar-height` 52 |
| Sidebar / Inspector | `color/surface` | pemisah 1px `color/border` (`VerticalDivider`) |
| Canvas area | `color/surface-muted` + titik grid `color/border` @ 40% | grid = dekoratif, bukan informasi |
| Panel title | `type/section` + `text-primary` | |
| Hint panel | `type/caption` + `text-secondary` | bukan `text-tertiary` (§1 catatan N-6) |
| Separator | `color/border` | |
| Focus ring | 2px `color/accent`, offset 1px | `focusRing` modifier existing |
| Selected node | border 2px `color/accent` + fill `accent-muted` (12/22%) | `selection/node` |
| Hover node | border `color/border` → `text-secondary`? | cukup border 1px + shadow/tidak ada; hover bukan kontrak |
| Disabled control | `text-tertiary` + opacity | hanya disabled/placeholder |

## 2. Node card (§3.3)

| Elemen | Token |
|---|---|
| Card surface | `color/surface` (terpilih `color/surface-elevated` + `accent-muted`) |
| Border | 1px `color/border`; terpilih 2px `color/accent` |
| Left type bar | 3px `node/<kind>` (tokens §2) |
| Icon | 22px, warna `node/<kind>`, SF Symbol tokens §2 |
| Title | `type/body` semibold? → `type/section` 13 semibold, `text-primary`, 1 baris + ellipsis |
| Summary | `type/caption` 11, `text-secondary`, 1 baris + ellipsis |
| Counts | `type/mono` 12, `text-secondary` (`7,992 × 12`) |
| Status badge | dot 8px + label caption; warna state tokens §3; teks status memakai `*-text` bila sebagai teks |
| Warning icon | 11px `color/warning` (`exclamationmark.triangle.fill`) — warna bukan satu-satunya makna |
| Port | circle 8px `color/surface` + border 1.5px `color/text-secondary`; target valid saat connect = `color/accent` |
| Edge | 1.5px `color/text-secondary` @ 70%; terpilih/aktif `color/accent` 2px; edge invalid sementara putus-putus `color/error` |
| Running | spinner 10px `color/accent` menggantikan dot; label "running" |
| Disabled | kartu opacity 0.55 + label `disabled · bypass` |

## 3. Status eksekusi (tokens §3)

| Status | Dot/ikon | Teks (chip/outline) |
|---|---|---|
| idle | lingkaran kosong `text-tertiary` | `text-secondary` |
| queued | jam `accent` | `text-secondary` |
| running | spinner `accent` | `text-secondary` |
| succeeded | checkmark `success` | `success-text` |
| succeededWithWarnings | triangle `warning` | `warning-text` |
| failed | xmark.octagon `error` | `error-text` |
| cancelled | stop.circle `text-secondary` | `text-secondary` |
| stale | arrow.clockwise `warning` | `warning-text` |
| disabled | circle.slash `text-tertiary` | `text-tertiary` |

Tidak ada state yang dikomunikasikan hanya dengan warna: selalu ikon + label teks (node badge,
outline row, inspector banner).

## 4. Inspector (§3.4)

| Elemen | Token |
|---|---|
| Header title | `type/title` 16 semibold `text-primary` |
| Kind subtitle | `type/caption` `text-secondary` |
| Tab aktif | `accent-text` + underline 2px `accent`; non-aktif `text-secondary` |
| Section heading | `type/section` `text-primary` |
| Field label | `type/caption` `text-secondary` |
| Field surface | `surface` + border `border`; fokus `accent` ring |
| Validation error | banner tint `error` 12% + border 35% + `error-text` |
| Warning | banner tint `warning` 12% + `warning-text` |
| Apply (primary) | `accent-control` + `accent-contrast`; disabled = surface-muted + tertiary |
| Revert/Preview (secondary) | surface + border; teks `text-primary` |
| Before/after numbers | `type/mono` 12; panah `→` `text-secondary` |
| Preview table header | `surface-muted`, `type/caption` semibold, `text-secondary`, 30px |
| Preview row | 28px; null `text-tertiary` + icon `minus`; empty `""` mono `text-secondary`; invalid `warning-text` + `⚠` |
| Diagnostics code | `type/mono` 12 `text-secondary`; message `type/body` |
| Many-to-many warning | banner warning + ikon, bukan warna saja |

## 5. Toolbar & sidebar

| Elemen | Token |
|---|---|
| Project title | `type/title` `text-primary` |
| Save status | `type/caption` `text-secondary` (`Session only · not saved`) |
| Primary button | `accent-control`/`accent-contrast`, tinggi 28 (toolbar) |
| Secondary button | surface + border, tinggi 22/28 |
| Icon button | 24×24 hit target, ikon 12–13px `text-secondary`; hover `text-primary` |
| Divider | `border` 1×22 |
| Sidebar section heading | `type/section` + count mono |
| Source row | 28px; nama body; meta mono caption; selected `accent-muted` |
| Outline row | 26px; indikasi level via leading 12/24; ikon kind; status dot; selected `accent-muted` + `accent-text` judul? teks tetap `text-primary` |
| Badge count | pill `surface-muted`, `type/mono` 12 |

## 6. Chart / visual lain

Tidak ada chart di slice P3. Histogram/profile tetap di Explore (P2).

## 7. Aturan implementasi

1. `DesignTokens` (ExploreUI) dipakai ulang untuk semua warna/tipe/spasi/radius.
2. Tabel `NodeStyle` baru di `WorkspaceUI` memetakan `NodeKind → (hex, symbol, label)` dengan nilai
   **persis** `tokens.md` §2; tidak ada warna literal lain di view.
3. `NodeExecutionStatus → NodeStatusStyle` memakai tokens §3.
4. Setiap view menerima `Palette` dari environment; snapshot light/dark memakai palette eksplisit.
5. Warna transparan dihitung dari token via `.opacity()`; tidak ada rgba literal baru.
