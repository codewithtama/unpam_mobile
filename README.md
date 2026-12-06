# The PAMs — Portal Perkuliahan & Akademik Terpadu UNPAM

[![Flutter](https://img.shields.io/badge/Flutter-3.41.7-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.11.5-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Release](https://img.shields.io/badge/Release-v1.0.105-10B981?logo=github&logoColor=white)](https://github.com/codewithtama/unpam_mobile/releases/tag/v1.0.105)
[![Tests](https://img.shields.io/badge/Tests-194%20Passed-brightgreen?logo=checkmarx&logoColor=white)](test/widget_test.dart)
[![Platform](https://img.shields.io/badge/Platform-Android%20(API%2021%2B)-3DDC84?logo=android&logoColor=white)](https://android.com)

**The PAMs** adalah aplikasi Android untuk membantu mahasiswa Universitas Pamulang mengakses layanan perkuliahan dan akademik secara terpadu — mulai dari **Beranda**, **Jadwal Kuliah**, **Presensi**, **E-Learning (Mentari)**, hingga **Profil Akademik** dan **Asisten AI** — dalam satu antarmuka yang cepat dan nyaman.

---

## Galeri Screenshot Aplikasi

| Home (Beranda) | Jadwal Kuliah | Presensi & Kehadiran | E-Learning (Mentari) |
| :---: | :---: | :---: | :---: |
| <img src="docs/screenshots/home.jpg" width="210" alt="Home Dashboard" /> | <img src="docs/screenshots/jadwal.jpg" width="210" alt="Jadwal Kuliah" /> | <img src="docs/screenshots/presensi.jpg" width="210" alt="Presensi dan Jadwal" /> | <img src="docs/screenshots/elearning.jpg" width="210" alt="Ruang Kelas E-Learning" /> |

| Profile & Grafik IPK | The PAMs AI Assistant | Parafrase Akademik |
| :---: | :---: | :---: |
| <img src="docs/screenshots/profile.jpg" width="210" alt="Profile & Grafik IPK" /> | <img src="docs/screenshots/ai_assistant.jpg" width="210" alt="The PAMs AI Assistant" /> | <img src="docs/screenshots/ai_parafrase.jpg" width="210" alt="Parafrase Akademik" /> |

---

## Fitur Utama

### 1. Home (Beranda)
- Ringkasan status perkuliahan, jumlah mata kuliah aktif, dan pengingat tugas/forum yang sedang terbuka.
- Akses cepat ke **AI Assistant** dan **AI Parafrase**.
- Kartu notifikasi balasan forum terbaru dan tombol uji notifikasi pop-up.

### 2. Jadwal Kuliah & Pengingat Tenggat
- Daftar jadwal kuliah per semester dan per kelas lengkap dengan jam, durasi, dosen pengampu, dan ruangan.
- Pemantau tenggat tugas aktif beserta pengingat lokal otomatis.

### 3. Presensi & Kehadiran
- Ringkasan persentase kehadiran semester berjalan (*Hadir*, *Absen*, *Belum*).
- Rincian status kehadiran per mata kuliah dan per pertemuan.

### 4. E-Learning (Mentari)
- Daftar kelas aktif per semester dengan filter tugas aktif dan progres penyelesaian.
- Akses materi, forum diskusi, kuis, tugas, dan kuesioner secara terpadu.
- Dukungan pemantauan balasan forum di latar belakang (*Background Watcher*) dengan notifikasi pop-up dan layar kunci.

### 5. Profile & Akademik
- Kartu Tanda Mahasiswa (KTM) digital dengan opsi lihat dan unduh.
- Ringkasan IPK, total SKS, semester berjalan, serta grafik perkembangan IPK & IPS.
- Pengaturan tema (*Light / Dark Mode*), pemantau forum latar belakang, cek pembaruan aplikasi (OTA), dan informasi pengembang.

### 6. The PAMs AI & Parafrase Akademik
- Asisten AI multi-provider untuk tanya jawab materi kuliah dan tugas.
- **Parafrase Akademik** dengan 4 gaya penulisan (*Akademis & Baku*, *Lugas & Alami*, *Ringkas & Padat*, *Ekspansif & Analitis*) serta opsi rekomendasi sitasi APA.

---

## Prasyarat & Cara Menjalankan

### Prasyarat Pengembangan
- **Flutter SDK**: `3.41.7` (Channel `stable`)
- **Dart SDK**: `3.11.5`
- **JDK**: Versi 17
- **Android SDK**: Min SDK 21 (Android 5.0), Target SDK 34 (Android 14)

### Langkah Menjalankan Proyek
```bash
# 1. Clone repositori
git clone https://github.com/codewithtama/unpam_mobile.git
cd unpam_mobile

# 2. Unduh dependensi
flutter pub get

# 3. Jalankan static analysis
flutter analyze --no-pub

# 4. Jalankan seluruh unit & widget tests
flutter test --no-pub

# 5. Jalankan aplikasi pada perangkat Android
flutter run
```

---

## Privasi & Keamanan
1. Autentikasi akun diproses langsung ke layanan resmi Universitas Pamulang; kata sandi tidak dikirim ke server pihak ketiga.
2. API key AI yang dimasukkan pengguna disimpan secara lokal di perangkat dan hanya digunakan saat pengguna menjalankan fitur AI.
3. Data jadwal, cache, dan pengaturan notifikasi diproses secara lokal di perangkat pengguna.
