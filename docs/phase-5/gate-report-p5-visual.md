# GATE P5 — Review independen UI / visual / a11y (TASK-P5-006 + TASK-P5-007)

> Repo: `swift-data-prep`, HEAD `5ba62bc` (saat review dimulai working tree bersih; lihat catatan lingkungan — reviewer tidak mengubah kode/artefak).
> Rubrik: `docs/design/FROZEN.md` §P5 + §P5 Addendum, `docs/design/p5/**`,
> `docs/design/p5/addendum/**`, card `docs/phase-5/p5-004/005/006/007`, evidence `docs/phase-5/ui-evidence/`.
> **Batasan:** model ini tidak punya input gambar. Saya **tidak** melihat PNG mana pun.
> Penilaian dilakukan lewat (a) OCR Vision (`/tmp/ocrbox.swift`, 14 frame + crop),
> (b) pemindaian piksel (border tray & luminance background),
> (c) ukuran `sips`, (d) `ax-tree.json` / `a11y-native-report.md`, (e) kode view + git diff.
> OCR kadang galat (mis. "Not vet" = "Not yet"); semua klaim teks di bawah sudah dicek silang ke string sumber.
> **Catatan lingkungan:** yang dinilai adalah HEAD `5ba62bc`. Selama review, sesi lain menulis
> `docs/plan/decision-log.md` (3 baris GATE-P5-C1/C3/DEC-BRIEF-22); itu bukan tulisan reviewer ini.
> Reviewer hanya menulis `/tmp/p5-gate-visual.md` dan file crop/OCR sementara di `/tmp`.

Verdict: **PASS-WITH-CAVEATS**

Blocking: **Tidak ada.** Tray benar-benar in-flow (bukan overlay/modal): `Sources/WorkspaceUI/WorkspaceRootView.swift:49-51`
menambahkan tray di dalam `VStack` root, 0 px saat tertutup; `accessibilityViewIsModal` tidak ada di seluruh `Sources/`;
footer inspector tetap terlihat di 1100×700 (OCR `challenges/12-passed-c2-1100x700-light.png`: "Revert / Preview changes / Apply"
≈14 px di atas border tray (y≈373 dari atas; border y=387)); tidak ada auto-open/auto-start/auto-run (`main.swift:80` hanya membuka panel;
`WorkspaceModel+Challenges.swift:140-206`; `ChallengePanelViews.swift:593-599`).

Major:

1. **M-1 — Panel expanded 44,7 % dari window di 1100×700; FROZEN menuntut ≤40 %.**
   `challenges/12-passed-c2-1100x700-light.png`: border tray 1 px `rgb(217,217,217)` pada **y=387** dari atas
   → tinggi tray **313 px = 44,7 %** dari 700 (batas 280 px), bukan ≤40 %. Di 1280×820 border ada di y=507
   (`challenges/10-passed-c2-1280x820-light.png`) → 313 px = 38,2 % (lolos). Penyebab di kode:
   `Sources/WorkspaceUI/ChallengePanelViews.swift:358-360` membatasi **body** `0.4 × minWindow.height` = 280,
   lalu `:151-156` menambah header 32 pt + divider → 313. Kontrak: `docs/design/FROZEN.md:169` ("expanded ≤40 % window");
   klaim card `docs/phase-5/p5-006-guided-challenges.md:127-128` ("capped at 40 % … (280 pt)") hanya benar untuk body.
   Desain sendiri memakai baseline 228 px (`docs/design/p5/addendum/review-checklist.md:92`).

