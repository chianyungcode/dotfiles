# Klik sekali pada macOS 27

Versi lokal ini memakai [SketchyBar 2.24.1](https://github.com/FelixKratz/SketchyBar/releases/tag/v2.24.1)
dan [PR #892](https://github.com/FelixKratz/SketchyBar/pull/892) pada revisi
`527f407d40f3364366e34914a4b5a1950ace1feb`. Patch ini belum dirilis secara resmi.
Saat menu macOS tersembunyi, SketchyBar berada di atas area yang menangkap klik.
Saat menu muncul, SketchyBar turun agar menu tetap bisa digunakan.

## Mengaktifkan versi lokal

```sh
brew services restart sketchybar --file="$HOME/.config/sketchybar/menu-fix/sketchybar.plist"
```

Homebrew mendaftarkan versi lokal untuk sesi ini dan saat login. Berkas
`sketchybar` di direktori ini harus tetap ada selama layanan itu dipakai.
Periksa program yang aktif dengan perintah berikut. Jalurnya harus berakhir
dengan `menu-fix/sketchybar`.

```sh
launchctl print "gui/$(id -u)/sh.brew.sketchybar" | grep 'program ='
```

Klik nomor workspace lain sekali. Buka menu macOS di tepi atas layar,
tunggu hingga menu tersembunyi lagi, lalu klik ikon aplikasi sekali.
Untuk perubahan konfigurasi berikutnya, gunakan `sketchybar --reload`.

## Kembali ke versi Homebrew

```sh
brew services restart sketchybar
```

Restart tanpa `--file` atau pembaruan Homebrew yang memulai ulang layanan
dapat mengembalikan versi bawaan. Versi lokal tidak ikut diperbarui Homebrew.

## Membangun ulang

Jalankan `/bin/bash ~/.config/sketchybar/menu-fix/build.sh` di Mac Apple Silicon
dengan Xcode dan arsip Homebrew `sketchybar--2.24.1.tar.gz` di cache.
Skrip memeriksa SHA-256 arsip, menerapkan `892.patch`, menguji perubahan level
jendela dengan simulasi, lalu memperbarui executable dan `LICENSE.md`
(`sketchybar.plist` dikelola oleh chezmoi lewat `sketchybar.plist.tmpl`).
Jalankan kembali perintah aktivasi untuk memakai hasilnya.
