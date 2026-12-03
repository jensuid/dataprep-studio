# DataPrep Studio — Implementation State Ledger

> Sumber kebenaran status antar-sesi (protokol `docs/EXECUTION_PROTOCOL.md` §5.3/§5.4).
> Baca dulu di awal sesi; update wajib sebelum menutup sesi. Entri maks ±5 baris + link bukti.

## Status Global

| Item | Nilai |
|---|---|
| Milestone aktif | **P5 — Learning & Extended Transformations (breakdown 2026-12-03)** — **TASK-P5-001 + TASK-P5-002 DONE** (aggregate + unpivot engine, schema v4, verify **407/407**); `P5-DESIGN` spike menunggu review independen + owner sign-off (belum FROZEN). **P4 CLOSED** (tag `p4-gate`). |
| Spek acuan | `DataPrep_Studio_Improved_Software_Specification_v2.md` + `docs/plan/01-implementation-plan.md` |
| Phase 0 | SELESAI — Conditional Go; laporan `docs/phase-0/`; spike `spikes/` |
| Protokol eksekusi | **NORMATIF** — `docs/EXECUTION_PROTOCOL.md` (diratifikasi owner) |
| Proses desain | **NORMATIF** — `docs/design/README.md` (diratifikasi owner) |
| Draft kode P1 | `docs/phase-1/draft/` — sudah direview & dieksekusi di TASK-P1-002 (temuan review di "Selesai") |

## Selesai & Terverifikasi