2. **M-2 — Empty picker menampilkan chrome active-state dan count yang salah (copy FROZEN tidak persis).**
   `challenges/01-empty-1280x820-light.png` header berbunyi (02 dark: sisi kiri sama, chrome kanan tidak tertangkap OCR; kode tidak theme-dependent)
   `Guided challenges · 3 curated challenges · Not checked · Hints (0 of 0) · Change · Reset · Collapse · Close`.
   FROZEN: `docs/design/p5/addendum/flow-copy.md:88` → `Hints (0 of 3)`; empty header hanya `3 curated challenges`
   (`:86-87`), tanpa chip status; `addendum/a11y-keyboard.md:53` → "Collapse/Reset/Hints/Change tidak tampil di empty".
   Kode: `ChallengePanelViews.swift:130-135` (progress + chip selalu render), `:137-153` (Hints/Change/Reset/Collapse/Close
   selalu render), `:203`/`:211-214` (`activeChallenge?.hintCount ?? 0` → "0 of 0"). Efek: layar pertama terlihat seperti
   sesi yang sudah punya status check, dan angka hint menyalahi copy deck.

3. **M-3 — Fokus tidak dikembalikan ke flag entry (Esc/Close) dan tidak dipindahkan saat panel dibuka.**
   `ChallengePanelViews.swift:103-107` (`onExitCommand`) → `model.closeChallengePanel()`;
   `WorkspaceModel+Challenges.swift:38-40` hanya `isOpen = false`. Tidak ada `@FocusState`/restore untuk panel
   (hanya `focusedAction` lokal di `ChallengePanelViews.swift:21` yang tidak pernah di-set programatik; bandingkan
   `LearningPanelViews.swift:26,109` yang punya `headerFocused`). Kontrak: `FROZEN.md:136` (P5-D6 "Esc mengembalikan fokus"),
   `addendum/a11y-keyboard.md:102` (Close → fokus ke flag), `:110` (buka → fokus header/flag), `:113`. AX tidak bisa
   membuktikannya: `a11y-native-report.md:13` mencatat focused element `ws.projectMenu`; audit tidak pernah memfokuskan tray.
   (Plan a11y berlabel DRAFT, tetapi artefaknya dinyatakan terkunci di `FROZEN.md:186-189`.)

4. **M-4 — Dua state FROZEN tanpa bukti visual, dan state recheck pasca-pass memakai copy parafrase.**
   (a) Tidak ada PNG **Start confirmation** (`Replace the current flow?`): 20 frame hanya punya Reset confirmation
   (`ui-evidence/challenges/README.md:31-33`); (b) tidak ada PNG **Result changed** (state GC-10
   `addendum/state-inventory.md:48`; daftar 20 frame `challenges/README.md:17-38` tidak memuatnya); (c) AX audit hanya
   menguji **satu** state (passed) dengan 12 kontrol (`WorkspaceAccessibilityAudit.swift:387-400`) dan memanggil
   `model.startChallenge` langsung (`:358`) sehingga alert Start native (yang wajib menahan Tab + mengembalikan fokus,
   `flow-copy.md:174`, `FROZEN.md:182`) tidak pernah diuji. (d) Pada jalur "pass lalu flow diedit",
   `challengeNeedsRecheck` (`WorkspaceModel+Challenges.swift:134-136`) memenangkan `resultBody`
   (`ChallengePanelViews.swift:492-495`) sehingga tampil **"Result changed. Check again."** — parafrase dari string
   yang dilarang diparafrase (`flow-copy.md:281` "Result changed during the check. Check again."); string benar hanya
   ada di cabang `:518-519` yang tidak tercapai pada jalur ini.

Minor:

- **m-1 (keyboard) — `⌘⇧G` membuka tetapi tidak menutup.** `Sources/DataPrepApp/main.swift:80-81` memanggil
  `openChallengePanel()` (`WorkspaceModel+Challenges.swift:27-36`, guard `!isOpen`); `toggleChallengePanel()` (`:19-25`)
  hanya dipakai flag sidebar (`WorkspaceSidebarView.swift:176-177`). `addendum/a11y-keyboard.md:110` menyebut "Buka/tutup".
