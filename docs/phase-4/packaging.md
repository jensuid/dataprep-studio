# P4 — Packaging & distribution validation

> **Card:** TASK-P4-007 · **Decision:** C-2 (2026-11-29) — local development
> distribution, **no Developer ID / notarization / sandbox signing** for now.
> **Script:** `bash scripts/build-app.sh` (release build → bundle → ad-hoc sign →
> structure/signature/min-OS validation → headless self-check).
> **Output:** `dist/DataPrep Studio.app` (git-ignored; reproducible from source).

## 1. Bundle contract

| Item | Value |
|---|---|
| Bundle | `DataPrep Studio.app` (standard `Contents/MacOS`, `Contents/Resources`) |
| Executable | `Contents/MacOS/DataPrepStudio` |
| Identifier | `studio.dataprep.app` |
| Version | `0.4.0` (`CFBundleVersion` 4) |
| Minimum OS | **13.0** (`LSMinimumSystemVersion`, verified from `LC_BUILD_VERSION/minos`) |
| Principal class | `NSApplication` |
| Document type | `studio.dataprep.project` — package UTI, `.dataprep`, role Editor |
| Signature | ad-hoc (`codesign -s -`), no hardened runtime/notarization (C-2) |
| Architecture | build host architecture (currently x86_64; release build for the host) |

## 2. Verification commands (what the script runs)

```bash
swift build -c release
# …copy binary + write Info.plist…
plutil -lint "dist/DataPrep Studio.app/Contents/Info.plist"
codesign --verify --deep --strict --verbose=2 "dist/DataPrep Studio.app"
otool -l "dist/DataPrep Studio.app/Contents/MacOS/DataPrepStudio"   # minos 13.0
"dist/DataPrep Studio.app/Contents/MacOS/DataPrepStudio" --self-check
```

`--self-check` is a headless end-to-end smoke test: import 3 rows → filter →
export 2 rows → verify the source bytes are unchanged → save a project package →
reopen it and verify schema v2 + replayable import settings + workflow. It runs
from inside the signed bundle, so a broken resource/runtime link fails packaging.

## 3. Results (2026-12-03)

**Run:** 2026-12-03 08:12 WIB · **script:** `bash scripts/build-app.sh` · **exit 0**

| Check | Result |
|---|---|
| `swift build -c release` | **PASS** (release WMO; pre-existing warnings only; host was under load) |
| Bundle structure | **PASS** — `dist/DataPrep Studio.app` (15 MB; includes `Contents/Resources/DataPrepStudio_Challenges.bundle` for the P5 guided-challenge fixture) |
| `plutil -lint Info.plist` | **PASS** |
| `codesign --verify --deep --strict` | **PASS** — "valid on disk", "satisfies its Designated Requirement" (ad-hoc) |
| Mach-O | `Mach-O 64-bit executable x86_64` (host arch; see limitation 5) |
| `LC_BUILD_VERSION/minos` | **13.0** |
| Bundled `--self-check` | **PASS** — import 3 rows → filter 2 → export 2 → source unchanged → project v2 round-trip |
| GUI launch smoke | **PASS** — bundled `--a11y-audit` opens a real NSWindow, 82 AX nodes / 22 identified, focus `ws.projectMenu`, verdict PASS |
| Result | **PASS** — packaging validation complete under C-2; re-run 2026-12-04 with the P5 resources: ad-hoc signature still valid, self-check reports **project v5** round-trip, bundled `--a11y-audit` PASS (897 AX/98 identified on the final P5 run; counts vary with the audit pass set). |

## 4. Known limitations (honest)

1. **Gatekeeper:** an ad-hoc signature is not notarized; copying the app to
   another Mac triggers Gatekeeper. This is expected under C-2 and is not an
   App Store distribution claim.
2. **No sandbox entitlement / security-scoped bookmarks.** Source access uses
   normal file paths and NSOpenPanel/NSSavePanel. Sandboxed distribution needs
   the bookmark work already anticipated by the project decision.
3. **No installer/.dmg/pkg.** The deliverable is a `.app` bundle; packaging to a
   disk image is out of scope until distribution is decided.
4. **No fsync** in project/recovery writes (documented in `ProjectStore`):
   process-crash durable, power-loss not guaranteed.
5. **Not a universal binary.** The script builds for the host architecture; a
   universal build is a release-engineering task, not required for local P4.
