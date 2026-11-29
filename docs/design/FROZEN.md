# FROZEN — Design Foundation (P1)

**Tanggal freeze:** 2026-11-29 (sesi eksekusi TASK-P1-005)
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