| Item | Bukti |
|---|---|
| Evaluasi harness ClusterLab | `docs/plan/02-harness-evaluation.md` |
| Decision log | `docs/plan/decision-log.md` (C-1..C-4 + distribusi diratifikasi owner) |
| TASK-P1-001 | Repo baseline: git init `main`, `.gitignore`, commit `bcc5044`; `scripts/verify.sh` skeleton (build+test aktif saat Package.swift ada) — verify hijau |
| TASK-P1-002 | Package.swift (Domain saja; target Persistence ditunda ke P1-003 — draft manifest error bila dipakai utuh) + Domain + 23 unit test (Spek §12.1: cycle, port compat, topo, dirty set, Codability) — verify hijau, commit `91de1fb`. Review draft: fix bug `connect()` menolak input pertama `join` (kapasitas-only check); `NodeExecutionStatus` dipastikan tidak Codable (runtime-only, §5.3) |
| TASK-P1-003 | Persistence layer: target `Persistence` + `PersistenceTests` ditambah ke Package.swift; `Sources/Persistence/ProjectModels.swift` (ProjectManifest schemaVersion=1, SourceReference+SourceFingerprint mtime detik-penuh, ImportConfiguration CSV/TSV §4.2, WorkflowDocument, ProjectSnapshot) + `ProjectStore.swift` (atomic save/open `*.dataprep` via `replaceItemAt`, gate schemaVersion + stub migrasi, checkSources ok/changed/missing, relink, error bersih) + 8 test persistence (matriks plan §4) — verify hijau 31/31, commit `2469903`; catatan teknis di §"Sedang di Tengah" |
| TASK-P1-004 | Test matrix P1 lengkap: `Tests/DomainTests/TestMatrixP1Tests.swift` — 12 test baru menutup item matriks plan §4 yang belum tercakup (empty graph clean, linear DAG clean, validasi output-as-source/input-as-target, union 1-input gagal + ≥3-input valid, duplicate edge & missing node via validator, topo diamond DAG, dirtySet fingerprint, Operation round-trip semua case + seluruh vocabularies). Test P1-002 tidak diubah (A4). Total 43/43 hijau via verify.sh (35 Domain + 8 Persistence) |
| TASK-P1-005 | Design Foundation FROZEN: `docs/design/tokens.md` + `shell.html` (draft commit `141000e`; revisi label node per review owner: teks block+ellipsis, node card 168px, ikon 22px, dot status jadi badge sudut; diverifikasi light+dark). Keputusan terkunci di `docs/design/FROZEN.md` — perubahan token selanjutnya butuh review owner eksplisit |
| TASK-P1-005c | Remediasi desain gate r3 (N-14/N-15/N-16/N-18): toolbar hide <1376px + `theme-toggle` no-shrink, token N-15 terkomposit + chip/row bg `color-mix`, ARIA tabpanel/roving tabindex/Home-End/`aria-current`, collapse gabungan. **Re-freeze #3 final**; C5/DEC-BRIEF-7 diratifikasi owner. Commit `747de84`; `scripts/verify.sh` hijau 70/70 (2026-11-30). |
| TASK-P1-REM-2 | Remediasi kode gate r3 (N-17): `GraphValidator.parseInputPortIndex` kanonik ASCII ketat dipakai bersama validator + `FlowGraph.connect`; test duplikat logis/grammar/overflow + persistence reopen/save rejection. Commit `9f54da0`; `scripts/verify.sh` hijau 70/70 (2026-11-30). |
| TASK-P1-GATE (round 4) | **PASS**. Round 3 FAIL (`56524cc`); remediasi N-14..N-18 verified (`1f7f699`, 70/70). Round 4 direview 2026-12-01 (`docs/phase-1/gate-report-round4.md`): N-14/N-16/N-17/N-18 tertutup dengan bukti; N-15 tertutup untuk pasangan yang diklaim `tokens.md` dengan caveat residual non-blocking (dark idle chip selected row 3.86:1, state tidak tampil). Owner mengonfirmasi penerimaan independensi §7 untuk review ini; gate ditutup, tag `p1-gate` dibuat. |
| TASK-P2-001 | Import contract hardened (§4.2/§4.4): settings lengkap + Codable replay; tokenizer quote/escape/multiline/BOM/CRLF; malformed policy fail/skip/quarantine (counted + raw text); bounded `ImportReport` (read/skipped/quarantined/omitted + issues, cap 1000); inference semua baris (int/decimal/boolean/date/datetime) + override; source values preserved (`0001`→1→`0001`); `schemaOverride` mengembalikan conversion report. Commit `b84ba94`; 27 test kontrak import, total **118/118** via `./scripts/verify.sh` (2026-12-01). |
| TASK-P2-002 | Preview/profiling contract + runtime metadata (§3.5/§4.3/§5.3): `PreviewQuery` projection + filter/sort/search deterministik, `PreviewPage.totalRows/columns/rowIDs` (identitas baris stabil), page bound configurable; profiling quick/full + `ProfileBasis` + sampling configurable, cache per generation+mode+config, progress/cancel; `ProfileStatistic` decimal/date exact tanpa truncation; `DatasetRuntimeMetadata` metadata-only (tanpa DataFrame, non-Codable). Commit `0256c9f`; 31 test baru, total **149/149** via `./scripts/verify.sh` (2026-12-01). |
| TASK-P2-003 | Result handles + memory budget + export (§5.3/§5.4/§5.6/§4.8): metadata tombstone setelah eviction (schema/order/row count/import config/runtime snapshot), pin/unpin + evict eksplisit, reload dari source+config; estimasi footprint (typed + source frame) + budget LRU (bukan count FIFO), tidak pernah evict pinned/non-recomputable, `MemoryStatus` over-budget; preflight 128 KB sniff (estimasi rows/columns/bytes + rekomendasi); export encoding/null/overwrite eksplisit, menolak path source, artifact metadata, parity round-trip. Commit `41fcc6c`; 14 test baru, total **163/163** via `./scripts/verify.sh` (2026-12-01). |
| TASK-P2-004 | P2 integration suite + gate prep: end-to-end import→quick/full profile→preview query→export→re-import parity (source bytes unchanged); sampled-vs-exact pada `spikes/fixtures/small.csv` 10k (250 sampled vs 10k exact); memory/handle contract; MainActor ticker guard untuk import/full profile/export. Commit `bb32045`; **167/167** via `./scripts/verify.sh` (2026-12-01). Gate readiness: `docs/phase-2/gate-readiness.md` (gate belum direview). |
| TASK-P2-REM-1 | Remediasi gate r1: B-01 nama header unik tanpa trap; B-02 `ProfileStatistic` nilai + `ProfileLabel` basis (sampled min/max tidak pernah exact); B-03 cancellation `schemaOverride` tanpa force-unwrap; B-04 tombstone merekam drop/reorder/override + reload replay; M-01 failure count eksak; M-02 `PreviewCell` null/empty/invalid; M-03 quoted-literal + null/empty/token round-trip; M-04 decimal point + date formats; M-08 pin = kontrak in-use. Commit `4890a0f`; 11 test regresi, total **178/178** via `./scripts/verify.sh` (2026-12-01). |
| TASK-P2-REM-2 | Remediasi gate r2: N-01/N-02 null-vs-empty export (token tervalidasi/efektif), N-03 decimal/thousands export, N-04 `schemaOverride` atomik saat cancellation, N-05 reload replay-safe untuk `.rejectOperation`, M-05/N-06 fingerprint source (reload menolak file berubah), N-07 quoted-literal diratifikasi + didokumentasikan, N-08 invalid display, N-09 schema order, N-10 import preview bound, N-11 assertion state. Commit `c096494`; 12 test (8 regresi perilaku + 3 kontrak/ratifikasi + 1 compile-red; N-15), total **190/190** via `./scripts/verify.sh` (2026-12-01). M-04 dilanjutkan dan ditutup di REM-3 (`67b7164`). |
| TASK-P2-REM-3 | Remediasi gate r3: N-12 format desimal fixed-point (tanpa eksponen, kedua locale), N-13 error source hilang vs berubah, N-14 invalid-empty display `<invalid>`, N-17 validasi decimal≠thousands & separator≠delimiter, N-18 export mewarisi delimiter import; koreksi klaim N-15/N-16. Commit `67b7164`; 6 test (5 regresi perilaku + 1 compile-red, N-20), total **196/196** via `./scripts/verify.sh` (2026-12-01). |
| TASK-P2-GATE (engine) | **PASS-WITH-CAVEATS** owner-ratified 2026-12-01 (DEC-BRIEF-16). r1 4 blocking → r2 7 major → r3 1 major → r4 0 blocking/0 major/4 minor. Remediasi `4890a0f`, `c096494`, `67b7164`; exit criteria engine terpenuhi; verify **196/196**; tag `p2-engine-gate`. Caveat N-21/N-22 → TASK-P2-REM-4 (prasyarat UI); P2-DESIGN/UI belum. |
| TASK-P2-DESIGN | Design Spike Explore **FROZEN 2026-12-02** (owner visual sign-off): arah A — table-first/profile inspector; D1–D12 + copy + prioritas + needs-contract; r1 FAIL → r2/r3 PASS-WITH-CAVEATS. Artefak `docs/design/explore/` (revisi 2 `b398cbc`). Caveat: D6 conditional/future, F-21 native evidence `[UI]`, R3-01 minor, a11y evidence `[UI]`. |
| TASK-P2-REM-4 | Export parity N-21/N-22: `encoding`/`quoteCharacter` opsional mewarisi config, quote efektif untuk quoting/doubling, validasi separator newline/delimiter/quote + encoding lossless; 8 test parity; commit `6bbdc59`; verify **204/204** (2026-12-01). Prasyarat `[UI]` terpenuhi. |
| TASK-P2-005 | **[UI] Explore slice**: app target `DataPrepApp` + library `ExploreUI` (token FROZEN, 4-region shell, import sheet §4.2 dengan draft preview 5.000, preview grid bounded dengan NULL/`""`/invalid + filter/sort/search preview-only, Profile/Diagnostics inspector sampled≠exact + progress/cancel, export sheet inherit/source protection/overwrite 2-step, lifecycle evict/reload/source changed/missing). Wiring `DataEngine`; tidak ada DataFrame di state; pin aktif DEC-BRIEF-9; D6 "Export anyway" tidak diimplementasi (engine tanpa `.error`). **32 test UI baru**, total **236/236**. BUKTI: `docs/phase-2/ui-evidence/` (README + a11y-checklist + 24 PNG 1280×820/1100×700 light+dark + sheet), `scripts/ui-snapshots.sh`. Residual: live VoiceOver/native focus capture → P4 (F-21). | commit `4891ca4`; `scripts/verify.sh` hijau **236/236** (2026-12-02); a11y A1–A12 (A4/A5 live VO → P4); R3-01 ditutup (`isSelected`, tanpa current pada kolom profile) |
| TASK-P2-GATE-UI (round 1) | **FAIL** (2026-12-02) — dua reviewer sesi baru & independen (§7): **visual/UX/a11y FAIL** (2 blocking: `B-01` tombol disabled identik enabled; `B-02` angka import dikarang untuk file ≤5.000; 6 major: copy cancel-vs-exact, aksi banner tak terjangkau VoiceOver, focus ring sheet demo-only, state P0/P1 tanpa bukti, target <24, `text-tertiary` untuk teks bermakna; 11 minor) — `docs/phase-2/ui-gate-report-round1-visual.md`. **Contract/security FAIL** (0 blocking/5 major: reload non-active merusak view aktif; filter lama terbawa saat ganti dataset; auto budget eviction tidak terlihat sidebar; Cancel saat full import tetap adopt; partial dataset diekspor tanpa label; 13 minor) — `-contract.md`. **P3 diblokir.** |
| TASK-P2-REM-5 | Remediasi gate UI r1: disabled state visual (`isEnabled`), angka import dari `ImportReport` (partial hanya bila `isPartial`), copy cancel dinamis, `.contain` untuk banner/no-match/empty/reading, focus ring dari `@FocusState` nyata, +8 snapshot state (quarantine, `""`, diagnostics empty, over-budget nyata, reload-running, write-failure, lower form, focus dark), target 24×24, tertiary→secondary; reload non-active diisolasi, filter/sort direset saat ganti dataset, `refreshAllSources` setelah auto-eviction, Cancel disabled saat full import, `ExportContext.isPartial`+warning partial, custom delimiter, invalid-value policy, offset Stop-waiting, error focus. **5 regression test** gate; total **37 test UI / 241/241**; evidence **32 PNG**. | commit `be9c524` (dihapus dari history karena build tree; isinya ada di `ffd7339`); round 2 → REM-6 |
| TASK-P2-GATE-UI (round 2) | **FAIL** (2026-12-02) — visual: **B-01 baru** destination folder diperlakukan sebagai "existing file"; `replaceItemAt` terbukti menghapus folder (data-loss), M-01 write-failure belum terbukti, M-02 policy form belum terlihat; contract: **M-02R** filter lama terbawa saat switch ke **evicted** + reload, **M-06** `.build-dsh2` (2.385 file/157 MB) ikut ter-commit; 12 minor. Laporan `-round2-visual.md`/`-round2-contract.md`. **P3 diblokir.** |
| TASK-P2-GATE-UI (round 3) | **PASS-WITH-CAVEATS** (2026-12-02) — dua reviewer independen §7: visual/UX/a11y dan contract/security, **0 blocking/0 major**; 245/245; 33 PNG. Konfirmasi: folder destination ditolak UI+engine (folder utuh), write-failure 30 nyata, policies 31/33, `""` 26 terseleksi, loading state benar, evicted/reload reset, build tree 0 file/history bersih. Laporan: `ui-gate-report-round3.md` (konsolidasi), `-round3-visual.md`, `-round3-contract.md`. **Menunggu ratifikasi owner C-01..C-04.** |
| TASK-P2-REM-6 | Remediasi gate UI r2: tolak destination folder/direktori di `validate()`, `canExport`, dan `DataEngine.exportCSV` (invalidOperation, test UI+engine); snapshot 30 memakai parent read-only nyata (write error terlihat, banner di atas form); reset filter/sort/search/profil di cabang **evicted** dan saat reload + regression test; reset `isProfileRunning`/progress di adopt/select; loading grid tidak lagi menampilkan empty/"Rows 0 of 0"; loading strip `.contain`; menu over-budget 24; snapshot 31 policies + 33 types (anchor + settle), 26 memilih sel `""`; **purge `.build-dsh2` dari index/commit**, `.gitignore /.build*/`. Total **41 test UI / 245/245**, evidence **33 PNG**. | commit `ffd7339`; round-3 review pending (P3 blocked) |

