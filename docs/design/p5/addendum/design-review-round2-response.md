# P5 addendum — Response to independent review round 2 (delta)

> **Author:** sesi desain `TASK-P5-DESIGN-2` · **Review target:** `design-review-round2.md`
> (PASS-WITH-CAVEATS) · **Status: DRAFT — BUKAN FROZEN.**
> Perbaikan delta setelah round 2; reviewer diminta melakukan delta-check singkat, bukan round 3 penuh.

---

## 1. Ringkasan

| Temuan round 2 | Severity | Perbaikan |
|---|---|---|
| **R2-01** fokus jatuh ke `body` setelah Start dialog Cancel/Esc | MAJOR (AX) | `requestStart()` menyimpan pemicu; `closeStart()` mengembalikan fokus ke `Start`; setelah konfirmasi + load, fokus ke header panel (`focusHeaderAfterLoad`) |
| **R2-02** prototipe join menampilkan banner default yang tidak ada di J-01/J-02 | MINOR | `joinBanner()` mengembalikan string kosong pada state idle; banner hanya saat dirty/preview/applied/run |
| **R2-03** klaim “diff hanya dua opsi” terlalu kuat | MINOR | Caption J-01/J-02, response round 1, dan rubrik A-B7 menyebut “elemen kontrak WF-04 tidak berubah; blok example many-to-many ada di J-05” |
| **R2-04** dialog Start selalu muncul meski flow kosong | MINOR | Copy diselaraskan: prototipe selalu menampilkan dialog karena flow latihan berisi konten; `[UI]` boleh melewati hanya bila flow benar-benar kosong; jangan menjanjikan “boleh langsung” tanpa kondisi |
| **R2-05** mock `alertdialog` tidak menahan Tab | MINOR | Batasan mock dicatat di `a11y-keyboard.md` §2.5 dan footer prototipe; native alert `[UI]` wajib menahan fokus |

Tidak ada blocker baru; tidak ada perubahan kontrak/angka/token.

---

## 2. Bukti

### R2-01

- `requestStart(id, trigger)` menyimpan `state.startTrigger`.
- `closeStart(restore=true)` memanggil `.focus()` pada pemicu bila masih ada di DOM.
- `confirmStart()` memakai `closeStart(false)`, lalu `focusHeaderAfterLoad=true`; setelah load selesai fokus ke `#chTray .gc-head`.
- Playwright:
  - Start → Cancel: `document.activeElement` = tombol `Start` (bukan `body`).
  - Start → Esc: fokus kembali ke `Start`.
  - Start → Confirm → load selesai: fokus di `.gc-head` panel.

### R2-02

- `joinBanner()` idle → `''`. Playwright: `#joinInspector .banner` = 0 pada state default, sama seperti J-01/J-02.
- Banner tetap muncul saat `Unapplied changes`, `Preview only`, `Applied`, `Run completed`.

### R2-03

- `wireframes.html` J-01 caption: “Contract elements are unchanged; the two extra selector options are added, and the example many-to-many block lives in J-05.”
- `design-review-round1-response.md` R1-01: klaim “hanya dua opsi” diganti “elemen kontrak sama; dua opsi ditambah; blok example di J-05”.
- `review-checklist.md` A-B7: “key pairs” masuk daftar tidak berubah; J-05 untuk example.

### R2-04

- `flow-copy.md` §3.7: prototipe selalu menampilkan dialog karena flow latihan berisi konten; `[UI]` boleh melewati hanya bila flow benar-benar kosong; copy tidak menjanjikan “boleh langsung” tanpa kondisi.

### R2-05

- `a11y-keyboard.md` §2.5: mock alertdialog tidak menahan Tab; native alert `[UI]` wajib menahan fokus dan mengembalikan ke pemicu.
- Footer prototipe: `Mock alertdialog: native [UI] alert must trap Tab and restore focus.`

---

## 3. Verifikasi author

```text
- Playwright: focus Cancel/Esc/confirm; join default banner 0; 0 pageerror
- node --check prototype script; tidy -utf8 -qe kedua HTML tanpa mismatched tag
- grep font-size 11/12/13/16/20; hex hanya blok token; no --prop-*
- wireframes 22 frame + 9 crop; overflow horizontal 0; 1280 scrollWidth 1280
```

**Batas:** bukti AX native/VoiceOver dan fokus trap native tetap wajib di `[UI]`; mock HTML bukan
pengganti alert native.

---

## 4. Status

- Addendum tetap DRAFT; tidak ada perubahan `tokens.md`/`FROZEN.md`/`Sources`/`Tests`.
- Menunggu delta-check reviewer + owner visual sign-off.
