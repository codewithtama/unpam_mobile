# Panduan Rilis & Pengaturan Proyek (`unpam_mobile`)

Dokumen ini menjadi acuan otomatis untuk agent dan pengembang saat membangun, menguji, atau merilis pembaruan **The PAMs (`unpam_mobile`)**.

---

## 1. Aturan Rilis Pembaruan: `UPDATE PATCH` vs `UPDATE OTA`

Proyek ini memakai **Hybrid Shorebird Code Push + GitHub Releases APK OTA** melalui [.github/workflows/release-apk.yml](.github/workflows/release-apk.yml) dan [shorebird.yaml](shorebird.yaml).

### A. Update Minor / Patch (`UPDATE PATCH`)

Gunakan untuk perubahan **kode Dart/UI/logic/AI/API** tanpa menyentuh konfigurasi native atau menambah plugin di `pubspec.yaml`:

1. **JANGAN ubah `version:` di `pubspec.yaml`** (tetap mengikuti versi rilis APK dasar aktif, mis. `1.0.152+3152`).
2. Commit perubahan seperti biasa.
3. Buat & push tag berakhiran **`-patch`** (contoh: `v1.0.152-patch1`, `v1.0.152-patch2`):

   ```powershell
   git tag v1.0.152-patch1
   git push origin refs/heads/main:refs/heads/main refs/tags/v1.0.152-patch1
   ```

4. GitHub Actions otomatis menjalankan `shorebird patch android --track=stable --release-version=latest` (ukuran patch ~100 KB–2 MB, terunduh di background tanpa installer Android).

### B. Update Besar / Native (`UPDATE OTA`)

Gunakan **hanya** jika ada perubahan native (`android/`, `AndroidManifest.xml`, `build.gradle.kts`, ikon, atau tambah/ubah package plugin di `pubspec.yaml`):

1. Naikkan `version:` di `pubspec.yaml` dengan **`versionCode` berlanjut di atas `3152`** (contoh: `1.0.153+3153`, `1.0.154+3154`).
   > **Penting:** Jangan pernah menurunkan `versionCode` di bawah `2147` (offset `--split-per-abi` lama) atau memakai ulang `versionCode` yang sudah pernah dirilis ke Shorebird (`exit code 70`).
2. Tambahkan ringkasan perubahan di bagian paling atas `RELEASE_NOTES.md` (`## Versi 1.0.xxx (Terbaru)`).
3. Commit, buat tag `v1.0.xxx`, dan push `main` + tag ke `origin`.
4. GitHub Actions otomatis mem-build APK `arm64-v8a` (~26 MB) lewat `shorebird release android --artifact apk --target-platform=android-arm64` dan mengunggah `app-release.apk` serta `app-arm64-v8a-release.apk` ke GitHub Releases.

---

## 2. Perintah Verifikasi Lokal (Windows PowerShell 5.1)

- **Analyze & Unit/Widget Tests** (bypass proxy lokal):

  ```powershell
  $env:NO_PROXY='127.0.0.1,localhost'; $env:no_proxy='127.0.0.1,localhost'
  flutter analyze --no-pub
  flutter test --no-pub
  ```

- **Git Push / Pub Get** (bersihkan env proxy jika terblokir):

  ```powershell
  $env:HTTP_PROXY=$null; $env:HTTPS_PROXY=$null; $env:http_proxy=$null; $env:https_proxy=$null
  ```

Tugasmu: hilangkan SEMUA warna transparan di project ini. Semua warna UI harus solid (hex penuh, tanpa alpha).

Cari dan ganti semua bentuk transparansi berikut:

- rgba(), hsla(), rgb()/hsl() dengan alpha, #RRGGBBAA, dan #RGBA
- color-mix() yang menghasilkan warna transparan, dan var() yang nilainya transparan
- opacity di bawah 1 pada elemen UI
- Tailwind: bg-opacity-*, text-opacity-*, border-opacity-*, opacity-*, dan warna dengan slash seperti bg-green-500/50 atau bg-black/40
- transparent, bg-transparent, dan background: transparent

Cara menggantinya:

1. Untuk setiap warna transparan, hitung warna solid hasil tampilannya di atas background asli elemen tersebut. Ganti dengan hex solid hasil perhitungan itu, supaya tampilannya tetap sama tetapi tidak lagi transparan.
2. Jika elemen berada di atas background yang berbeda-beda, pilih warna solid dari background yang paling sering tampil, lalu beri tahu saya.
3. Gunakan hex 6 digit (#RRGGBB) untuk semua warna. Jangan pakai alpha.
4. Pertahankan tema light dan dark yang sudah ada. Warna di dark mode juga harus solid.
5. Pastikan state hover, active, focus, dan disabled juga solid.

Aturan ketat:

- Jangan ubah logika, teks, struktur HTML, onClick, atau fitur apa pun.
- Jangan refactor atau memperbaiki hal lain yang tidak diminta.
- Jika ada transparansi yang sengaja dan fungsional, misalnya overlay modal atau backdrop, JANGAN ubah dulu. Tunjukkan lokasinya dan tanyakan kepada saya.
- Jika warna dipakai dari variabel global atau theme, ubah di definisi variabelnya, bukan per komponen, dan beri tahu saya.

Verifikasi:

- Cari ulang di seluruh project dengan grep untuk: rgba(, hsla(, bg-opacity, text-opacity, border-opacity, opacity-, transparent, slash opacity Tailwind seperti /50, dan #[0-9a-fA-F]{8}. Pastikan tidak ada yang tersisa, atau jelaskan sisa yang sengaja dibiarkan.
- Jalankan aplikasi dan cek tampilan light dan dark mode jika memungkinkan.

Laporan akhir:

- Daftar file yang diubah beserta jumlah perubahannya.
- Daftar warna transparan yang masih tersisa beserta alasannya.
- Tampilkan 2 sampai 3 contoh perubahan sebelum dan sesudah.