- **m-2 (copy entry) — tooltip flag menyimpang.** `WorkspaceSidebarView.swift:193` → `Guided challenges (⌘⇧G)`;
  FROZEN `flow-copy.md:83` → `Practise on a curated dataset (⌘⇧G)`. AX help `ws.challenge.entry` memuat string kode,
  bukan copy deck (`a11y-native-report.md:60`).
- **m-3 (AX entry) — value flag bukan `closed/open`.** `WorkspaceSidebarView.swift:146-153` mengembalikan `closed`
  bila tidak ada challenge **walaupun panel terbuka**, dan `challenge in progress: …` bila ada. `a11y-keyboard.md:137`
  meminta value `closed`/`open`; `ax-tree.json` `ws.challenge.entry` = `closed` di pass Join/reshape.
- **m-4 (collapsed) — header 32 pt memuat `Reset` + progress.** `ChallengePanelViews.swift:124-146`; frame
  `16-collapsed-1280x820-light.png` (OCR baris bawah: `Hints (2 of 3) Change Reset Expand Close`; kiri:
  `Guided challenges · Match orders to customers` + `Challenge 2 of 3`). Copy deck collapsed
  (`flow-copy.md:89`) hanya title + chip + Hints + Change + expand + close.
- **m-5 (copy) — help `Check result` hilang.** `flow-copy.md:127` mewajibkan "Check the selected result against this
  challenge. Nothing is applied or run."; `ChallengePanelViews.swift:450-453` tidak memasang `.help`, dan AX
  `ws.challenge.check` tanpa help (`a11y-native-report.md:51`).
- **m-6 (layout) — state Passed menampilkan tiga aksi.** `ChallengePanelViews.swift:450` + `:456-470`: tombol
  `Check result`, `Next challenge`, `Check again` tampil bersamaan (`10-passed-c2-1280x820-light.png` OCR
  "Check result / Next challenge / Check again"). Copy deck: primary `Next challenge`, secondary `Check again`
  (`flow-copy.md:141`).
- **m-7 (AX join) — label dobel.** `OperationEditorView.swift:273` (Picker label `Join type`) + `:282`
  `.accessibilityLabel("Join type")` → `ws.join.kind` desc **"Join type, Join type"** (`ax-tree.json`, `a11y-native-report.md:71`).
- **m-8 (AX join) — child radio memakai nama pendek.** `ax-tree.json` baris 213: `AXRadioButton desc=Inner/Left/Right/Full`;
  `join-selector.md:28` menuntut accessible name `Inner join … Full outer join`. Nilai grup sudah benar
  (`Right join` / `Left join`), jadi ini kosmetik AX.
- **m-9 (a11y) — announcement load-failure bukan assertive.** `Sources/ExploreUI/Accessibility.swift:116` selalu
  `priority .medium`; `addendum/a11y-keyboard.md:219` meminta assertive untuk "Couldn't load the starting dataset."
- **m-10 (layout 1100) — body tetap 3 kolom.** `ChallengePanelViews.swift:340-348` (HStack 3 kolom, hints fixed 260)
  untuk semua lebar; `addendum/state-inventory.md:54` dan `a11y-keyboard.md:78-81` mendokumentasikan "2 kolom + hints
  full-width" di 1100. Frame 06/12/13/14.
- **m-11 (evidence) — matriks tema/ukuran tidak lengkap.** Hanya 1280 light untuk loading (`09`), checking (`08`),
  cancelled (`15`), collapsed (`16`), load-error (`09b`); inner/left join tidak punya frame dark (hanya 01/02/03 light,
  lihat `ui-evidence/join/README.md:20-31`). Setara `addendum/review-checklist.md:113-114`.
- **m-12 (evidence) — C1 tidak pernah dirender aktif; "All hints shown." tidak ada frame.** Semua frame aktif memakai C2,
  plus C3 ready (`19`); C1 hanya muncul sebagai baris picker. `07-hints` menunjukkan 2/3 hint ("Show hint 3 of 3").