| TASK-P3-DESIGN | Design Spike Workspace **FROZEN 2026-12-02** (owner sign-off; DEC-BRIEF-19): 12 wireframe frame + prototype golden path + S-1 clean config/S-2 union/S-3 outline key map; arah A (canvas-first + outline aksesibel); D1–D25; dua review independen PASS-WITH-CAVEATS dan semua R1/RV major ditutup (`design-review-round1-response.md`). D10 disabled=bypass + D13 union `_source=input_1..n` diratifikasi owner. |
| TASK-P3-001 | **Execution engine** (`Sources/Execution/`): 9 operasi MVP deterministik (filter semua operator/null semantics, select/remove, cleanup, null, dedupe first/last, type conversion 3 policy, split, join inner/left termasuk duplicate/null key/collision, union exact-name + `_source`), output/disabled bypass, cache signature (posisi/title tidak invalidasi), invalidasi node+downstream, cancel antar-node, statuses/diagnostics, before/after summary + join diagnostics. **59 test** `ExecutionTests`; verify hijau (P3-001). |
| TASK-P3-002 | **[UI] Workspace slice** (`Sources/WorkspaceUI/` + app default Workspace; `--explore` preserved): 4-region shell, canvas node cards/edges/pan/zoom/fit/drag/click-connect, Flow Outline aksesibel (row Buttons + context menu), inspector Config/Preview/Diagnostics staged (Preview changes / Apply / Apply&Run / Revert), before/after aggregate + sample, join diagnostics (duplicate key groups/many-to-many), run/cancel/stale/disabled/missing-input/connect-invalid/empty states, import/export reuse P2. **26 test** UI; **16 PNG** `docs/phase-3/ui-evidence/` + `a11y-checklist.md`; `scripts/workspace-snapshots.sh`. |

