# Gate P5 — Owner visual sign-off (12 priority frames)

> **Tanggal:** 2026-12-04 · **Metode:** contact sheet statis
> `docs/phase-5/ui-evidence/gate-visual-signoff.html` (PNG asli, bukan app
> interaktif). **Baseline:** `5ba62bc` + remediasi `8fe0b0f`.
>
> **Konteks:** review ini **tidak** menjalankan action app real karena blocker
> `HANG-1` (app hang setelah Add Step Join → klik node). Native alert/Tab-trap
> dan focus runtime **deferred** ke sesi setelah HANG-1 diperbaiki.

## Hasil owner

| Frame | File | Hasil | Catatan owner |
|---:|---|---|---|
| 01 | `challenges/01-empty-1280x820-light.png` | **PASS** | — |
| 02 | `challenges/04-ready-c2-1280x820-light.png` | **PASS** | — |
| 03 | `challenges/10-passed-c2-1280x820-light.png` | **PASS** | — |
| 04 | `challenges/12-passed-c2-1100x700-light.png` | **PASS** | — |
| 05 | `challenges/13-result-changed-1280x820-light.png` | **PASS** | Check result disabled — sesuai kontrak: result stale, harus Run dulu |
| 06 | `challenges/17-collapsed-1280x820-light.png` | **PASS** | — |
| 07 | `challenges/18-reset-confirmation-1280x820-light.png` | **PASS** | Replica alert; native deferred |
| 08 | `challenges/21-start-confirmation-1280x820-light.png` | **PASS** | Replica alert; native deferred |
| 09 | `challenges/22-ready-c1-1280x820-light.png` | **PASS** | C1 20.000 baris |
| 10 | `join/04-right-1280x820-light.png` | **PASS** | — |
| 11 | `join/05-right-preview-1280x820-light.png` | **PASS** | — |
| 12 | `join/08-full-preview-1280x820-light.png` | **PASS** | Satu checkbox copy tidak dicentang; tidak diklaim terverifikasi independen |

**Ringkasan:** 12/12 frame PASS; 0 fail. Catatan Frame 12 dicatat sebagai
keterbatasan bukti (copy “Every output column becomes nullable.” tidak
diverifikasi terpisah dari frame), bukan kegagalan.

## Status gate

- Kontrak/engine + visual statis: **PASS-WITH-CAVEATS**.
- **Tag `p5-gate` tetap DITAHAN** sampai `HANG-1` (app unresponsive setelah Add
  Step Join → klik node) mempunyai akar masalah + regression test.
- Native alert Tab-trap, focus return, dan VoiceOver audio tetap **deferred**
  dan wajib diuji setelah HANG-1 fixed (XCUITest/manual checklist).

## Delta setelah sign-off — GATE-P5-PORTS (2026-12-04)

Owner meminta port node dirapikan setelah sign-off 12 frame:
status dot di badge dihapus, Join input ports di 1/3–2/3 tinggi dengan label
`L`/`2`, output di kanan-tengah, dan legend di inspector. Perubahan ini
disetujui owner dan **membuat frame join/challenge perlu dicek ulang**:
`join/04-right`, `join/05-right-preview`, `challenges/10-passed`,
`challenges/22-ready-c1`. Status delta: **menunggu cek owner** (bukan FAIL).
