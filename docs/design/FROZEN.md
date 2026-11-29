# FROZEN — Design Foundation (P1)

**Tanggal freeze:** 2026-11-29 (sesi eksekusi TASK-P1-005) · **Re-freeze (remediasi gate r1):** 2026-11-30 — TASK-P1-005b

## Re-freeze 2026-11-30 (TASK-P1-005b — temuan gate round 1 M-3/M-4/M-5, owner setuju DEC opsi A)

1. **M-3** — layout adaptif 1100×700: `minmax(0,1fr)` clamp (grid tak bisa didorong konten melebihi viewport), sidebar collapse via tombol toolbar, media query ≤1180px menyempitkan sidebar 200px/inspector 280px, canvas scroll internal. Diverifikasi 1280 & 1100, collapse & expand.
2. **M-4** — kontras dikoreksi & DIUKUR: token baru `accent-text` (5.80/5.35:1), `accent-control` (label putih 5.59/5.13:1), `success-text`/`warning-text`/`error-text`; klaim AA mentah dicabut; `text-tertiary` didokumentasikan di-luar AA (placeholder/disabled saja).
3. **M-5** — tab inspector = `<button role="tab">` fokus keyboard + ARIA; focus ring global `:focus-visible` (2px accent, offset 1px).
4. Nilai token berubah → implementasi SwiftUI WAJIB memakai nilai baru dari tokens.md (accent sebagai teks ≠ accent sebagai kontrol).
**Keputusan owner:** "Secara umum setuju, cuma text label di node overflow mesti di fix" — revisi diterapkan (label node block + ellipsis, node card 168px, ikon 22px, dot status dipindah ke badge sudut kanan-atas; diverifikasi light + dark) → **FROZEN**.
**Bukti commit:** draft `141000e`, revisi label + freeze tercantum di git log berikutnya.

## Deliverable final (terkunci)

| File | Isi |
|---|---|
| `docs/design/tokens.md` | Semua token visual: warna semantik light/dark, node-type color+icon mapping (11 NodeKind), state tokens (`NodeExecutionStatus`), tipografi, spacing/radius, kontrol/fokus/seleksi, chart palette, aturan kontras & aksesibilitas, pemetaan ke SwiftUI |
| `docs/design/shell.html` | Prototype hi-fi 4-region workspace (Spek §3.1): toolbar, sidebar, canvas, inspector (tab Config/Preview/Profile), light+dark, data dummy realistis |

## Keputusan yang terkunci (berlaku untuk semua card [UI] berikutnya)

1. Semua warna/tipografi/spasi dari `tokens.md` — tidak ada hard-code warna di view (Spek §3.7).
2. Node card: garis kiri 3px warna tipe + ikon tint + label; status = badge dot sudut kanan-atas; label teks block + ellipsis (tidak pernah menimpa indikator).
3. Satu aksen (biru sistem); warna node semantik dan tidak pernah satu-satunya pembawa makna.
4. Light + dark didukung dari awal; dark bukan satu-satunya tema.
5. Angka/jumlah/durasi memakai monospaced digits.
6. SF Symbol names pada tokens.md diverifikasi saat implementasi P3 (aturan A1 — nama di-fit, bukan diingat).

## Perubahan selanjutnya

Kontrak visual terkunci. Perubahan apa pun pada token memerlukan review eksplisit owner + entri baru di file ini (tanggal + alasan).