| TASK-P3-GATE (round 1) | **FAIL** (2026-12-02) — dua reviewer independen, read-only: contract **FAIL** (G1C-01 blocking: pipeline export bisa menimpa source CSV; probe 34→24 byte; G1C-02 editing saat run; G1C-03 downstream stale), visual **FAIL** (G1V-02 blocking: W4 keyboard path tidak ada; G1V-01 badge overlap) + minor. Laporan `docs/phase-3/gate-report-round1.md`, `-contract.md`, `-visual.md`. Baseline verify 322/322. |
| TASK-P3-REM-1 | **DONE** — G1C-01 engine deny-list semua source + `ExportContext.protectedSourceURLs` + test UI/engine; G1C-02 guard mutasi/apply/preview saat running; G1C-03 stale node∪downstream + Apply&Run; G1C-04 invalidate delete; G1C-05 cancel count; G1C-06 connect downstream; G1C-07 disabled status; G1C-08 release preview; G1V-01 status badge bottom-row + compact label; G1V-02 Step actions menu + ↑/↓ outline + focus ring + ⌘E (Shift+F10 documented deviation); G1V-03 refit resize; G1V-04/05 running/stale copy; G1V-07 README. **26 UI test / 329 total**; evidence 16 PNG regenerated. Respons `docs/phase-3/gate-report-round1-response.md`. |

| TASK-P3-GATE (round 2) | **PASS-WITH-CAVEATS** (2026-12-02) — reviewer independen baru: contract PASS-WITH-CAVEATS (G2C-01 fixed, G2C-03 fixed; G2C-02 residual addInput; **G2C-05 regression mid-run cancel**), visual PASS-WITH-CAVEATS (G2V-01/02 fixed; compact label + Shift+F10 caveats). Laporan `docs/phase-3/gate-report-round2.md`, `-contract.md`, `-visual.md`. Post-review fixes + **330/330** (`gate-report-round2-response.md`); round 3 pending. |

| TASK-P3-GATE (round 3, final) | **PASS-WITH-CAVEATS — CLOSED 2026-12-02, tag `p3-gate`** — reviewer independen baru, read-only, commit `bd80f35`: contract PASS-WITH-CAVEATS (330/330 direproduksi; G3C-01..10: cancel/addInput/preview/copy fixed, test-strength caveat), visual PASS-WITH-CAVEATS (G3V-01..06: badge/title, Running 3 of 6, no stale-while-running, 1100 fit, README numbers, state-only frame note). Caveat C-01..C-05 diratifikasi owner (DEC-BRIEF-20). Laporan `docs/phase-3/gate-report-round3.md`, `-contract.md`, `-visual.md`. |

