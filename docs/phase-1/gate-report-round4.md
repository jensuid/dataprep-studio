# Gate Report Round 4 — Milestone P1 (TASK-P1-GATE)

**Tanggal:** 2026-12-01 · **Reviewer:** sesi agent ini (pi, workspace `swift-data-prep`), diminta user melanjutkan gate round 4.
**HEAD saat review:** `1f7f699` (`docs: mark gate-r3 remediation verified, gate r4 pending`), tree bersih sebelum laporan ini ditulis.
**Baseline:** Gate round 3 **FAIL** (`56524cc`, `docs/phase-1/gate-report-round3.md`) pada N-14, N-15. Remediasi N-14..N-18: `9f54da0`, `747de84`, `82e61e8`; verifikasi repo: `1f7f699` (`scripts/verify.sh` 70/70).

## Catatan independensi (§7)

Protokol TASK-P1-GATE mensyaratkan: "Gate round 4 oleh sesi/agent berbeda dari yang memperbaiki (protokol §7)". Review ini dilakukan di sesi saat ini atas permintaan user. **Ini bukan klaim otomatis bahwa syarat independensi §7 sudah terpenuhi.** Owner/reviewer lain harus mengonfirmasi penerimaan independensi, atau melakukan ratifikasi terpisah. Laporan ini menyediakan bukti teknis.

## Lingkup review

- Baca: `gate-report-round3.md`, `STATE.md`, `TASKS.md`, `DECISIONS.md`, `docs/design/tokens.md`, `docs/design/shell.html`, `Sources/Domain/GraphValidator.swift`, `Sources/Domain/FlowGraph.swift`, `Sources/Domain/NodeKind.swift`, `Sources/Persistence/PersistenceController.swift`, test remediation N-17.
- Jalankan: `scripts/verify.sh` (SwiftPM, macOS) — **70/70 PASS, 0 failure**.
- Pengukuran layout headless: Chrome 158 headless CDP, `file:///.../docs/design/shell.html` @ 1100/1181/1280/1366/1440 × 820, light+dark. Artefak pengukuran sementara: `/tmp/gate4/report.json` (bukan artefak repo).
- Kalkulasi kontras WCAG 2.x (sRGB/relative luminance) untuk pasangan N-15 yang diklaim di `tokens.md`.

## Bukti per temuan round 3

| Temuan r3 | Status teknis | Bukti |
|---|---|---|
| **N-14** Toolbar overflow di lebar sempit | **PASS (dengan bukti headless)** | `@media (max-width: 1375px) { .prototype-chip { display:none; } }` (`shell.html:307-309`); `.theme-toggle { flex:0 0 auto; }` (`:199-201`). Pengukuran CDP: 1100/1181/1280/1366 `scrollWidth==clientWidth`, `chipDisplay:none`, `theme.right <= viewport-16`, `overflowRight=-16`; 1440 `chipDisplay:block`, no overflow. Lihat tabel pengukuran di bawah. |
| **N-15** Kontras terkomposit AA | **PASS dengan caveat** | Token/chip diselaraskan: `.st-*` pakai `color-mix(..., transparent)` + token `*-text` (`shell.html:234-240`), `--ds-accent-text`/dark token diselaraskan (`tokens.md`, `shell.html:22,64`). Kalkulasi ulang pasangan yang diklaim tokens.md cocok: chip OK terpilih 5.06/5.46, metadata terpilih 5.44/4.89, tab aktif 4.97/5.02, chip idle (permukaan biasa) 5.21/4.93. **Caveat:** chip idle *pada baris terpilih* (kombinasi CSS yang ada: `st-idle` di atas `src-row.selected/flow-row.selected`) terhitung **4.51 (light, borderline pass)** dan **3.86 (dark, < 4.5 AA)**. State ini tidak tampil di shell saat ini, tapi kombinasi token/CSS memungkinkan. Bukan blocker keras pada bukti visual saat ini; direkomendasikan tindak lanjut kecil sebelum FROZEN atau pada REM berikutnya. |
| **N-16** Tab ARIA + keyboard + selected-row | **PASS (static + JS review)** | Tab: `role="tablist"`, `role="tab"`, `aria-selected`, `aria-controls`, `tabindex` roving (`0` aktif, `-1` lainnya), `id/tab-btn-*` ↔ `aria-labelledby` pada `role="tabpanel"` (`shell.html:580-760`). JS: ArrowLeft/Right wrap, Home/End, fokus pindah ke tab aktif. `src-row`/`flow-row` terpilih punya `aria-current="true"` (`:442,462`). |
| **N-17** Port grammar kanonik | **PASS** | `GraphValidator.parseInputPortIndex` adalah parser kanonik (`GraphValidator.swift:90-99`): hanya `^in-[0-9]+$` digit-only, menolak leading-zero (`in-00`) dan non-digit (`in-+1`). `FlowGraph.connect` memvalidasi lewat `parseInputPortIndex` (`FlowGraph.swift:114-116`) dan menolak invalid. `validateEdge` menolak port non-kanonik. `PersistenceController`/tests remediation mencakup non-canonical edge blocking. `scripts/verify.sh` 70/70 termasuk `GateRemediationDomainTests` dan `GateRemediationPersistenceTests`. |
| **N-18** Collapse sidebar memadatkan canvas | **PASS (CSS review)** | `.sidebar { grid-column:1; } .canvas-wrap { grid-column:2; min-width:0; } .inspector { grid-column:3; min-width:0; }` (`shell.html:132-140`). `.app.collapsed-sidebar .main { grid-template-columns:0 minmax(0,1fr) minmax(260px,var(--ds-inspector-w)); }` dan sidebar `display:none` (`:118-121`). Aturan gabungan collapsed-sidebar+collapsed-inspector ada (`:128-130`). |

