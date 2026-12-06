# The PAMs — Portal Perkuliahan & Akademik Terpadu UNPAM

[![Flutter](https://img.shields.io/badge/Flutter-3.41.7-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.11.5-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Release](https://img.shields.io/badge/Release-v1.0.100-10B981?logo=github&logoColor=white)](https://github.com/codewithtama/unpam_mobile/releases/tag/v1.0.100)
[![Tests](https://img.shields.io/badge/Tests-192%20Passed-brightgreen?logo=checkmarx&logoColor=white)](test/widget_test.dart)
[![AI Providers](https://img.shields.io/badge/AI%20Providers-32%20Engines-6366F1?logo=openai&logoColor=white)](#4-the-pams-ai-multi-engine-32-provider--vision-ocr)
[![Platform](https://img.shields.io/badge/Platform-Android%20(API%2021%2B)-3DDC84?logo=android&logoColor=white)](https://android.com)

**The PAMs** adalah aplikasi Android native berkinerja tinggi yang menyatukan ekosistem perkuliahan Universitas Pamulang — **Mentari LMS (`mentari.unpam.ac.id`)** dan **MyUnpam SIAKAD (`my.unpam.ac.id`)** — ke dalam satu antarmuka modern yang cepat, responsif, dan terintegrasi dengan **32 provider AI** serta notifikasi real-time.

Aplikasi ini menggabungkan akses **API Native** (untuk forum diskusi, pretest/posttest, materi, tugas, biodata, KTM digital, KHS, dan grafik IPK) dengan **Dual-Isolated WebView Fallback** yang dilengkapi jembatan unduhan berkas `blob:`, pemintas proteksi Cloudflare Turnstile, brankas login biometrik (*Android Hardware Keystore*), serta pembaruan aplikasi otomatis (*In-App OTA Updater*) berbasis CPU ABI.

---

## Galeri Screenshot Aplikasi

| Home (Beranda) | Jadwal Kuliah | Presensi & Kehadiran | E-Learning (Mentari) |
| :---: | :---: | :---: | :---: |
| <img src="docs/screenshots/home.jpg" width="210" alt="Home Dashboard" /> | <img src="docs/screenshots/jadwal.jpg" width="210" alt="Jadwal Kuliah" /> | <img src="docs/screenshots/presensi.jpg" width="210" alt="Presensi dan Jadwal" /> | <img src="docs/screenshots/elearning.jpg" width="210" alt="Ruang Kelas E-Learning" /> |

| Profile & Grafik IPK | The PAMs AI Assistant | Parafrase Akademik |
| :---: | :---: | :---: |
| <img src="docs/screenshots/profile.jpg" width="210" alt="Profile & Grafik IPK" /> | <img src="docs/screenshots/ai_assistant.jpg" width="210" alt="The PAMs AI Assistant" /> | <img src="docs/screenshots/ai_parafrase.jpg" width="210" alt="Parafrase Akademik" /> |

---

## Daftar Isi
1. [Arsitektur Sistem](#arsitektur-sistem)
2. [Fitur Utama Secara Mendalam](#fitur-utama-secara-mendalam)
   - [1. Beranda Terpadu (Home Dashboard)](#1-beranda-terpadu-home-dashboard)
   - [2. Mentari LMS Native & Notifikasi Balasan Forum](#2-mentari-lms-native--notifikasi-balasan-forum)
   - [3. MyUnpam SIAKAD & Pusat Akademik Native](#3-myunpam-siakad--pusat-akademik-native)
   - [4. The PAMs AI Multi-Engine (32 Provider) & Vision OCR](#4-the-pams-ai-multi-engine-32-provider--vision-ocr)
   - [5. Jadwal Kuliah, Tugas Aktif & Deadline Tracker](#5-jadwal-kuliah-tugas-aktif--deadline-tracker)
   - [6. Keamanan, Biometrik & Gerbang Izin](#6-keamanan-biometrik--gerbang-izin)
   - [7. In-App OTA Updater & Riwayat Rilis Live](#7-in-app-ota-updater--riwayat-rilis-live)
3. [Struktur Direktori Proyek](#struktur-direktori-proyek)
4. [Prasyarat & Cara Menjalankan](#prasyarat--cara-menjalankan)
5. [Kompilasi & Rilis APK Split-per-ABI](#kompilasi--rilis-apk-split-per-abi)
6. [Keamanan & Kepatuhan Privasi](#keamanan--kepatuhan-privasi)

---

## Arsitektur Sistem

```mermaid
graph TD
    A[Mulai Aplikasi] --> B[AppGate Router]
    B -->|Syarat & Ketentuan Belum Disetujui| C[UserAgreementScreen<br/>Timer Wajib 15 Detik]
    C -->|Setuju| D[PermissionGateScreen<br/>Gerbang Izin Wajib]
    B -->|Ada Izin Belum Disetujui| D
    D -->|Semua Izin Disetujui| E[MainNavigationScreen<br/>Shell 5 Tab Native]

    subgraph "MainNavigationScreen (5 Tab Utama)"
        E --> T0[Tab 0: Home<br/>HomeDashboardScreen]
        E --> T1[Tab 1: Jadwal<br/>ScheduleScreen]
        E --> T2[Tab 2: Presensi<br/>AttendanceScreen]
        E --> T3[Tab 3: E-Learning<br/>MentariHomeScreen]
        E --> T4[Tab 4: Profile<br/>AcademicHubScreen]
    end

    subgraph "Mentari Native & Background Watcher"
        T3 --> M1[Materi 21 Pertemuan & RPS]
        T3 --> M2[Forum Diskusi Native + AI<br/>& Pill Ubah AI]
        T3 --> M3[Pretest & Posttest Native<br/>AI Auto-Solve & Pill Ubah AI]
        T3 --> M4[Tugas Upload, Ekstraksi PDF AI<br/>& Generator .docx]
        M2 -->|Balasan Baru / Background ±15m| N1[Heads-Up & Lockscreen Notif<br/>+ Kartu Beranda]
    end

    subgraph "The PAMs AI Engine (32 Provider)"
        T0 --> AI1[AiService + Stopwatch<br/>Waktu Respons dalam Detik]
        AI1 --> AI2[Multi-Key Pool + Cooldown 65s<br/>Mode Ketat / Auto-Failover]
        AI1 --> AI3[Vision OCR + Mini AI Overlay<br/>+ Parafrase Akademik 4 Mode]
    end

    subgraph "Layanan Inti, Keamanan & OTA"
        E --> S1[StorageService + SecureStorage<br/>Android Hardware Keystore]
        E --> S2[UpdateCheckerService<br/>GitHub API + Resume .part Recovery]
        E --> S4[BackgroundWatcherService<br/>WorkManager Periodic Sync]
        T4 --> S3[WebViewDownloadBridge<br/>W3C Blob PDF Extractor]
    end
```

---

## Fitur Utama Secara Mendalam

### 1. Beranda Terpadu (Home Dashboard)
* **Ringkasan Real-Time Mahasiswa**: Menampilkan sapaan waktu Indonesia, status koneksi sesi Mentari & MyUnpam, kartu **Jadwal Kuliah Hari Ini**, daftar **Tugas & Forum Terbuka**, serta tombol aksi cepat ke portal maupun alat AI.
* **Kartu Notifikasi Balasan Forum**: Ketika ada teman sekelas atau dosen yang membalas postingan Anda di Forum Mentari, kartu notifikasi biru muncul langsung di Beranda lengkap dengan tombol **Lihat Diskusi** dan tombol tutup.
* **Tata Letak Vertikal Bebas Overflow**: Seluruh komponen diuji responsif untuk berbagai ukuran layar ponsel dan skala teks aksesibilitas besar.

### 2. Mentari LMS Native & Notifikasi Balasan Forum
* **Akses Native Cepat Tanpa Reload**: Menelusuri daftar mata kuliah, pertemuan 1–21, status ketuntasan e-learning, unduhan materi PDF/PPT/RPS, hingga kuesioner dosen secara native.
* **Forum Diskusi Native + Bantuan AI Lengkap**:
  * Membaca seluruh topik dan komentar kelas dengan rapi, mendukung lampiran gambar/file.
  * **Buat Draf Jawaban AI**, **Buat 4 Pertanyaan ke Dosen**, **Tanggapi Pendapat Teman** (dengan pilihan gaya bahasa), dan **Cek Kemiripan** terhadap komentar teman sekelas sebelum mengirim.
  * Dilengkapi **Pill Ubah AI** langsung di pojok kanan atas `AppBar` untuk mengganti atau mengetes provider AI tanpa keluar dari forum.
* **Notifikasi Pop-Up Heads-Up & Background Watcher**:
  * Memindai topik pada forum mata kuliah, mencocokkan kepemilikan postingan (`authorNim`, `user.username`, `mahasiswa.username`), dan memunculkan **Heads-up & Lockscreen Notification** (`Importance.max`, `NotificationVisibility.public`, kanal `the_pams_forum_reply_v3`) ketika ada balasan baru, dilengkapi tombol **Tes Pop-Up** dan pintasan **Atur Pop-Up** ke pengaturan kanal Android.
  * Didukung **Background Watcher** (`workmanager`) yang mengecek balasan forum secara berkala (±15 menit saat ada internet) meski aplikasi ditutup, dengan toggle kontrol di halaman Profile.
* **Pretest & Posttest Native**:
  * Mendukung pengerjaan soal pilihan ganda dengan timer hitung mundur, **AI Auto-Solve** (dengan cache jawaban Pretest ke Posttest), serta **Pill Ubah AI** langsung di `AppBar` kuis.
* **Penugasan & Generator `.docx`**:
  * Upload berkas lampiran langsung via `POST /api/file` dan submit tugas via `POST /api/assigment`, plus generator dokumen Word `.docx` OOXML siap pakai lengkap dengan halaman sampul UNPAM.

### 3. MyUnpam SIAKAD & Pusat Akademik Native
* **Kartu Tanda Mahasiswa (KTM) Digital**: Menampilkan profil, NIM, program studi, dan foto mahasiswa secara native.
* **Grafik IPS/IPK & KHS per Semester**: Visualisasi tren indeks prestasi (`GpaChartCard`) beserta rincian nilai, SKS lulus, mutu, riwayat semester, dan data ajuan cuti.
* **Presensi, Jadwal & Tagihan**: Memantau rekap kehadiran (`H`, `Alpha`, persentase), jadwal perkuliahan, status pembayaran, serta daftar **Akses Portal Terotorisasi** (`LB`, `LSP`, `SISPEMA`, `SISKERMA`).
* **WebView Fallback & Ekstraksi PDF `blob:`**:
  * Jika suatu halaman portal belum memiliki tampilan native, pengguna tetap dapat membukanya di WebView terisolasi lengkap dengan pemintas Cloudflare Turnstile dan ekstraksi PDF `blob:` langsung dari memori browser saat menekan tombol **CETAK** KRS/KHS/Kartu Ujian.

### 4. The PAMs AI Multi-Engine (32 Provider) & Vision OCR
* **Mendukung 32 Provider AI Global & Aggregator**:
  * **Utama & Populer**: Google Gemini, **GroqCloud** (inferensi LPU super cepat), DeepSeek, Anthropic Claude, Alibaba Qwen, OpenAI, OpenRouter, BazaarLink AI, Kimi (Moonshot).
  * **Aggregator & Jalur Alternatif**: Mistral, xAI, Cohere, Cloudflare Workers AI, NVIDIA NIM, Ollama Cloud, Zhipu AI, SiliconFlow, ModelScope, OVHcloud, Kilo Code, LLM7, AionLabs, AxForge, Chutes, GLHF, Gonka Broker, OpenCode Zen, RunCrate, Agnes, Cline, Perch, serta **Free Cloud** tanpa API key.
* **UI Chat Minimalis & Fokus Percakapan**:
  * Header bersih tanpa judul terpotong (`showThemeToggle: false`), hanya menampilkan **pill Model AI** dan **1 menu `⋮`** (*Pilih / Tes Model AI*, *Fokus Mata Kuliah*, *Parafrase Akademik*, *Mode Split Layar*, *Bersihkan Chat*).
  * **Guard Anti-Latihan-Soal Otomatis**: Asisten AI tidak akan tiba-tiba memunculkan kartu latihan soal kecuali pengguna memang memintanya (`buatkan kuis`, `latihan soal`, `contoh soal`, dll.).
* **Indikator Waktu Respons (Satuan Detik) di Semua Fitur AI**:
  * Setiap respons di **Chat AI Utama**, **Mini AI Overlay**, **Forum AI Mentari**, dan **Parafrase Akademik** menampilkan nama provider beserta durasi responsnya dalam detik (mis. `Groq • 0.4 dtk`).
* **Diagnostik API Key & Mode Ketat (Strict Mode)**:
  * Di `AiModelConfigSheet`, tersedia kolom pencarian provider, input multi-key per baris (rotasi round-robin + cooldown otomatis 65 detik saat kena rate limit `429`), tombol **Tes** untuk mengecek keaslian kunci serta pesan error HTTP asli (`401`/`403`/`404`/`429`), dan sakelar **"Pindah Otomatis jika AI Penuh/Error"**. Jika dimatikan, AI terkunci ketat pada provider pilihan Anda tanpa diam-diam berpindah ke provider lain.
* **Parafrase Akademik (4 Mode)**:
  * Mode *Akademis & Baku*, *Lugas & Alami (Humanizer)*, *Ringkas & Padat*, dan *Ekspansif & Analitis*, dilengkapi perbandingan visual sebelum-sesudah, opsi saran sitasi APA 7th Edition, pemilih model AI di header, auto-scroll ke hasil, dan pesan error asli provider jika gagal (tanpa fallback palsu).
* **Split-Screen Mini AI Overlay & Vision OCR**:
  * Panel AI mengambang di atas WebView portal yang bisa diubah ukurannya, mampu menyedot teks terpilih dari halaman web dan menyuntikkan jawaban langsung ke editor LMS, serta mendukung analisis screenshot/foto soal untuk provider Vision.

### 5. Jadwal Kuliah, Tugas Aktif & Deadline Tracker
* Tab **Jadwal** menyajikan 3 sub-tab: **Hari Ini**, **Mingguan**, dan **Deadline** (diurutkan berdasarkan urgensi dengan kode warna merah `≤1 hari`, oranye `≤3 hari`, hijau `>3 hari`).
* Pengingat lokal otomatis (`DeadlineReminderService`) untuk tenggat H-0, H-1, dan H-3 melalui kanal notifikasi terpisah agar tidak bentrok dengan notifikasi forum atau OTA.

### 6. Keamanan, Biometrik & Gerbang Izin
* **Biometric Auto-Login Vault**: Menyimpan NIM dan kata sandi terenkripsi di *Android Hardware Keystore* (`flutter_secure_storage`) dan mengisi form login secara otomatis setelah verifikasi sidik jari/wajah.
* **Mandatory Permission Gatekeeper**: Memverifikasi izin Notifikasi, Kamera, dan Penyimpanan dengan pintasan langsung ke Pengaturan Aplikasi bila ditolak permanen.
* **User Agreement 15 Detik**: Layar etika penggunaan akademik dengan hitung mundur wajib sebelum masuk ke aplikasi.

### 7. In-App OTA Updater & Riwayat Rilis Live
* **Deteksi Rilis Otomatis**: Mengecek rilis terbaru dari GitHub Releases API secara silent di latar belakang dan menampilkan notifikasi heads-up + dialog unduhan berprogress.
* **Pemulihan Download Tangguh**: Mendukung HTTP `Range` resume dengan pembersihan file `.part` otomatis saat menerima HTTP `416`/`400`/`403`, dukungan redirect penuh (`followRedirects: true`, `maxRedirects: 10`), hingga 5x retry otomatis, dan fallback `copy + delete` saat rename file APK sebelum instalasi via `open_filex`.
* **Split-per-ABI Pintar**: Otomatis memilih APK yang sesuai CPU perangkat (`arm64-v8a`, `armeabi-v7a`, atau `x86_64`) agar hemat kuota (~20–24 MB).
* **Riwayat Rilis Live**: Menampilkan daftar rilis lengkap beserta changelog langsung dari GitHub API dengan cache offline.

---

## Struktur Direktori Proyek

```text
unpam_mobile/
├── .github/workflows/                 # CI/CD build & release GitHub Actions
├── android/                           # Konfigurasi native Android (Gradle, Manifest, Keystore)
├── assets/
│   ├── animations/                    # Aset animasi Lottie (.lottie / .json)
│   ├── fonts/                         # Font PlusJakartaSans (Regular..ExtraBold)
│   ├── icon/app_icon.png              # Ikon resmi aplikasi The PAMs
│   └── logos/                         # Aset logo pendukung
├── docs/
│   └── screenshots/                   # Screenshot antarmuka aplikasi untuk README
├── lib/
│   ├── core/
│   │   ├── constants/                 # URL portal, script JS, & konstanta aplikasi
│   │   ├── network/                   # Cloudflare clearance modal & helper jaringan
│   │   ├── providers/                 # ThemeProvider (Light/Dark mode)
│   │   ├── services/                  # NotificationService, StorageService, FileDownloadService, dll.
│   │   ├── utils/                     # Utilitas logging, token portal, & helper umum
│   │   └── widgets/                   # CampusCurvedHeader, LiquidGlass, Toast, Loading
│   ├── features/
│   │   ├── academic/                  # MyUnpam SIAKAD native (KTM, KHS, Grafik IPK, Profil)
│   │   ├── ai_assistant/              # 32-provider AiService, Chat minimalis, Parafrase, Overlay
│   │   ├── auth/                      # Biometric Vault & Quick Prompt Sheet
│   │   ├── home/                      # HomeDashboardScreen (Beranda super-app)
│   │   ├── mentari/                   # Mentari LMS native (Materi, Forum, Kuis, Tugas, Kuesioner)
│   │   ├── onboarding/                # UserAgreementScreen & PermissionGateScreen
│   │   ├── portal/                    # MainNavigationScreen (5 tab) & WebView bridge
│   │   ├── schedule/                  # Jadwal Kuliah & Deadline Tracker + Reminder
│   │   └── updater/                   # In-App OTA Updater & Release History Dialog
│   ├── theme/                         # AppTheme & AppColorTokens (Light & Dark)
│   └── main.dart                      # Entrypoint aplikasi & MultiProvider setup
├── test/                              # Suite unit & widget tests (192 tests)
├── pubspec.yaml                       # Dependensi & versi aplikasi (v1.0.100+100)
└── README.md                          # Dokumentasi proyek
```

---

## Prasyarat & Cara Menjalankan

### Prasyarat Pengembangan
* **Flutter SDK**: `3.41.7` (Channel `stable`)
* **Dart SDK**: `3.11.5`
* **Java Development Kit (JDK)**: Versi 17
* **Android SDK**: Min SDK 21 (Android 5.0), Target SDK 34 (Android 14)

### Langkah Menjalankan Proyek
```bash
# 1. Clone repositori
git clone https://github.com/codewithtama/unpam_mobile.git
cd unpam_mobile

# 2. Unduh dependensi (atau gunakan --no-pub jika offline/proxy)
flutter pub get

# 3. Jalankan static analysis (0 warning / 0 error)
flutter analyze

# 4. Jalankan seluruh unit & widget tests (192 tests)
flutter test --no-pub

# 5. Jalankan aplikasi pada perangkat Android
flutter run
```

---

## Kompilasi & Rilis APK Split-per-ABI

```bash
# Kompilasi APK rilis terpisah per arsitektur CPU (~20MB - 24MB)
flutter build apk --release --split-per-abi --no-pub --obfuscate --split-debug-info=build/app/outputs/symbols
```

Lokasi berkas APK hasil build:
* `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` — Ponsel Android modern 64-bit (~22.9 MB)
* `build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk` — Ponsel Android 32-bit (~20.7 MB)
* `build/app/outputs/flutter-apk/app-x86_64-release.apk` — Emulator / perangkat x86_64 (~24.4 MB)

---

## Keamanan & Kepatuhan Privasi

1. **Integritas Sesi & Kredensial Pengguna**: Autentikasi Mentari LMS dan MyUnpam SIAKAD diproses langsung ke server resmi Universitas Pamulang; kata sandi tidak pernah dikirim ke server pihak ketiga.
2. **Penyimpanan Biometrik Hardware-Backed**: Kredensial login biometrik dienkripsi di *Android Hardware Keystore* melalui `flutter_secure_storage`.
3. **Kerahasiaan API Key AI**: Seluruh API Key pengguna disimpan secara lokal di perangkat dan dikirim hanya ke endpoint resmi provider AI terkait melalui HTTPS.
4. **Data Lokal & Privasi**: Jadwal kuliah, cache jawaban kuis, dan notifikasi forum diproses lokal di perangkat pengguna.