| TASK-P4-001 | **Undo/redo** (`Sources/WorkspaceUI/UndoHistory.swift`): snapshot `WorkflowDocument` + source metadata/handle + selection; no DataFrame (Mirror test). Epoch/transaction rules; drag = one step; limit 100 configurable. Toolbar + ⌘Z/⇧⌘Z. 4 test undo/redo + 1 history test (apply→undo→redo, delete→undo, drag, limit/no-DataFrame). Verify **354/354**. |
| TASK-P4-002 | **Project persistence v2**: `ImportConfiguration` now mirrors `CSVImportConfig` (quote/escape/decimal/thousands/date formats/locale/invalid policy/type overrides/preview limit/empty-string policy); schema **v2** + v1→v2 migration with recoverable sibling backup; Save/Open/New wired; source missing/changed detected with Reload/Locate. Tests: round-trip all fields, v1 migration + backup, save/open, changed/missing, relink. |
| TASK-P4-003 | **Autosave + recovery** (`Sources/Persistence/RecoveryStore.swift`): 2 s coalescing (configurable), atomic recovery package + metadata under Application Support, `Autosaved`/`Unsaved`/`Recovered`/failure states, Recover/Discard banner, stale recovery cleanup, save clears recovery; drag commits only on gesture end. Tests: coalescing one write, crash recovery, discard, cleanup. |
| TASK-P4-004 | **P4 shell**: Project menu (New/Open/Save/Save As), save-status text, recovery/source/autosave banners, enabled Undo/Redo, menu-bar commands + shortcuts; unsaved-change confirmation on New/Open/quit. |
| TASK-P4-005 | **A11y native**: `--a11y-audit` hosts the real view, sets key focus, reads `AXUIElementCreateApplication(getpid())` and writes `docs/phase-4/a11y-evidence/{a11y-native-report.md,ax-tree.json}`. PASS: 82 node/22 identified, focus `ws.projectMenu`; required P4 controls + spoken names checked; exit 1 on regression. Checklist A1–A12. |
| TASK-P4-006 | **QA visual**: `--p4-snapshots` → **24 PNG** `docs/phase-4/ui-evidence/` (1280×820 + 1100×700, light/dark, saved/dirty/autosaved/undo/recovery/source changed/missing/long session) + README. Real model/engine/packages; no new tokens. |
| TASK-P4-007 | **Packaging**: `scripts/build-app.sh` release build → `dist/DataPrep Studio.app` + Info.plist (13.0, `.dataprep` document type) + ad-hoc sign (C-2) + `plutil`/`codesign`/`minos` checks + bundled `--self-check` (import→filter→export→source unchanged→project v2 round-trip). Report `docs/phase-4/packaging.md`. |
| TASK-P4-008 | **Residual P3 cancel/ABA**: deterministic `setBeforeNodeHookForTesting` + test (in-flight node finishes, rest cancelled, no partial result); `previewEpoch` + `commitPreviewOutcome` guard + ABA test. |
| TASK-P4-009 | **Residual P3 source safety**: `SourcePathSafety` (canonical case-insensitive + volume/file identity) used by engine + UI; `CSVExport` direct rejects protected URLs/directories/existing without overwrite and uses atomic `renamex_np`/`rename`; tests hardlink/case/direct. Adversarial TOCTOU residual documented. |
| TASK-P4-010 | **Residual P3 metadata/format/polish (subset)**: `ExportContext.originSourceNames` (pipeline provenance shown in export copy), UI source guard uses identity; `PreviewPage.columnTypes` + decimal display via `Formatters.decimalNumber`; Explore announcements evict/import. Remaining C-03 polish noted in Backlog. |
| TASK-P5-001 | **Aggregate engine**: `Operation.aggregate(groupBy:measures:)` + `NodeKind.aggregate` + `AggregatePlan` (nama `count`/`sum_total` + suffix `_2`, tipe, aturan struktur) + `AggregateExecutor` deterministik (grup first-appearance; NULL key per kolom = grup sendiri; count(*) vs count(col); count distinct abaikan NULL; sum/avg/min/max tanpa nilai = NULL; integer overflow = error, bukan wraparound). Diagnostik `aggregate.emptyInput`/`nullGroupKeys`/`nullMeasure`; cache signature dari canonical JSON; UI hanya placeholder (Add Step tidak menawarkan aggregate, inspector read-only). **Schema v3** + migrasi v2→v3 backup sibling. 28 tes baru (7 domain + 17 execution + 4 persistence), assertion Add Step diperluas; **384/384** `verify.sh`. Bukti `docs/phase-5/p5-001-aggregate.md`. |
| TASK-P5-002 | **Unpivot engine**: `Operation.unpivot(columns:nameColumn:valueColumn:)` + `NodeKind.unpivot` + `UnpivotPlan` (identifier dulu, name/value unik + suffix `_2`, fallback string saat tipe bentrok) + `UnpivotExecutor` deterministik (satu baris per input-row × selected-column; NULL≠`""`; warning `unpivot.mixedTypes`; info `unpivot.emptyInput`; summary rowsAdded; cache signature). Nama kolom asal = provenance, tanpa `_source` duplikat (dicatat di evidence). **Schema v4** + migrasi v3→v4 backup; regresi v3 aggregate→v4 byte-identik. 23 tes baru (9 domain + 11 execution + 3 persistence), SchemaV3 diperbarui untuk bump (A4 dicatat); **407/407** `verify.sh`. Bukti `docs/phase-5/p5-002-unpivot.md`. |

## Sedang di Tengah

**P5-001 + P5-002 selesai 2026-12-03 (masing-masing satu card, mode coding)** — aggregate + unpivot engine hijau **407/407**; tidak ada card coding IN-PROGRESS. **P5-DESIGN** artefak `docs/design/p5/` **siap review** (README, 3 arah, flow+copy deck, `wireframes.html` 15 frame, `prototype.html` golden path 4 layar light/dark, state inventory, token mapping, prototype hooks, a11y, review checklist); **BELUM FROZEN** — menunggu review independen §7 + owner visual sign-off. Integrasi root: prototype dilengkapi setelah agent desain berhenti, angka kolom unpivot dikoreksi `5→5` (engine mempertahankan `count`), Q4/Q5/Q11 diselaraskan dengan kontrak P5-002. Card `[UI]` P5-004/005 tetap terkunci (C1). Rekomendasi: review desain di sesi berbeda, lalu **P5-003 Learning domain** (coding, tidak butuh FROZEN) paralel. **P4 CLOSED** (tag `p4-gate`, a11y 82/22, packaging PASS); P3 CLOSED (`p3-gate`).

## Keputusan Tertunda (DEC-BRIEF)

**DEC-BRIEF-23 — MENUNGGU OWNER (P5-DESIGN).** Warna + SF Symbol node `aggregate` (slate `#4F6D8C`/`#8FB0CC`, `sum`) dan `unpivot` (plum `#9A4D8F`/`#C98BBF`, `rectangle.split.3x1`) adalah **proposal**; mapping 11 NodeKind FROZEN belum diubah. Q4 (tipe bentrok → string + warning `unpivot.mixedTypes`) dan Q5 (`name` = provenance, tanpa `_source`) sudah diimplementasikan P5-002 dan tinggal diratifikasi. Review independen §7 untuk spike belum dijalankan.

**DEC-BRIEF-21 — DIRATIFIKASI OWNER 2026-12-03 (Opsi A).** Autosave **2,0 s** (drag hanya setelah gesture), undo depth **100**, recovery di `~/Library/Application Support/DataPrepStudio/Recovery/<projectID>.dataprep` + metadata, dibersihkan saat Save/New/Discard; semua terkonfigurasi. Acuan Spek §8.1–§8.2. Dicatat di `docs/plan/decision-log.md`.