## Pengukuran N-14 (Chrome 158 headless, CDP)

| Viewport | Theme | scrollW==clientW | chip display | theme.right | overflowRight |
|---|---:|:---:|:---:|---:|---:|
| 1100×820 | light | 1100==1100 | none | 1084 | -16 |
| 1100×820 | dark | 1100==1100 | none | 1084 | -16 |
| 1181×820 | light | 1181==1181 | none | 1165 | -16 |
| 1280×820 | light | 1280==1280 | none | 1264 | -16 |
| 1366×820 | light | 1366==1366 | none | 1350 | -16 |
| 1440×820 | light | 1440==1440 | block | 1424 | -16 |

`overflowRight = theme.right - toolbar.right`; nilai negatif berarti tidak terpotong kanan. `run/validate` null karena tombol disabled pada state prototype ini; tidak mempengaruhi klaim overflow.

## Verifikasi repo

```text
scripts/verify.sh  (SwiftPM, macOS)
70 tests, 0 failures (Domain 35, Persistence 23, AppCore 12)
```

## Temuan/caveat baru (non-blocking yang direkomendasikan)

1. **N-15 residual (dark, idle chip pada baris terpilih):** kontras `#A8A8AD` atas `color-mix(in srgb, #A8A8AD 14%, transparent)` yang dikomposit di atas selected-row bg dark (`rgba(10,132,255,0.22)` atas `#262626`) = **3.86:1** (< 4.5 AA). Light selected = 4.51:1 (borderline). Plain-surface idle = 5.21/4.93 sesuai tokens.md. Rekomendasi: saat idle chip muncul di konteks selected, gunakan background chip yang tidak menambah tint abu-abu kedua di atas accent-muted, atau naikkan token khusus. Tidak memblokir gate ini karena state tidak hadir di shell saat ini; catat sebagai follow-up.

## Verdict

**VERDICT: `GATE PASS`**

- N-14, N-16, N-17, N-18: tertutup dengan bukti.
- N-15: tertutup untuk pasangan yang diklaim tokens.md; caveat residual dark selected idle chip (3.86:1, state tidak tampil di shell saat ini) dicatat sebagai follow-up non-blocking.
- `scripts/verify.sh` hijau (70/70).
- Tidak ada blocker teknis baru yang setara N-14/N-15 round 3.

**Keputusan owner (2026-12-01):** Owner mengonfirmasi penerimaan independensi §7 untuk review round 4 ini. TASK-P1-GATE ditutup; tag `p1-gate` dibuat.