- **m-13 (evidence) — tidak ada PNG sel `NULL` untuk right/full.** `WorkspaceP5JoinSnapshotRunner.swift:92-95`
  memilih tab `.preview`, tetapi `WorkspaceInspectorView.swift:470-502` merender KPI + `JoinDiagnosticsView`, bukan grid
  data; frame `04-right` = tab Config, `05-right-preview` = grid diagnostics. Q-C8/`join-selector.md:185-186`
  menuntut `NULL` terlihat di Preview — tidak terbukti visual.
- **m-14 (doc) — angka AX di README stale.** `docs/phase-5/ui-evidence/README.md:83-88` masih 215 node / 52 identified
  (dan `p5-004-ui.md:30` 519/67), sedangkan artefak ter-commit `a11y-native-report.md:9-15` = **789 / 97 / PASS**.
- **m-15 (doc) — p5-006 §5 mendaftar 18 dari 20 PNG.** `docs/phase-5/p5-006-guided-challenges.md:96-99` tidak menyebut
  loading (`09`) dan load-error (`09b`) walau ada di `challenges/README.md`.
- **m-16 (kontrak/engine label) — "Matched left rows" vs "Matched rows".** `WorkspaceInspectorView.swift:840`
  mempertahankan label implementasi lama; `join-selector.md:138` menulis `Matched rows`. Ini **tidak berubah** vs
  baseline (`git show 0749b58:Sources/WorkspaceUI/...`), jadi caveat A-B7 (`p5-007-join-kinds.md:95-97`) jujur —
  tetapi dokumen addendum dan implementasi tidak sinkron.
- **m-17 (copy) — config-tab right/full masih memakai kalimat NULL-key lama.**
  `OperationEditorView.swift:337` menampilkan "NULL keys never match. Right key columns are omitted…" untuk semua kind;
  versi sisi yang diminta `join-selector.md:107` hanya ada di Diagnostics (`WorkspaceInspectorView.swift:823-824`).
  Baris config itu identik dengan baseline `0749b58` (bukan regresi), jadi minor.
- **m-18 (doc) — artefak kontrak masih berlabel "DRAFT — BUKAN FROZEN".** `flow-copy.md:3`, `state-inventory.md:3`,
  `join-selector.md:3`, `a11y-keyboard.md:3`, `review-checklist.md:3`, padahal `FROZEN.md:154-163,186-189` menyatakan
  addendum terkunci. Gate harus membaca keduanya; metadata ini membingungkan.
- **m-19 (AX struktur) — label header tidak sesuai plan dan berulang.** `ChallengePanelViews.swift:159` →
  `"Guided challenges, \(statusText)"`; `a11y-keyboard.md:139` meminta
  "Guided challenges. Challenge 1 of 3. Clean the retail orders."; pohon AX memuat "Guided challenges" tiga kali
  (`ws.challenge.panel` → group header → `ws.challenge.title`, `a11y-native-report.md:878-887`). Label agregat
  check list (`a11y-keyboard.md:164`) juga tidak ada.

Tidak dapat diverifikasi karena tidak ada image input:

- Saya **tidak melihat** PNG apa pun. Semua penilaian visual berasal dari OCR, pemindaian piksel, ukuran, AX, dan kode.
- Kualitas visual yang sesungguhnya: kontras/rasio AA, warna chip/status, focus ring, ketebalan/berat font, ikon SF Symbol,
  alignment/spacing, ada-tidaknya clipping yang tidak tertangkap OCR, estetika dark mode (hanya luminance background
  yang saya ukur: dark `rgb(38,38,38)`, light `rgb(255,255,255)`).
- Perilaku runtime: urutan Tab nyata, focus ring, apakah alert native menahan Tab, pengembalian fokus ke pemicu,
  audio VoiceOver, politeness announcement (kode selalu `.medium`), `Reduce Motion`.