**DEC-BRIEF-19 DIRATIFIKASI owner 2026-12-02**: Design Spike Workspace FROZEN (12 frame + prototype + S-1/S-2/S-3); **D10 node disabled = bypass**, **D13 union `_source` = `input_1..n`** (suffix `_source_2` bila tabrakan); N4–N8 → P4/future. DEC-BRIEF-8..18 + FROZEN P1/Explore juga sudah diratifikasi (lihat `docs/plan/decision-log.md`).

## Checklist P2-001 — hasil eksekusi (2026-12-01)

> **Catatan gate r1 (2026-12-01):** status di bawah adalah status historis sesi P2-001..P2-003. Gate round 1 membuka kembali item yang bertanda **REOPENED/PARTIAL**; lihat `docs/phase-2/gate-report-round1.md`.

> P2-001 = kontrak **import** (lihat `TASKS.md`). Item non-import ditutup di card lanjutan (P2-002/P2-003); status di bawah adalah status akhir setelah P2-003.

| # | Area | Status P2-001 | Bukti / residual |
|---|---|---|---|
| 1 | Import settings capture | **CLOSED** | `CSVImportConfig` lengkap (delimiter/header/encoding/quote/escape, decimal/thousands, date format+locale, null tokens, empty-string policy, preview-vs-full limit, override per kolom) + Codable round-trip/replay test; engine menyimpan config (`importConfig(for:)`). Residual: belum dipetakan ke `Persistence.ImportConfiguration`/`*.dataprep` (wiring P2-003). |
| 2 | Malformed rows & parser robustness | **FIXED (B-01)** | Tokenizer quote/escape/multiline/BOM/CRLF; policy fail/skip/quarantine; report invariant; header collision kini unik tanpa trap (regresi test). |
| 3 | Schema/type inference + override | **FIXED (B-03/M-01)** | Inference semua baris, source preservation; cancellation atomic (N-04); failure count eksak (M-01). |
| 4 | Profiling exact vs sampled | **FIXED (B-02)** | Quick/full, basis, sampling, cache, progress/cancel; sampled min/max `.sampledValue`, tidak pernah exact. |
| 5 | Preview pagination + filter/sort/search | **FIXED (M-02/N-14)** | Projection/filter/search/stable sort/`rowIDs`; `cells` membedakan null/empty/invalid; invalid-empty menampilkan `<invalid>`. |
| 6 | Layer boundary & runtime separation | **CLOSED (engine) by P2-002** | DataFrame hanya di dalam actor; `DatasetRuntimeMetadata` (status/result/diagnostics/cache/progress type) metadata-only, non-Codable, diaudit via Mirror. Wiring UI menunggu card `[UI]` Explore. |
| 7 | Export parity & source safety | **FIXED (M-03/M-04/N-01..N-03)** | Source safety PASS; null/empty/token, date, normal+eksponen desimal, locale separators, delimiter warisan lulus. |
| 8 | Main-thread responsiveness | **PASS (P2-004)** | Ticker `@MainActor` bertick selama import/full profile/export; guard kualitas assertion dicatat reviewer. |
| 9 | Large-file measured behavior | **DEFERRED (M-06, DEC-BRIEF-11 → P3/P6)** | Preflight estimasi + rekomendasi ada; benchmark 1M/release belum, didefer resmi. |

## Checklist P2-002 — hasil eksekusi (2026-12-01)

| Area (card) | Status | Bukti / residual |
|---|---|---|
| (a) Pagination deterministik + projection + bounded | **CLOSED** | `PreviewQuery`/`PreviewPage` (`totalRows`, `columns`, `rowIDs`); `maxPreviewRows` configurable; offset/limit & kolom divalidasi; 16 test preview. |
| (b) Filter/sort/search deterministik | **CLOSED** | Operator Domain `FilterOperator`; null ≠ empty; search case-insensitive; sort stabil & preview-only (frame tidak berubah); urutan filter → search → sort → page terdokumentasi + test kombinasi. |
| (c) Profiling exact/sampled + basis + configurable | **FIXED (B-02)** | Mode/basis/config/cache; sampled min/max `.sampledValue`; regresi test. |
| (d) Compute background, progress/cancel, cache by version | **CLOSED (contract)** | Profiling di actor (bukan MainActor); progress per kolom; `CancellationError` diuji; cache key generation+mode+config + `fromCache`; test cache invalidation. Guard responsivitas terukur: `P2IntegrationTests.testImportProfileExportDoNotBlockMainActor`. |
| (e) Runtime metadata separation | **CLOSED (engine)** | `DatasetRuntimeMetadata`/`ResultMetadata`/`CacheMetadata`/`RuntimeDiagnostic` tanpa DataFrame, tidak Codable, status + diagnostics dari import/override; audit Mirror. UI wiring saat card `[UI]`. |

## Checklist P2-003 — hasil eksekusi (2026-12-01)

| Area (card) | Status | Bukti / residual |
|---|---|---|
| (a) Handle lifecycle / artifact | **FIXED (B-04/N-05/M-05)** | Reload replay drop/reorder/policy; replay-safe config; fingerprint menolak source berubah. |
| (b) Budget/cost-aware memory policy | **CLOSED (pin contract DEC-BRIEF-9)** | Estimasi footprint typed + source frame; budget LRU configurable (`0` = unlimited); pinned & non-recomputable tidak pernah dievict; `MemoryStatus` over-budget. Count FIFO dihapus (test lama diganti, alasan di commit). |
| (c) Large-file preflight/limitation | **CLOSED (estimated)** | `preflightImport` sniff 128 KB → estimasi rows/columns/resident bytes vs budget + rekomendasi; bukan jaminan RAM (sesuai §5.6). Benchmark 1M row → P6. |
| (d) Export artifact + safety/parity | **CLOSED** | Encoding/null/overwrite policy; source path selalu ditolak (canonical); atomic write; parity round-trip + source unchanged; `ExportArtifact` row/column/bytes. |

## P2 Gate Readiness

Status: **PASS-WITH-CAVEATS — DIRATIFIKASI OWNER 2026-12-01 (engine scope, tag `p2-engine-gate`).** Laporan: `gate-report-round1.md`..`round4.md`; kode `67b7164`, verify **196/196**.

| Exit criterion | Buki | Status |
|---|---|---|
| Import/profile/export integration | `P2IntegrationTests`, 196/196 | PASS |
| Main-thread responsiveness | ticker guard import/full profile/export | PASS |
| Sampled vs exact labeling | `sampledValue` + regresi | PASS |
| Memory/handle + source safety | reload replay + fingerprint + replay-safe config | PASS |
| Export parity | normal/eksponen/locale/delimiter/null/token + encoding/quote (REM-4) | **PASS** |

r4 findings: 0 blocking/0 major/4 minor. N-19/N-20 dikoreksi; **N-21/N-22 ditutup di REM-4 `6bbdc59`** (encoding/quoteCharacter diwarisi, separator divalidasi; 204/204). Gate scope = engine; P2-DESIGN reviewable, UI belum.

## Backlog

| Item | Catatan |
|---|---|
| N-15 residual (dark, idle chip pada baris terpilih) | Kontras 3.86:1 (< AA 4.5) pada kombinasi `st-idle` di atas selected row dark; light 4.51:1 borderline. State tidak tampil di shell saat ini. Follow-up kecil sebelum FROZEN berikutnya / REM. Sumber: `docs/phase-1/gate-report-round4.md`. |
| P2-001 residual: persist/replay settings | `CSVImportConfig` belum disatukan dengan `Persistence.ImportConfiguration` dan belum ditulis ke `*.dataprep`; replay dari project belum terbukti. Belum ada card; kandidat wiring P3/project lifecycle. |
| P2-001 residual: `sourceFrame` memory | Import menyimpan typed frame + string source frame (duplikasi); estimasi sudah masuk budget P2-003, pengukuran nyata → benchmark P6/phase berikutnya. |
| P2-001 residual: large-file/perf | Import fixture 10k×10 (`small.csv`) ±5–10 dtk di debug build sesi ini (termasuk profiling); belum release/1M-row benchmark → P6/phase berikutnya. |
| P2-002 residual: preview query scaling | Filter/sort mengevaluasi indeks baris atas seluruh dataset per request (output bounded, sort O(n log n)); benchmark 1M row/UI latency → P6/phase berikutnya. |
| P2-003 residual: eviction uses estimates | Budget memakai estimasi footprint, bukan RSS terukur; spec §5.6 melarang klaim ceiling tanpa benchmark. Validasi angka default 256 MB → P6. |
| Design R3-01 (minor) | **FIXED di P2-005** — kolom profile memakai `.isSelected` (bukan "current"); hanya source aktif yang exposed sebagai selected/current. Lihat `docs/phase-2/ui-evidence/a11y-checklist.md` §2. |
| Gate r4 N-19 | Readiness basi N-13 sudah dikoreksi; batas fingerprint: touch-only ditolak, perubahan konten dengan size+mtime sama dapat lolos (size/mtime heuristic). |
| Gate r4 N-21 | **FIXED `6bbdc59`** — validator separator newline/delimiter/quote. |
| Gate r4 N-22 | **FIXED `6bbdc59`** — encoding/quoteCharacter diwarisi + test parity. |
| Gate r3 N-13 | **FIXED `67b7164`** — `sourceMissingOnReload` dibedakan dari changed. |
| Gate r3 N-12 | **FIXED `67b7164`** — ekspansi fixed-point + test parity dua locale. |
| Gate r3 N-17/N-18 | **FIXED `67b7164`** — validasi separator + delimiter diwarisi. |
| P2-003 residual: 1M-row benchmark | Preflight memakai heuristik 16 byte/value + ukuran file; belum ada benchmark release/1M row untuk memvalidasi estimasi dan waktu import. → P6. |
| Gate r2 N-01/N-02 | **FIXED `c096494`** — token null efektif/validasi + quote literal. |
| Gate r2 N-03 | **FIXED `c096494`** — decimal/thousands export + warisan config. |
| Gate r2 N-04 | **FIXED `c096494`** — commit setelah profile sukses; test state unchanged. |
| Gate r2 N-05 | **FIXED `c096494`** — replay-safe config + transform recording. |
| Gate r2 N-08..N-11 | **FIXED `c096494`** — invalid display, schema order, import preview bound, state assertion. |
| P2-002 residual: default profiling thresholds | Default 100k/10k diwarisi scaffold; belum divalidasi benchmark. Configurable, tetapi angka final menunggu pengukuran P6. |
| P2-002 residual: UI wiring | Preview/profiling/metadata contract belum dikonsumsi UI; menunggu Design Spike Explore FROZEN + card `[UI]`. |