- Ukuran hit area sebenarnya (kode memakai `DesignTokens.Control.minHitTarget = 24`, `DesignTokens.swift:182`; tidak
  diukur per piksel).
- Isi sel `NULL` di Preview right/full (tidak ada frame yang menampilkannya).
- Kebenaran angka engine di balik frame (saya tidak menjalankan build/test; angka dikutip dari fixture, OCR, AX, dan
  laporan). `scripts/verify.sh` **tidak dijalankan** sesuai instruksi.
- 60 dari 74 PNG tidak di-OCR sama sekali (18 learning, 25 reshape, sisanya) — yang di-OCR: 01, 04, 05, 07, 08, 09b, 10,
  11, 12, 13, 15, 16, 17 challenge/join + crop header/node/banner/diagnostics.

Bukti yang diperiksa:

- **Dokumen:** `docs/design/FROZEN.md:119-194`; `docs/design/p5/addendum/{flow-copy,state-inventory,join-selector,a11y-keyboard,review-checklist,challenge-content}.md`;
  `docs/design/p5/{state-inventory,review-checklist}.md` (rujukan); `docs/phase-5/p5-004..007`; `docs/EXECUTION_PROTOCOL.md:119-129`.
- **PNG:** 74 total (25 reshape + 18 learning + 20 challenges + 11 join). Semua nama↔ukuran cocok via `sips`:
  challenges 20 (1280×820 / 1100×700), join 11 (1280×820 / 1100×700), learning 18, reshape 25.
- **Pengukuran piksel:** border tray `12-passed-1100x700` y=387 (313 px), `10-passed-1280x820` y=507 (313 px),
  `16-collapsed-1280x820` y=787 (33 px ≈ 32 pt); background dark/light 6 frame.
- **AX:** `a11y/ax-tree.json` (789 node; `ws.challenge.*` lengkap, `ws.join.kind` AXRadioGroup + 4 child radio,
  `ws.challenge.status` "Status Passed", 6 `ws.challenge.check.row.*`); `a11y/a11y-native-report.md` (789/97/PASS,
  Join 104 / Aggregate 119 / Unpivot 112 / Learning 152 + 146 + 14 / Challenges 142).
- **Kode:** `ChallengePanelViews.swift` (600 baris), `ChallengeSession.swift`, `WorkspaceModel+Challenges.swift`,
  `WorkspaceModel.swift:1468-1520`, `WorkspaceRootView.swift`, `WorkspaceSidebarView.swift`,
  `OperationEditorView.swift:260-400`, `WorkspaceInspectorView.swift:470-880`, `OperationDraft.swift:561-569`,
  `WorkspaceAccessibilityAudit.swift:356-458`, kedua snapshot runner, `ExploreUI/Accessibility.swift:105-125`.
- **Git:** `git diff 0749b58..HEAD` untuk memastikan copy/grid inner-left tidak berubah (config helper 0749b58:319 ==
  HEAD:337; `Matched left rows` sudah ada di baseline); `git status` bersih, HEAD `5ba62bc`.

Ringkasan yang lolos verifikasi (bukan temuan): tray in-flow & 0 px saat tertutup; collapsed 32/33 px; footer inspector
tidak tertutup di 1100×700; copy objective/expected/dataset C1–C3 persis `flow-copy.md:98-123`; reset alert copy +
tombol persis (`17-reset-confirmation`, OCR); Start/Reset satu langkah undo (`WorkspaceModel.swift:1472`
`recordHistory()` sekali sebelum replace, reset memakai `startChallenge`); tidak ada auto-run saat mulai/kind change;
selector 4 opsi muat di inspector 280 px; right/full 8 stats lengkap (Left 400, Right 180, Matched left/right 153,
Unmatched left 247, Unmatched right 27, Duplicate 0/0, Output all right/both sides 180/427) dan formula copy;
inner/left 7 stats + `Output rows` + copy NULL-key "both sides" tidak berubah; tidak ada `accessibilityViewIsModal`.