| P3 residual: native VoiceOver/key-window focus | **FIXED P4-005** — `--a11y-audit` membaca AX tree native + key-window focus; bukti `docs/phase-4/a11y-evidence/`. |
| P3 residual: undo/redo + save/open + unified shell | **FIXED (undo/redo + save/open) P4-001/002/004**; sisa unified shell + panel-size persistence tetap backlog (butuh kontrak desain). |
| P3 deviasi C2 (dicatat) | Node card memakai label status kompak (`ok/warn/fail/stale/run/queue/cancel/off`) agar judul tidak tertimpa badge pada kartu 168 pt; teks lengkap ada di outline/inspector/a11y/help. `Shift+F10` tidak diimplementasi; keyboard path = inspector Step actions menu. Perlu review owner pada sentuhan desain berikutnya. |
| P3 residual: deterministic mid-run cancel test | **FIXED P4-008** — `setBeforeNodeHookForTesting` + test deterministik. |
| P3 residual: preview ABA race | **FIXED P4-008** — `previewEpoch` + guard success/error. |
| P3 residual: source path hardening | **FIXED P4-009** — `SourcePathSafety` case-insensitive + file identity (hardlink) + directory guard. |
| P3 residual: large-graph perf | Canvas fit/pan dan join/union dieksekusi di fixture kecil; belum ada benchmark graph besar/1M row. → P6. |
| P3 residual: export context for pipeline nodes | **FIXED P4-010** — `originSourceNames` hanya ancestor pipeline + protected URLs; test provenance. |
| UI residual: live VoiceOver + native key-window focus | **FIXED P4-005** — AX native + fokus key-window; audio VoiceOver tetap non-goal headless. |
| Gate UI r3 C-02: `CSVExport` direct + TOCTOU | **FIXED P4-009** — direct writer guard + atomic `renamex_np`/`rename`; adversarial same-UID TOCTOU tetap out of scope C-2. |
| Gate UI r3 C-03: minor UI/polish | **FIXED sebagian P4-010/P4-REM** — announcement evict/import, decimal display, reload `isActive` race; `page.limit` dinilai bukan defect UI. Sisa test focus/error → backlog P4-REM/P6. |
| UI residual: angka sel desimal dari engine | **FIXED P4-010** — `PreviewPage.columnTypes` + `Formatters.decimalNumber` di UI; nilai engine tidak diubah. |

| DEC-BRIEF-22 — JSON scope (P5-008) | Belum diputuskan: array-of-objects vs JSON Lines, nested policy (flatten ke string vs tolak), dan format export. Menunggu owner sebelum implementasi P5-008. Acuan Spek §2.1/§13 Phase 5. **Status: MENUNGGU OWNER.** |
| Gate P4 r2 minor G4R2-04 | **FIXED P4-REM** — konfirmasi eksplisit Open Saved/Discard Recovery + test. |
| Gate P4 r1 minor G4-04/G4-09/G4-11/G4-12 | **FIXED P4-REM** — write counter + negative control, AX 82/22 + recovery actions, text-aware undo routing, `beforeCommit` RENAME_EXCL test. |
| P4 residual: unified Explore↔Prepare shell | N5 still needs a contract (FROZEN W10 defers it); Explore remains `--explore`. Not implemented in P4. |
| P4 residual: C-03 Explore polish | Reload race + announcements + decimal sudah FIXED; sisa test focus/error/`page.limit` copy adalah backlog non-risiko. |
| P4 residual: panel sizes/session UI prefs | Workspace panel sizes, zoom, appearance are session-only (W10); project UI preferences not persisted. |
| P4 residual: adversarial TOCTOU | Source path preflight + atomic rename blocks accidental overwrite (hardlink/case/dir). A hostile same-UID process swapping the destination between preflight and rename is documented as out of scope for C-2/local distribution. |
| P4 residual: release universal binary | `build-app.sh` builds the host arch only (currently x86_64); universal/notarized distribution remains future release engineering. |
| P5-001 residual: aggregate UI + visual mapping | Add Step entry dan inspector aggregate (serta warna/ikon node) menunggu `TASK-P5-DESIGN` FROZEN (C1) → `TASK-P5-005`. Sementara node aggregate memakai fallback style `questionmark.square`; project v3 dengan aggregate tetap dapat dibuka/dijalankan. |
| P5-001 residual: presisi decimal + benchmark | `sum`/`average` decimal memakai `Double` dan akumulasi urutan input (deterministik, bukan arbitrary precision); benchmark 1M row/precision policy tetap P6. Batas: aggregate global tanpa Group By tidak didukung (kartu 1..n kolom). |
| P5-001 A4 exception (dicatat) | Assertion `WorkspaceModelTests` "Add Step = semua NodeKind kecuali input" diperluas mengecualikan `.aggregate` karena kind engine-only sampai P5-005 — perluasan, bukan pelemahan; alasan di `docs/phase-5/p5-001-aggregate.md` §4. |
| P5-002 residual: unpivot UI + visual mapping | Add Step entry dan inspector unpivot (serta warna/ikon node) menunggu `TASK-P5-DESIGN` FROZEN → `TASK-P5-005`; sementara fallback style `questionmark.square`; project v4 dengan unpivot tetap dapat dibuka/dijalankan. |
| P5-002 residual: provenance & benchmark | `nameColumn` = provenance kolom; provenance baris tambahan (mis. `_source`) butuh keputusan owner bila memang diinginkan. Output rows = input × selected; benchmark 1M row → P6. |
| P5-002 A4 exception (dicatat) | `SchemaV3Tests` diperbarui karena bump v4 (ekspektasi versi 3→4, v3 aggregate kini migrasi ke v4 + backup byte-identik); `WorkspaceModelTests` mengecualikan `.unpivot`; alasan di `docs/phase-5/p5-002-unpivot.md` §4. |

## Card Berikutnya

1. **Review independen `P5-DESIGN`** (sesi/agent berbeda, §7; tulis `design-review-round1.md` terpisah, jangan edit artefak) lalu owner visual sign-off → FROZEN di `docs/design/FROZEN.md`; UI P5-004/005 baru boleh dibuka setelahnya (C1). Setelah FROZEN: **P5-004/P5-005**. Paralel sekarang: **TASK-P5-003 Learning domain** (coding, tidak menunggu FROZEN).
2. **DEC-BRIEF-22** (JSON scope), sisa polish non-risiko, dan P6 (benchmark 1M) tetap backlog sampai owner memutuskan.
