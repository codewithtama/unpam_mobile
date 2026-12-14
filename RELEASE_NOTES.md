# Catatan Pembaruan Rilis The PAMs

## Versi 1.0.155 (Terbaru)
- **Tema Chat & Admin Selaras Presensi/Jadwal:** Header bersih sesuai tema aktif lengkap dengan tombol toggle Dark/Light mode.
- **Lampiran Kamera & Dokumen:** Mendukung ambil foto langsung dari kamera serta unggah/unduh/buka dokumen (PDF, Word, Excel, PPT, TXT, ZIP) dengan indikator progres.
- **Detail Profil Mahasiswa & Anti-Fraud (Admin):** Ketuk pengguna di Dashboard Admin untuk melihat biodata akademik terverifikasi, kontak ter-mask, telemetri perangkat/IP, deteksi multi-akun IP, serta audit log moderasi.
- **Penyempurnaan `@mention`:** Pencarian member grup dari server, dukung nama multi-kata, highlight solid di input & bubble, *atomic backspace*, `@semua` (Admin), serta penanda khusus *self-mention*.
- **Stabilitas & Sinkronisasi:** Perbaikan *anti-zombie message*, pelacakan kehadiran online lintas halaman aplikasi, tombol Keluar dari Mode Admin, serta dukungan ikon penuh (`--no-tree-shake-icons`) untuk stabilitas Shorebird Patch berikutnya.

## Versi 1.0.154
- **Dashboard Admin Real-Time:** Memantau pengguna yang sedang online, mata kuliah & pertemuan Mentari yang sedang dikerjakan, pencarian & filter pengguna, serta aksi **Blokir / Buka Blokir (Unblock)** akses aplikasi langsung dari Dashboard Admin.
- **Notifikasi Chat Masuk (DM & Komunitas):** Notifikasi pop-up (*heads-up*) otomatis saat ada pesan baru di Chat Admin (DM) maupun Grup Komunitas, lengkap dengan badge jumlah belum dibaca di ikon tab Chat dan ketuk notifikasi untuk langsung membuka Chat.
- **Keamanan & Privasi Admin:** Menyembunyikan ikon Mode Admin dari bilah atas Chat (aktivasi tetap tersedia secara tersembunyi melalui tekan tahan judul `"Chat & Bantuan"`), serta penegakan blokir otomatis sejak startup dan saat berpindah halaman.

## Versi 1.0.153
- **Chat Komunitas & Private Chat Admin (Anti-Sadap E2EE):** Menambahkan tab **Chat** di bilah navigasi bawah (sebelah Profile) lengkap dengan **Grup Komunitas** dan **Chat Admin (DM)**.
- **Enkripsi End-to-End (X25519 + AES-256-GCM) & `FLAG_SECURE`:** Private Chat DM terenkripsi *end-to-end* langsung di perangkat, dilengkapi **Kode Verifikasi Keamanan (Safety Number)** dan blokir screenshot/screen-recording saat membuka DM.
- **Distribusi API Key 1-Tap:** Admin dapat mengirim API Key langsung di DM dan pengguna cukup menekan **"Pasang API Key"** untuk memasangnya otomatis.
- **UX Setara WhatsApp & Telegram:** Reply/quote pesan, edit pesan (<15 menit), reaksi emoji (`👍 ❤️ 😂 🔥 🙏`), centang biru (`✓✓`), pinned message, pencarian pesan, kompresi gambar 720p, anti-spam server-side, serta kartu **Forum Diskusi Mentari** yang ringkas (*collapsible* per mahasiswa).

## Versi 1.0.152
- Memperbaiki permanen error **"Paket tidak valid"** saat update dari versi pra-Shorebird (`v1.0.147` ke bawah) dengan menaikkan `versionCode` menjadi `3152` (melampaui offset `+2000` dari build `--split-per-abi` lama) sehingga pembaruan langsung berjalan normal tanpa perlu uninstall aplikasi lama.
- Tetap berukuran ramping (**~26 MB** khusus `arm64-v8a`) dengan engine Shorebird aktif untuk update minor otomatis (~100 KB–2 MB) di background.

## Versi 1.0.151
- Memperbaiki error **"Paket tidak valid"** saat update OTA dengan menyediakan aset `app-release.apk` & `app-arm64-v8a-release.apk` (~26 MB) untuk kompatibilitas aplikasi versi lama, validasi header biner APK (`PK\x03\x04` & ukuran minimum `1 MB`), serta APK Signing V3 & V4.
- Rilis dasar engine Shorebird khusus `arm64-v8a` (~26 MB), sehingga update minor berikutnya otomatis memakai **Shorebird Patch** (~100 KB–2 MB).

## Versi 1.0.150

## Versi 1.0.149
- Memperkecil ukuran APK rilis Shorebird secara drastis (khusus arsitektur `arm64-v8a` ~24 MB, bukan APK universal 69 MB) sehingga unduhan APK dasar OTA jauh lebih ringan, sementara pembaruan minor berikutnya tetap otomatis memakai **Shorebird Patch** (~100 KB–2 MB) di background.

## Versi 1.0.148
- Mengaktifkan **Hybrid Shorebird Code Push + GitHub APK OTA**: rilis dasar ini menggunakan engine Shorebird sehingga setelah terpasang 1x di perangkat, update minor/perbaikan bug berikutnya dikirim sebagai patch ringan (~100 KB–2 MB) di background tanpa harus mengunduh ulang APK 23 MB atau membuka installer Android.
- Otomatisasi GitHub Actions untuk mode `apk` (`shorebird release android`) maupun `patch` (`shorebird patch android`).

## Versi 1.0.147
- Menambahkan dukungan **Vision AI** untuk membaca dan menyelesaikan soal/pertanyaan bergambar secara otomatis di **Pretest**, **Posttest**, dan **Forum Diskusi** (termasuk mengunduh aman gambar dari sesi Mentari/data-URI serta memilih otomatis provider Vision seperti Gemini, OpenRouter, NVIDIA NIM, Mistral, Cohere, Z.ai, atau Claude).
- Menambahkan pengamanan anti-nilai-0 pada **Pretest & Posttest**: memverifikasi ulang ke server Mentari sebelum finalisasi `/api/quiz/end`, memblokir pengiriman bila 0 soal terjawab atau ada jawaban yang gagal tersimpan ke server, memberi peringatan saat sisa waktu 15 detik, dan menampilkan gambar soal asli di layar kuis.

## Versi 1.0.146
- Menambahkan rotasi bergiliran (Round-Robin) ke **seluruh provider AI ber-API-key yang terpasang** (Gemini, Groq, OpenRouter, NVIDIA NIM, Mistral, Kimi, Cohere, dll.) sehingga semua AI kebagian giliran secara merata dan tidak menumpuk di Groq/Gemini saja, lengkap dengan toggle **"Putar Semua AI Terpasang (Bergiliran)"** dan tombol **"Simpan"** terpisah di editor API key.
- Memperbaiki bug retry Gemini saat HTTP 400 (header `x-goog-api-key` kini ikut terkirim), mengubah cooldown rate-limit agar berlaku per-provider & per-key (bukan global), dan memastikan mode **The PAMs Cloud AI** memakai jalur Cloud AI tanpa diam-diam memakai kuota key pribadi.
- Memperbaiki kontras & warna dialog **Pembaruan Tersedia! (Update OTA)** agar mengikuti tema Dark/Light Mode sepenuhnya sehingga judul, label, badge ukuran, dan kotak changelog terbaca jelas di mode gelap.

## Versi 1.0.145
- Memperbesar skala animasi infinity pada pull-to-refresh (`visualScale: 3.1` pada lingkaran ramping `50dp`) agar simbol animasi tampil tegas dan proporsional (~67% lebar lingkaran) menggantikan tampilan kecil akibat kanvas kosong 80% pada aset `refresh.lottie`, serta menyelaraskan skala default `refresh.lottie` di seluruh komponen loader.

## Versi 1.0.144
- Memperbaiki proporsi bulatan animasi pull-to-refresh agar ringkas (56dp) dan animasi Lottie mengisi lingkaran dengan pas tanpa ruang kosong melingkar.

## Versi 1.0.143
- Menghapus ikon rantai ("Hubungkan ulang akun") di samping ikon bulan dari header seluruh halaman portal (Jadwal, Absensi, Nilai, Keuangan, Profil Mahasiswa) agar pengaturan akun terpusat rapi di menu Profil.

## Versi 1.0.142
- Memperbaiki kontras teks kartu hero **Profil Mahasiswa** (tidak lagi putih di atas latar terang) serta menambahkan fallback otomatis angka **IPK Berjalan**, **Total SKS**, dan **Semester** dari Riwayat Akademik & Progres Masa Studi.
- Menambahkan fitur **Reset Sesi Portal (API Key Aman)** di tab Profil, di tombol **Incognito**, dan di dialog pop-up global Cloudflare — membersihkan seluruh sesi login, cookie Cloudflare, & cache portal (setara Hapus Data khusus portal) tanpa menghapus satu pun API Key AI.
- Menambahkan pop-up otomatis **"Cloudflare Perlu Reset Sesi?"** jika verifikasi Cloudflare terdeteksi macet > 18 detik.

## Versi 1.0.141
- Memperbaiki modal verifikasi Cloudflare yang sebelumnya menutup terlalu cepat karena membaca cookie `cf_clearance` lama: kini menunggu halaman portal stabil terlebih dahulu dan tidak auto-close saat pengguna berada di halaman login/OTP.
- Menambahkan tombol **Incognito** di modal verifikasi Cloudflare untuk membersihkan cookie, cache, dan localStorage WebView secara bersih total bila Cloudflare macet atau gagal.

## Versi 1.0.140
- Menambahkan tombol/kartu akses cepat **Biodata & Profil Mahasiswa** yang jelas di tab Profil (tepat di atas **Keuangan & Tagihan**) serta item menu **PROFIL & BIODATA** di Menu My UNPAM.

## Versi 1.0.139
- Menyelaraskan desain UI halaman **Keuangan & Tagihan** dan **Profil Mahasiswa** agar seragam dengan halaman **Jadwal Kuliah** (kartu pastel borderless `PastelCardTone` dengan header strip atas, `Divider` halus, dan segmen filter beranimasi).

## Versi 1.0.138
- Menambahkan fitur baru **Ringkasan Keuangan & Tagihan Pembayaran** yang terhubung langsung ke API resmi My UNPAM (`/api/keuangan`), lengkap dengan ringkasan total/sudah dibayar/sisa tagihan, progress pelunasan, filter `Semua / Belum / Lunas`, tombol salin 1-tap untuk Nomor Tagihan/VA, dan riwayat bank/channel pembayaran.
- Menambahkan akses cepat **Keuangan & Tagihan** di halaman Profil/Akademik dan menu My UNPAM.

## Versi 1.0.137
- Memperbaiki halaman Profil / Biodata Mahasiswa yang sebelumnya hanya menampilkan data dasar dari JWT sehingga Nama Ibu Kandung, Nama Ayah/Wali, NIK, Alamat, dan Asal Sekolah tampil `-`: kini otomatis mengambil detail lengkap dari `/api/biodata/mahasiswa` dan menampilkan banner verifikasi/coba lagi bila gagal.
- Melengkapi tampilan biodata dengan Jenis Kelamin, Agama, dan fallback No. Telepon Orang Tua.

## Versi 1.0.136
- Menyempurnakan gaya bahasa AI saat menjawab pertanyaan dosen dan membalas komentar teman di Forum Diskusi Mentari agar jauh lebih alami seperti ketikan mahasiswa sungguhan (menghapus pembuka/penutup template kaku, melarang frasa klise AI dan em-dash, serta menaikkan variasi kalimat).

## Versi 1.0.135
- Memperbaiki error HTTP 404 saat mengunduh lampiran Penugasan Terstruktur: memprioritaskan `https://mentari.unpam.ac.id/api/file/<uuid>` (menggunakan sesi Mentari yang sudah aktif) dengan fallback otomatis ke `https://sakura.unpam.ac.id/api/file/<uuid>` bila 404.

## Versi 1.0.134
- Memperbaiki modal unduhan WebView untuk lampiran Penugasan Terstruktur: memuat `/robots.txt` pada origin `sakura.unpam.ac.id` dan menahan redirect ke halaman login/SSO agar langsung menjalankan same-origin `fetch`.
- Mengaktifkan `setAcceptThirdPartyCookies`, `displayWithHybridComposition`, dan `EagerGestureRecognizer` di Android agar verifikasi Cloudflare Turnstile berjalan penuh, serta menyimpan `User-Agent` sesi setelah unduhan berhasil.

## Versi 1.0.133
- Memperbaiki tuntas unduhan lampiran Penugasan Terstruktur: mencegah bentrok cookie cf_clearance lintas domain (mentari vs sakura), memuat origin sakura.unpam.ac.id agar etch di WebView berjalan same-origin tanpa CORS, dan memasang fallback downloadViaWebView untuk Cloudflare/HTTP 403.

## Versi 1.0.132
- Memperbaiki modal unduhan WebView agar memvalidasi isi berkas biner terlebih dahulu sebelum menutup layar verifikasi.

## Versi 1.0.131
- Memperbaiki unduhan lampiran Penugasan Terstruktur dengan fallback unduh langsung di dalam WebView (downloadViaWebView) saat Dio ditolak Cloudflare.

## Versi 1.0.130
- Memperbaiki unduhan lampiran Penugasan Terstruktur dari sakura.unpam.ac.id/api/file/... dengan mencoba ulang otomatis tanpa header Authorization bila mendapat HTTP 403.

## Versi 1.0.129
- Memperbaiki modal verifikasi Cloudflare yang macet saat membuka tautan berkas/API (seperti sakura.unpam.ac.id/api/file/...) dengan mendeteksi cookie cf_clearance agar otomatis menutup dan melanjutkan unduhan.

## Versi 1.0.128
- Memperbaiki error HTTP 403 saat mengunduh lampiran Penugasan Terstruktur dengan menggabungkan cookie WebView domain tujuan (seperti sakura.unpam.ac.id) dan memicu modal verifikasi Cloudflare in-app bila diminta.

## Versi 1.0.127
- Memperbaiki lampiran Penugasan Terstruktur yang terunduh tetapi tidak terbaca sebagai PDF: aplikasi kini memeriksa isi berkas, mengikuti respons JSON dari server, dan memberi ekstensi sesuai jenis berkas sebenarnya.
- Menampilkan cuplikan respons server pada pesan error bila isi lampiran tidak dikenal.

## Versi 1.0.126
- Memperbaiki unduhan lampiran di Penugasan Terstruktur dengan sesi Mentari (cookie dan User-Agent), sehingga berkas dari semua format dapat diunduh dan dibuka.
- Menampilkan pesan error yang jelas bila sesi kedaluwarsa atau terhalang Cloudflare, dan tidak lagi menyimpan berkas rusak.

## Versi 1.0.125
- Menghapus field instruksi yang dapat diedit pada Penugasan Terstruktur agar lebih ringkas.
- Memperbaiki tombol Unduh Lampiran Soal di Penugasan Terstruktur agar mendukung semua jenis file (PDF, DOCX, PPTX, XLSX, ZIP, dll.) secara in-app.

## Versi 1.0.124
- Menyelaraskan UI Detail Mata Kuliah dan Penugasan Terstruktur dengan gaya kartu pastel borderless ala Jadwal serta struktur Web Mentari (Assignment, Submission Status, Add Submission).
- Memperbaiki unduhan lampiran soal PDF di Penugasan Terstruktur dengan token autentikasi Mentari.
- Memastikan pop-up verifikasi Cloudflare selalu muncul saat Mentari meminta verifikasi di proses sinkronisasi mana pun.

## Versi 1.0.123
- Menyelaraskan UI Rekapitulasi Kuis dengan gaya kartu pastel borderless di halaman Jadwal.
- Memperbaiki unduhan materi ISBN dan PPTX di Mentari dengan autentikasi token, deteksi ekstensi otomatis, dan notifikasi error yang jelas.

## Versi 1.0.122
- Menyeragamkan desain kartu mata kuliah di Home dengan kartu Jadwal (header strip pastel, judul tebal, kode monospace, pembatas, dan footer chip aktivitas).

## Versi 1.0.121

- **Pull-to-Refresh Animasi Lottie**: Seluruh pull-to-refresh di semua halaman kini menampilkan animasi Lottie berukuran besar (`88dp`) tanpa teks, dan tetap tampil sampai proses refresh selesai.
- **Penyerasian UI Jadwal Kuliah**: Menyerasikan filter hari dengan gaya pill tanpa border, merapikan subjudul, serta menghapus tombol `Hubungkan ulang akun` dari AppBar Jadwal Kuliah.

## Versi 1.0.120

- **Akses Pertemuan dari Tab Jadwal**: Kartu mata kuliah di tab `Jadwal` kini dapat diketuk untuk langsung membuka halaman daftar pertemuan Mentari LMS.
- **Pop-up Informasi Pengembangan**: Menghapus kewajiban mengetik frasa verifikasi pada dialog informasi pengembangan saat aplikasi dibuka, cukup tekan tombol `Lanjutkan`.

## Versi 1.0.119

- **Gaya Bahasa Forum Diskusi AI**: Mengubah pembuka balasan Forum Diskusi menjadi `"Berdasarkan pengetahuan saya,"` agar lebih alami dan tidak kaku.

## Versi 1.0.118

- **Navigasi 4 Tab Utama**: Tab Jadwal dan E-Learning kini digabung menjadi satu tab `Jadwal` dengan tampilan UI Jadwal yang lebih ringkas.
- **Kuesioner & Pertemuan Mentari**: Menghapus tombol `Isi Otomatis (AI)` pada kuesioner serta tombol `Auto-Selesaikan Pertemuan Ini dengan AI` pada detail pertemuan, dan menyempurnakan tampilan kuesioner dengan gaya pastel tanpa border.
- **Pop-up Informasi Pengembangan**: Menambahkan dialog informasi pengembangan pada saat aplikasi dibuka dengan verifikasi ketik `"DIMAS GANTENG 123"` sebelum melanjutkan.

## Versi 1.0.117

- **Format Paragraf Balasan AI di Forum Diskusi**:
  - Balasan AI di Forum Diskusi kini dipisahkan menjadi 2–3 paragraf pendek yang rapi dengan jeda baris kosong agar tidak menumpuk menjadi satu blok teks panjang.
- **Test Regresi UI**:
  - Menambahkan test regresi untuk label prodi KTM dan palet warna pastel (`196/196` test lulus).

## Versi 1.0.116

- **Popup Otomatis Verifikasi Cloudflare Mentari**:
  - Ketika Mentari membutuhkan verifikasi Cloudflare, aplikasi kini langsung menampilkan popup modal di layar (`Verifikasi Cloudflare`) sebelum melanjutkan penggunaan.
- **Perbaikan Label Prodi di KTM**:
  - Menghapus duplikasi `S1 S-1` pada kartu KTM sehingga tampil bersih (`SISTEM INFORMASI S1`).

## Versi 1.0.115

- **Penyelarasan E-Learning**:
  - Kartu semester di **E-Learning** kini disamakan desainnya dengan kartu semester di **Jadwal Kuliah**.
- **Sinkronisasi Catatan Rilis OTA**:
  - Catatan rilis `RELEASE_NOTES.md` diperbarui sebelum tag rilis agar langsung tampil sesuai versi di dialog update OTA.

## Versi 1.0.114

- **Jadwal Kuliah Daring & Luring**:
  - Mengganti filter `Periode` menjadi **`Semua | Daring | Luring`** dan menghapus badge `Periode`.
  - Kelas **Daring** kini tampil bersih dengan label `Online (Daring)` tanpa hari atau jam.
- **Perbaikan Teks Kartu Ringkasan**:
  - Memperbaiki warna teks kartu ringkasan atas di **Rangkuman Nilai** dan **Jadwal Kuliah** agar terbaca jelas.
- **Redesign Presensi Kuliah**:
  - Tata letak **Presensi Kuliah** disamakan dengan **Jadwal**: 3 baris bersih tanpa pill putih atau progress bar tebal.
- **Penyederhanaan Home & Profil**:
  - Menghapus banner Mentari di **Home** dan menu `Ganti Password` di **Profil**.

## Versi 1.0.113

- **Pretest & Posttest**: Menghapus tombol `Sebelumnya`/`Berikutnya` dan menggantinya dengan satu tombol penuh **`Kirim Jawaban`**.
- **Penyatuan Tab Jadwal & Kartu Nilai di Home**: Tab Jadwal utama memakai `LectureScheduleScreen`, dan kartu **Rangkuman Nilai** ditambahkan di Home.
- **Penghapusan Menu Duplikat**: Menghapus `Layanan Akademik Inti`, `Presensi Kuliah`, `AI Parafraase`, `Biodata & KTM` duplikat, serta memindahkan **Biometric Vault** ke **Profil**.

## Versi 1.0.107 – 1.0.112

- **Penyelarasan UI & Tata Letak Menyeluruh**: Menghapus kartu ber-border kaku (`LiquidGlassSurface`), banner biru kartun di Profil, serta menyamakan desain kartu E-Learning, Detail Mata Kuliah, dan Pretest/Posttest (semua soal tampil berurutan) agar serasi dengan gaya **Jadwal**.

## Versi 1.0.106

- **Penyelarasan UI Pastel pada Kuis Pretest & Posttest**:
  - Tampilan panel navigasi soal pada layar **Pretest & Posttest** (`mentari_native_quiz_screen`) kini menggunakan palet warna pastel lembut yang serasi dengan seluruh menu aplikasi.

## Versi 1.0.105

- **Penyeragaman Desain Kartu Pastel di Seluruh Aplikasi**:
  - **Home, Presensi, E-Learning, & Profile**: Kartu mata kuliah, akordion presensi, ruang kelas Mentari, serta 3 kartu metrik profil (`IPK`, `SKS`, `Semester`) kini menggunakan palet warna pastel lembut (*soft rose*, *soft mint*, *soft sky*, *soft amber*) untuk *Light Mode* dan *Dark Mode*.
  - **Layanan Akademik Inti**: Kartu Jadwal Kuliah MyUnpam dan Kartu Nilai/KHS per mata kuliah tampil serasi dengan gaya pastel.
  - **Notifikasi, Detail Mata Kuliah, & Forum Diskusi**: Kartu notifikasi balasan forum, jadwal tugas aktif, daftar pertemuan (1–21), serta komentar diskusi kini memakai desain pastel yang nyaman dibaca.
  - **Fitur AI**: Banner dan hasil **Parafrase Akademik** serta daftar **Pengaturan Model AI** tampil seragam dengan tema pastel.

## Versi 1.0.104

- **Redesign Tampilan Kartu Jadwal Kuliah**:
  - Tampilan tab **Jadwal** kini menggunakan kartu timeline pastel (*soft rose*, *soft mint*, *soft sky*, *soft amber*) dengan baris hari & jam di atas kartu serta warna aksen dosen yang serasi untuk *Light Mode* dan *Dark Mode*.

## Versi 1.0.103

- **Penyesuaian Aturan Balasan Forum Mentari**:
  - Tombol **Tanggapi Pendapat** kini hanya tampil pada komentar utama dan otomatis disembunyikan pada balasan *nested* (komentar yang menanggapi komentar lain) sesuai aturan Mentari LMS.

## Versi 1.0.102

- **Upgrade AI Bawaan (The PAMs AI) & Balasan Forum Lebih Natural**:
  - AI bawaan tanpa API key kini merotasi beberapa endpoint gratis (`Pollinations` & `LLM7` dengan model `openai`, `gpt-4o-mini`, `deepseek-chat`) agar respons lebih cerdas dan stabil.
  - Balasan forum teman sekelas tidak lagi diawali kalimat template kaku, melainkan langsung masuk ke tanggapan yang natural dan kontekstual.

## Versi 1.0.101

- **Pemantau Forum & Tenggat di Latar Belakang (`Background Watcher`)**:
  - Memperbarui engine `workmanager` (`0.10.10`) agar kompatibel penuh dengan build rilis Android modern (APK split-per-ABI ~21–24 MB).
  - Aplikasi memindai balasan forum diskusi Mentari secara berkala (±15 menit saat ada koneksi internet) meskipun aplikasi ditutup, dan memunculkan notifikasi pop-up di layar HP.
  - Menambahkan toggle **Pantau Forum di Latar Belakang** di halaman Profil beserta catatan waktu pengecekan latar terakhir.

## Versi 1.0.100

- **Pemantau Forum & Tenggat di Latar Belakang (`Background Watcher`)**:
  - Aplikasi kini memindai balasan forum diskusi Mentari secara berkala (±15 menit saat ada koneksi internet) meskipun aplikasi sedang ditutup, dan langsung memunculkan notifikasi pop-up di layar HP.
  - Menambahkan toggle **Pantau Forum di Latar Belakang** di halaman Profil beserta catatan waktu pengecekan latar terakhir.

## Versi 1.0.99

- **Animasi Loading Lengkap di Seluruh Menu (Jadwal, Presensi, E-Learning, Profile)**:
  - **Jadwal**: Shimmer skeleton grup hari & kartu jadwal, pill sinkronisasi `Memperbarui jadwal kuliah...`, serta transisi masuk halus.
  - **Presensi**: Shimmer skeleton ringkasan kehadiran, daftar akordion MK, dan rincian pertemuan (`P01–P03`), ditambah badge live-sync di kartu ringkasan.
  - **E-Learning**: Shimmer skeleton ruang kelas & filter chip, pill status sinkronisasi kelas/forum, dan animasi masuk kartu kelas.
  - **Profile**: Shimmer identitas mahasiswa, metrik `IPK`/`SKS`/`Semester`, baris `Data Akademik`, serta kerangka grafik `IPK & IPS`.

## Versi 1.0.98

- **Animasi Loading Menu Home (Beranda)**:
  - Menambahkan efek kilau **Shimmer Skeleton** pada header profil, kartu ringkasan Mentari, dan daftar mata kuliah saat data sedang dimuat.
  - Menambahkan **Status Pill Lottie** kontekstual (`Memuat daftar mata kuliah Mentari...` / `Memeriksa forum diskusi yang sedang dibuka...`) serta indikator live-sync di kartu Mentari dan bar status forum.
  - Menambahkan transisi masuk halus (*fade & slide-up*) ketika kartu mata kuliah selesai dimuat.

## Versi 1.0.97

- **Perbaikan Notifikasi Pop-Up Melayang & Layar Kunci di HP**:
  - Kanal notifikasi diperbarui (forum, deadline, pembaruan, pengingat API key) dan kanal lama dihapus agar Android tidak lagi menahan pengaturan prioritas lama sehingga banner melayang (heads-up) bisa muncul.
  - Notifikasi kini tampil penuh di layar kunci (`visibility: public`) dengan prioritas maksimal.
  - Tombol **Tes Pop-Up** memakai ID notifikasi baru setiap kali ditekan sehingga banner tidak tertahan oleh notifikasi tes sebelumnya.
  - Menambahkan tombol **Atur Pop-Up** di Beranda yang membuka langsung pengaturan kanal/notifikasi Android (untuk mengaktifkan Notifikasi Mengambang & Layar Kunci di HP Xiaomi/OPPO/vivo/Realme/Samsung).
  - Ikon notifikasi dilindungi dari penyusutan resource pada build rilis.

## Versi 1.0.96

- **Notifikasi & Pengingat Pasang API Key AI**:
  - Menambahkan notifikasi pop-up Android (dengan jeda 24 jam) dan banner pengingat di Beranda ketika pengguna belum memasang API key AI, yang langsung mengarahkan ke halaman pengaturan API key saat diketuk.
- **Penyempurnaan Menu Profil & Tentang Pengembang**:
  - Dialog **Tentang Pengembang** kini menampilkan versi aplikasi dinamis, nama pengembang (`codewithtama`), email (`tamavons12@gmail.com`) dengan fitur salin cepat, dan tombol **Kirim Masukan**.
  - Menambahkan menu **Cek Pembaruan Aplikasi** di halaman Profil untuk memeriksa update OTA secara manual.

## Versi 1.0.95

- **Tutorial Login 3 Langkah di Halaman Login SSO**:
  - Menambahkan dialog panduan otomatis saat pengguna masuk ke halaman login (`SsoAuthModal`) yang menjelaskan alur wajib **1. Login Satu UNPAM → 2. Klik/Buka My UNPAM → 3. Klik/Buka Mentari** agar seluruh data akademik dan LMS dapat diambil dan sinkron penuh.
  - Dilengkapi opsi **"Jangan tampilkan otomatis lagi"**, tombol bantuan **`?`** di AppBar, serta banner panduan kontekstual di bawah indikator progres login.

## Versi 1.0.94

- **Baca Soal PDF Tugas Terstruktur & Modul Otomatis dengan AI**:
  - `MentariNativeAssignmentScreen` kini mendukung tombol **Baca Soal & Modul PDF Otomatis** serta ekstraksi otomatis saat **Buat Jawaban AI** memakai cache lokal TTL 7 hari.
  - Mendukung pengiriman dokumen PDF asli via `MentariService.fetchDocumentBytes` dan `AiService.extractPdfTextWithAi` / `generateStructuredAssignment` sehingga soal tugas terstruktur dan modul PDF dibaca akurat tanpa menyalin teks manual.
- **Perbaikan Notifikasi Pop-Up Android (Heads-Up)**:
  - Meminta izin notifikasi Android 13+ (`POST_NOTIFICATIONS`) secara otomatis saat masuk aplikasi dan sebelum mengirim notifikasi forum/deadline.
  - Memperbaiki aset ikon besar notifikasi (`drawable-nodpi/ic_notif_logo.png`), mencegah balasan forum ditandai sudah terkirim jika izin ditolak, dan menampilkan pesan yang jelas pada tombol **Tes Pop-Up** bila izin notifikasi belum aktif.
- **Catatan Pembaruan OTA Lebih Ringkas**:
  - Dialog pembaruan OTA dan GitHub Release kini hanya menampilkan catatan rilis untuk versi terbaru agar langsung fokus ke fitur baru.

## Versi 1.0.93

- **Directional Viewport-Seek Auto-Scroll untuk Thread Panjang**:
  - Memperbarui auto-scroll di `MentariNativeForumScreen` menggunakan pelacakan indeks ter-render (`_minBuiltPostIndex` & `_maxBuiltPostIndex`) dan pembacaan `maxScrollExtent` dinamis di setiap langkah agar tetap akurat menemukan card balasan target pada diskusi dengan puluhan komentar panjang, lengkap dengan tombol **Fokus ke Balasan**.

## Versi 1.0.92

- **Presisi Auto-Scroll & Badge Highlight Balasan Forum**:
  - Memperbarui `_scrollToHighlightedReply()` dengan pemindaian bertahap pada `SliverList.builder` agar auto-scroll tetap akurat meskipun komentar di atasnya panjang atau berisi gambar, serta menambahkan badge **"Balasan untuk Anda"** pada card balasan target.

## Versi 1.0.91

- **Sinkronisasi Card Balasan Forum di Beranda (`dismissed v2`)**:
  - Memindahkan key penyimpanan dismiss dari `thepams_dismissed_forum_replies_v1` ke `thepams_dismissed_forum_replies_v2` agar balasan yang sempat diklik pada versi sebelumnya kembali tampil di Beranda dan tersinkron penuh dengan daftar notifikasi balasan.

## Versi 1.0.90

- **Fallback WebView pada `loadForumThread` saat `/api/forum/reply` Terhalang Cloudflare**:
  - Memastikan `MentariService.loadForumThread` langsung fallback ke `webFetcher!.fetchForumThreadDirectly` ketika `/api/forum/reply/:topicId` terkena `403` / challenge Cloudflare (tidak mengembalikan `replies: []`), serta menjaga cache balasan agar tidak terhapus jika sebagian scan terhalang Cloudflare.
- **Tap Notifikasi & Card Balasan Langsung ke Balasannya**:
  - Mengetuk notifikasi pop-up Android, card balasan di Sheet Lonceng, atau card balasan di Beranda kini langsung membuka topik target di `MentariNativeForumScreen`, melakukan auto-scroll ke card balasan tersebut, dan menyorot card-nya.

## Versi 1.0.89

- **Card Balasan Forum di Home Selalu Tampil & Cache Lokal**:
  - Menambahkan cache lokal (`thepams_forum_replies_cache_v1`) serta pembaruan progresif per batch agar card balasan forum minggu ini langsung tampil 0ms saat aplikasi dibuka.
  - Card tidak lagi otomatis hilang saat diklik untuk membaca forum (hanya hilang jika tombol **X** ditekan), dan tetap memindai forum meskipun ada 1 mata kuliah terkena Cloudflare.
  - Menambahkan `MentariService.flattenForumReplyMaps` untuk meratakan balasan bersarang (`replies`, `children`, `child`, `balasan`).
- **Auto-Refresh Hanya saat Cold Start**:
  - Menghentikan refresh ulang otomatis saat layar HP terkunci/dibuka (`AppLifecycleState.paused -> resumed`), sehingga auto-refresh hanya berjalan saat aplikasi baru dibuka dari awal atau lewat **Pull-to-Refresh**.

## Versi 1.0.88

- **Filter Ketat Forum Aktif & Balasan Minggu Berjalan**:
  - `hasOpenForum` diselaraskan dengan pertemuan aktif (`getCourseStepStatus`) agar mata kuliah yang forumnya belum dibuka dosen tidak ikut muncul di Beranda.
  - Balasan forum difilter hanya untuk minggu berjalan (Senin 00:00 – Minggu 23:59), khusus balasan ke post/topik milik Anda, dengan tampilan hingga **10 card** di Beranda.
- **Logo Aplikasi pada Notifikasi Pop-Up Android**:
  - Menambahkan small icon monokrom `ic_stat_the_pams.xml` agar ikon status bar tidak kotak polos dan memasang `largeIcon` logo aplikasi berwarna.
- **Pull-to-Refresh Only**:
  - Menghapus seluruh tombol refresh manual di layar utama, AppBar, kartu, Sheet Lonceng, dan dialog riwayat rilis agar satu-satunya refresh manual adalah **Pull-to-Refresh**.

## Versi 1.0.86 – 1.0.87

- **Fallback WebView saat Scan Forum Terhalang Cloudflare (`v1.0.87`)**:
  - Memperbaiki `fetchRawForumTopics` agar langsung fallback ke `webFetcher` (sesi Chromium) saat `Dio` terkena challenge Cloudflare dan menambahkan tombol **Verifikasi Mentari** di Sheet Lonceng.
- **Scan Penuh 21 Pertemuan & Diagnostik Sheet Lonceng (`v1.0.86`)**:
  - Memperluas cakupan pemindaian forum ke seluruh 21 pertemuan/MK, membaca identitas NIM/nama dari biodata tersimpan, dan menampilkan ringkasan diagnostik scan (`MK • forum • topik • balasan`).

## Versi 1.0.82 – 1.0.85

- Pencocokan multi-identifier pemilik balasan forum (`NIM`, `userId`, `nama`) serta tombol **Tes Pop-Up** notifikasi di Sheet Lonceng.
- Pemindaian forum seluruh mata kuliah dengan feedback animasi Pull-to-Refresh (`ThePamsRefreshIndicator`) dan polling otomatis tiap 15 menit.

## Versi 1.0.74 – 1.0.81

- **The PAMs AI & Multi-Provider**:
  - Persistensi API key seluruh 31 provider AI (termasuk BazaarLink, Kimi, dan 22 provider `tokengratis.id`), diagnostik koneksi, indikator waktu respons AI (detik), output token `4096/6144`, blok kode gelap bergaya IDE, penyederhanaan UI AI & Parafrase, serta pill **Ubah AI** langsung di kuis dan forum.
- **OTA & Notifikasi Pop-Up**:
  - Perbaikan loop update OTA & download progress APK serta peluncuran notifikasi pop-up balasan forum.

## Versi 1.0.71 – 1.0.73

- Perbaikan grafik IPK & IPS dengan fallback riwayat akademik, menyembunyikan mata kuliah tanpa forum terbuka di Home, serta sinkronisasi tugas & prefetch Mentari.

## Versi 1.0.70

- **Jadwal Tugas Aktif (Hanya Jika Forum Diskusi Sudah Dibuka)**:
  - Mengubah seluruh istilah *"Tanggungan"* menjadi **Jadwal Tugas Aktif**, dan hanya menghitung pertemuan yang **Forum Diskusinya sudah dibuka dosen** (`hasOpenedTopic`). Jika forum belum dibuka, maka dianggap belum ada tugas.
  - Menambahkan filter cepat **Semua** vs **Jadwal Tugas Aktif** di tab E-Learning (`MentariHomeScreen`).
- **Notifikasi Balasan Forum Diskusi**:
  - Mengaktifkan notifikasi lokal Android saat ada balasan baru terhadap jawaban/topik Anda di forum diskusi (anti-duplikat per ID balasan).
  - Menampilkan daftar **Balasan Forum Diskusi** di sheet notifikasi Beranda dengan 1-tap langsung membuka `MentariNativeForumScreen`.
- **Optimasi Startup, RAM, & Dependency**:
  - Memindahkan inisialisasi notifikasi ke mode non-blocking setelah `runApp()` untuk mempercepat *cold-start*.
  - Menambahkan `cacheWidth` pada gambar lampiran & galeri forum untuk menghemat RAM, serta menghapus package mati `liquid_glass_widgets`.

## Versi 1.0.69

- **Perbaikan Bug Tanda `$1` pada Balasan AI**:
  - Mengganti `.replaceAll(..., r'$1')` menjadi `.replaceAllMapped(...)` di `AiService.cleanPlainForumText` dan `MentariWebFetcher.plainTextToHtmlParagraphs` sehingga teks berformat tebal/miring dari AI tampil utuh tanpa berubah menjadi `$1`.
- **Optimasi Performa & Kualitas Aplikasi**:
  - **Lazy Rendering Forum Diskusi**: Mengubah `MentariNativeForumScreen` ke `CustomScrollView` + `SliverList.builder` agar balasan banyak tetap mulus.
  - **Optimasi Beranda**: Menghilangkan `shrinkWrap: true`, menambahkan *content-shaped skeleton* saat memuat, *haptic feedback* di aksi utama, serta indikator **Terakhir Disinkronkan**.
  - **Perbaikan Routing Multi-AI & Anti-AI-Slop Polish**: Memperbaiki fallback model `Claude`, prioritas key di `getActiveAiModelId()`, dan membersihkan 23 aset logo tidak terpakai (~660 KB).

## Versi 1.0.68

- **Tombol Scroll ke Paling Bawah di Forum Diskusi Mentari**:
  - Menambahkan tombol floating **Ke paling bawah** pada `MentariNativeForumScreen` agar pengguna bisa langsung melompat ke akhir daftar balasan forum tanpa scroll manual.
  - Otomatis muncul saat daftar masih bisa digulir ke bawah dan tersembunyi saat sudah di posisi paling bawah, tanpa mengubah fitur forum yang sudah ada.

## Versi 1.0.67

- **Beranda Bersih Tanpa Menu Duplikat & Tanpa Scroll Horizontal**:
  - Menghapus `_QuickMenuGrid` yang menduplikasi Bottom Navigation Bar (`Mentari`, `Presensi`, `Menu Lainnya`) dan menggantinya dengan akses cepat compact **AI Assistant** & **AI Parafrase**.
  - Menata ulang seluruh daftar mata kuliah Mentari menjadi kartu vertikal dengan status chip `Pretest`, `Forum`, `Posttest`, dan `Kuesioner`.
- **Pembersihan Repository**:
  - Menghapus 11 file legacy WebView/widget yang sudah tidak terpakai serta merapikan folder kosong di `lib/`.

## Versi 1.0.66

- **Fokus Total pada Mentari LMS, Fitur AI, & Layanan Inti My UNPAM**:
  - Merampingkan aplikasi dengan menghapus modul sekunder (`Code Playground`, `Spotlight Search`, cuaca BMKG, info kampus, keuangan, skripsi/TA, dokumen akademik, sertifikat seminar, izin ketidakhadiran, kartu ujian, proyek mata kuliah, serta `KRS` & `KHS`).
  - Mempertahankan **seluruh fitur AI** (`AI Assistant`, `AI Parafrase Akademik`, `AI Quiz Solver`, `AI Forum Draft`, `AI Assignment Helper`, dan `AI Questionnaire Solver`) serta layanan inti My UNPAM (`Jadwal Kuliah`, `Presensi`, `Rangkuman Nilai`, `Profil Mahasiswa`, `Biometric Vault`).
- **Desain Ulang UI Beranda (100% Vertikal Tanpa Scroll Horizontal)**:
  - Menghapus carousel kartu horizontal dan menggantinya dengan kartu ringkasan Mentari (`_MentariOverviewBanner`), 4 menu cepat sebaris (`Mentari`, `Presensi`, `AI Assistant`, `Menu Lainnya`), pencarian real-time, serta daftar kartu mata kuliah vertikal lengkap dengan status chip `Pretest`, `Forum`, `Posttest`, dan `Kuesioner`.
- **Perbaikan Sinkronisasi My UNPAM & Fitur Profil**:
  - Memperbaiki sinkronisasi sesi & token My UNPAM (`MyUnpamSession` & `MyUnpamRefresher`).
  - Menambahkan fitur **Hapus Cache Aplikasi** dan **Logout Akun** langsung di halaman `Profil Mahasiswa`.

## Versi 1.0.65

- **Code Playground Ultra (Mobile IDE Pro 15 Bahasa)**:
  - Menambahkan IDE mobile 15 bahasa terverifikasi Judge0 CE, HTML/CSS/JS Offline Live Preview, SQL Table Grid, 4 tema editor (`GitHub Dark`, `Dracula`, `One Dark`, `Monokai`), Undo/Redo, Find & Replace, Auto-Format, Import/Export file asli, Zen Fullscreen Mode, Run History, Carbon PNG Preview (zoom/scroll), dan **AI Code Suite** (Fix Error, Explain, Optimize, Translate, Custom Prompt).
- **Integrasi Penuh API HAR My UNPAM & Mentari LMS (100% Paritas)**:
  - **Fix Kritis Submit Tugas Mentari**: Memperbaiki endpoint pengumpulan tugas ke `POST /api/assigment` (format HTML `<p>...</p>` + upload file via `POST /api/file` & auto-upload `.docx`).
  - **Profil & Akademik Lengkap**: Menambahkan Progres Masa Studi, Status Berkas PMB, Status Telegram, Semester Aktif Presensi, Eksplorasi Tugas Akhir (Jalur TA, Direktori Pembimbing, Rekomendasi Topik), Riwayat Akademik per Semester (`IPK`/`IPS`/SKS/Cuti), serta Aplikasi Portal Terotorisasi (`LB`, `LSP`, `SISPEMA`, `SISKERMA`).
  - **Perbaikan Foto Profil Mahasiswa**: Menambahkan fetch bytes melalui sesi WebView dengan deteksi & fallback verifikasi Cloudflare Turnstile serta cache lokal instan.
  - **Cache Offline Instan (0ms Startup Load)**: Keempat endpoint akademik baru kini di-cache secara lokal dan langsung tampil saat halaman dibuka.
- **Kualitas Kode, Desain, & Keandalan**:
  - Menghilangkan 119 empty Dart `catch` block di 25 file menggunakan `AppLogger.warn` terpusat.
  - Refactor modular layar terbesar (`CodePlaygroundScreen` dan `MentariNativeForumScreen`) menjadi `part` file terstruktur.
  - **Verifikasi**: `flutter analyze` **0 issues**, **160/160 unit & widget tests lulus**, build APK rilis split-per-ABI + obfuscated.

## Versi 1.0.64

- **Transformasi Arsitektur 100% Native Flutter & WebView Khusus Cloudflare Turnstile**:
  - **Tahap 1 — Cloudflare-Only Gatekeeper (`CloudflareClearanceModal`) & Native Login/OTP**:
    - Menghadirkan `CloudflareClearanceModal` yang **hanya** membuka jendela verifikasi ketika server kampus meminta centang anti-bot Cloudflare (`HTTP 403 / cf-mitigated: challenge`) dan otomatis menutup dirinya dalam `<300ms` setelah `cf_clearance` diperoleh.
    - Mengubah `MentariAuthModal` dan `SsoAuthModal` menjadi form **100% Native Flutter** (NIM, Password, Auto-Fill Biometric Vault, serta input 6 digit OTP Telegram Satu UNPAM).
  - **Tahap 2 — Shell Navigasi Utama 100% Native (`MainNavigationScreen`)**:
    - Menggantikan `PortalWebViewScreen` monolitik (2.960 baris) dengan `MainNavigationScreen` yang merender 4 tab native terisolasi `RepaintBoundary`: **Mentari LMS**, **MyUnpam SIAKAD** (12 layanan native OpenAPI), **Jadwal & Deadline**, serta **The PAMs AI**.
  - **Tahap 3 — Mentari LMS Native Hub, 21 Pertemuan & Peserta Kelas**:
    - Merender daftar mata kuliah (`/api/user-course`), accordion 21 pertemuan, dan tab **Peserta Kelas** (`peserta` dari `/api/user-course/{kode_course}`) menggunakan `CustomScrollView` + `SliverList.builder` (120 FPS).
  - **Tahap 4 — Layar Interaktif 100% Native (Kuis, Forum Diskusi, Tugas Terstruktur)**:
    - `MentariNativeQuizScreen`: Pengerjaan Pretest & Posttest 100% Native lengkap dengan timer hitung mundur, navigasi nomor soal, tombol **AI Quiz Solver** terintegrasi, dan pembahasan soal.
    - `MentariNativeForumScreen`: Diskusi forum 100% Native dengan topik dosen, daftar balasan mahasiswa, tombol **Buat Draf AI**, dan pengiriman tanggapan langsung.
    - `MentariNativeAssignmentScreen`: Pengumpulan tugas terstruktur & lampiran materi secara native.
  - **Tahap 5 — Pengujian & Kualitas**: 73/73 unit & widget test lulus, 0 issues pada `flutter analyze`.

## Versi 1.0.63

- **Optimasi Performa Menyeluruh & Eliminasi Lag (Zero-Lag Engine)**:
  - **Eliminasi Scroll Jank pada WebView**: Menghapus pemanggilan setState berulang pada setOnScrollPositionChange dan channel scroll JavaScript yang sebelumnya memicu rebuild seluruh widget tree layar saat scrolling. Navigasi web dan swipe kini berjalan mulus pada 60-120 FPS.
  - **Peningkatan Fling & Sentuhan Layar**: Menghapus CSS scroll-behavior: smooth yang berkonflik dengan kurva deselerasi sentuhan native Android WebView. Menghilangkan query JavaScript asynchronous pada event pointer down awal.
  - **Isolasi Granular State Deteksi Konteks**: Mengalihkan deteksi AI halaman (kuis, kuesioner, forum) ke ValueNotifier<WebPageDetectedContext> terisolasi. Pembaruan deteksi kini hanya merebuild pill aksi mengambang dan panel split tanpa merebuild WebView maupun Scaffold.
  - **Virtualisasi List Akademik & Jadwal**: Mengubah tampilan daftar Transkrip Nilai, KHS, KRS, Presensi, dan Deadline dari eager list (...map()) menjadi lazy-loaded CustomScrollView + SliverList.builder sehingga puluhan mata kuliah dan tugas dirender secara instan sesuai viewport.
  - **Pencegahan Overhead Timer & Background Throttling**: Mengintegrasikan debounce dan pembatalan otomatis timer latar belakang (_whiteScreenTimer, _pageFinishDelayedTimer), serta membatasi ekstraksi jadwal hanya pada halaman relevan agar tidak membebani memori dan jaringan.
  - **Pengujian & Kualitas**: 65/65 unit & widget test lulus, 0 issues pada static analysis (lutter analyze bersih).

## Versi 1.0.62

- **Rollback Basis Mesin & Arsitektur Stabil Versi 1.0.54**:
  - **Pemulihan Arsitektur Terbukti Stabil (v1.0.54 Engine)**: Mengembalikan seluruh basis kode aplikasi ke fondasi stabil versi 1.0.54 (PortalWebViewScreen dengan integrasi in-app SSO, dual-sync, dan AI assistant terpadu).
  - **Akses Langsung LMS Mentari & MyUnpam**: Mahasiswa dapat kembali mengakses seluruh fitur perkuliahan Mentari LMS (Pretest, Forum Diskusi, Tugas, dan Posttest) secara langsung dan interaktif tanpa kendala navigasi SPA atau pembatasan REST API sepihak.
  - **Dukungan Update Mulus Tanpa Kendala Downgrade**: Dirilis dengan kode versi 1.0.62+62 sehingga pengguna yang telah memasang versi sebelumnya dapat langsung memperbarui aplikasi melalui OTA Updater atau instalasi APK baru tanpa perlu melakukan uninstall aplikasi secara manual.
  - **Pengujian & Kualitas**: Seluruh uji otomatis lolos, 0 issues pada static analysis (`flutter analyze` bersih).

## Versi 1.0.54

- **In-App Single Sign-On (SSO) & Internal Portal Navigation Fix**:
  - **Pencegahan Redirect Eksternal saat Login My UNPAM**: Memperbaiki logika intercept navigasi WebView (`onNavigationRequest`) yang sebelumnya melempar pengguna ke peramban eksternal (Chrome/browser bawaan HP) saat dialihkan ke gerbang SSO Satu UNPAM (`satu.unpam.ac.id`).
  - **Whitelisting Domain Komprehensif (`isAllowedInAppNavigation`)**: Mengizinkan seluruh domain dan subdomain resmi kampus UNPAM (`*.unpam.ac.id`, termasuk `satu.unpam.ac.id`, `my.unpam.ac.id`, `mentari.unpam.ac.id`, `sso.unpam.ac.id`, `auth.unpam.ac.id`), serta penyedia SSO dan verifikasi bot yang sah (`challenges.cloudflare.com`, `accounts.google.com`) untuk tetap bernavigasi secara aman di dalam WebView in-app The PAMs.
  - **Sinkronisasi Deteksi Form & Auto-Login**: Menambahkan pengenalan `satu.unpam.ac.id` ke dalam skrip deteksi form login dan biometrik credential injection.
  - **Pengujian & Kualitas**: 65/65 unit & widget tests lulus, 0 analyzer issues.

## Versi 1.0.53

- **Perbaikan Format Data Penugasan Proyek & Pengajuan Izin**:
  - **URL Query Builder Fix**: Memperbaiki konstruksi query URI pada `MyUnpamWebFetcher` dan `AcademicPortalService` sehingga parameter paginasi `?page=X` tidak lagi ter-escape menjadi `%3F` di hidden browser fetcher yang sebelumnya memicu respon halaman HTML SPA (berujung pada error "Format data dari server tidak valid").
  - **Toleransi Payload JSON Fleksibel**: Model `CourseProjectResponse` dan `AbsencePermitResponse` kini mendukung payload bertingkat (`{ data: [...] }`), array langsung (`[...]`), format null, maupun fallback string/number tanpa risiko exception parsing.
  - **Pencegahan Error HTML/Redirect**: Deteksi respon HTML otomatis pada level session untuk menyegarkan sesi secara transparan jika dialihkan ke halaman login/WAF.
  - **Pengujian & Kualitas**: 64/64 unit & widget tests lulus, 0 analyzer issues.

## Versi 1.0.52

- **Integrasi Layanan Native Lengkap Berdasarkan OpenAPI My UNPAM**:
  - **Kartu Rencana Studi (KRS)**: Layanan rencana studi semester aktif (`/api/krs`) menampilkan total SKS dikontrak, total SKS lulus, kelas, kurikulum, dan nama dosen pengampu.
  - **Kartu Hasil Studi (KHS)**: Layanan nilai semester (`/api/khs`) lengkap dengan IPS, SKS, huruf mutu, serta rincian komponen nilai (Absen, Tugas, Quiz, UTS, UAS, dan Partisipatif).
  - **Dokumen Akademik**: Berkas panduan, SK, dan formulir kampus (`/api/dokumen`, `/api/dokumen/kategori`) dengan filter kategori, pencarian, dan tombol aksi buka/unduh.
  - **Tugas Akhir & Bimbingan Skripsi**: Monitoring status proposal/skripsi (`/api/tugas-akhir/*`), dosen pembimbing 1 & 2, serta riwayat timeline konsultasi bimbingan.
  - **Penugasan Proyek & MBKM**: Layanan tugas besar proyek kuliah (`/api/penugasan-proyek`) dengan pelacakan status validasi dosen, nilai, dan lampiran soal.
  - **Pengajuan Izin (Absen Jalan)**: Riwayat izin kuliah & dispensasi (`/api/absen-jalan/pengajuan-izin`) dengan pelacakan status persetujuan.
  - **Dukungan Mode Tatap Muka & Online**: Filter chip interaktif dan visual badge pada seluruh tampilan jadwal kuliah.
  - **Penyelarasan AI Tools di Akademik**: Standardisasi floating pill stadium PAMs AI resmi di seluruh sub-layar native Akademik.
  - **Kualitas & Pengujian**: 63/63 unit dan widget tests lulus, 0 analyzer issues.

## Versi 1.0.51

- **Sinkronisasi Native Terpadu untuk Jadwal & Deadline Tracker**:
  - **Phase 1: Sinkronisasi Native Jadwal Kuliah (My UNPAM)**:
    - `ScheduleProvider` kini terhubung langsung dengan `AcademicPortalService` (`/api/jadwal-kuliah`) melalui REST API My UNPAM di latar belakang.
    - Hidrasi instan dari cache portal saat pembukaan layar dan auto-fetch jika data jadwal belum ada di memori.
    - Dukungan pull-to-refresh langsung pada tab 'Hari Ini' dan 'Mingguan', serta tombol sinkronisasi pada kondisi data kosong.
  - **Phase 2: Sinkronisasi Native Deadline & Kuis (Mentari Moodle LMS)**:
    - Mengintegrasikan Moodle Web Service AJAX resmi (`/lib/ajax/service.php` dengan metode `core_calendar_get_action_events_by_timesort`).
    - Otomatis mengekstrak token CSRF Moodle `sesskey` saat sesi Mentari aktif, menarik seluruh kalender deadline dan tugas aktif seluruh mata kuliah dalam 1 kali panggilan background tanpa perlu membuka halaman kursus satu per satu.
    - Dukungan pull-to-refresh pada tab 'Deadline' dan sinkronisasi manual langsung dari tombol sinkronisasi AppBar.
  - **Pengujian & Kualitas**: 57/57 unit & widget tests lulus, 0 analyzer issues.

## Versi 1.0.50

- **Navigasi Deadline In-App Terpadu & Keselarasan AI Tools Akademik**:
  - **In-App Deadline Navigation dari Hub Akademik**: Mengetuk tugas/deadline dari sub-menu Jadwal & Deadline di Hub Akademik kini langsung kembali ke dalam tab Mentari LMS aplikasi The PAMs secara mulus tanpa pernah melempar pengguna ke peramban eksternal.
  - **Penyelarasan Penuh The PAMs AI Tools di Layar Akademik**:
    - Seluruh layar native Akademik (Hub, Biodata, Keuangan, Nilai, Presensi, Sertifikat) kini dilengkapi tombol ikon AI emas (`Icons.auto_awesome`) di AppBar, persis seperti di Mentari dan MyUnpam.
    - Menu AI Tools pada floating pill maupun AppBar membuka lembar menu resmi `AiToolsMenuSheet` lengkap (AI Forum Diskusi, AI Quiz Solver, AI Pengisi Kuesioner, Tanya AI Halaman Ini, AI Parafrase Akademik, Biometric Vault).
  - **Pengujian Otomatis**: 56/56 unit & widget tests lulus, 0 analyzer issues.

## Versi 1.0.49

- **Hub Akademik Native My UNPAM & 5 Sub-Layar Terpadu**:
  - **Navigasi Bawah Baru**: Urutan tab disempurnakan menjadi Mentari · MyUnpam · Akademik · The PAMs AI.
  - **Hub Akademik 6-in-1**: Dasbor native menghubungkan Biodata Diri, Tagihan & Pembayaran Keuangan, Nilai & KHS/Transkrip, Presensi Kehadiran, Sertifikat Kegiatan, serta Jadwal & Deadline Tracker.
  - **Cloudflare Turnstile Bypass & Background WebView**: Fetching data REST API My UNPAM di-host di hidden InAppWebView untuk bypass Cloudflare WAF 403 secara transparan.
  - **Arsitektur Modular Feature-First**: Diisolasi di `lib/features/academic/` dengan cache offline SharedPreferences dan full unit tests (56/56 passing tests, 0 analyzer issues).

## Versi 1.0.48

- **Navigasi Deadline In-App Terintegrasi (Buka Langsung di Mentari LMS Tanpa Browser Eksternal)**:
  - **In-App Navigation Seamless**: Mengarahkan klik pada tile daftar deadline di tab Jadwal & Deadline langsung ke WebView Mentari LMS di tab utama aplikasi The PAMs. Pengguna tidak lagi dilempar keluar aplikasi ke Chrome atau peramban eksternal.
  - **Dukungan Push Notifikasi Deadline Terpadu**: Mengetuk notifikasi pengingat deadline (H-1 / hari H) otomatis membuka aplikasi, berpindah ke tab Mentari LMS, dan memuat URL spesifik tugas/kuis mata kuliah secara mulus.
  - **Transisi Halus**: Dialog Jadwal otomatis ditutup dengan animasi pop sebelum WebView mengarahkan ke halaman target perkuliahan dengan delay transisi yang aman.
  - **Pengujian Otomatis**: 32/32 unit & widget tests lulus (termasuk verifikasi in-app navigation callback), 0 analyzer issues.

## Versi 1.0.47

- **Optimasi Ekstrem Performa Mentari Sync (Zero-Framedrop & 60–120 FPS)**:
  - **Eliminasi Total DOM Reflow di WebView**: Menggantikan `tempDiv.innerHTML` dan `tempDiv.innerText` dengan parser string murni (`stripHtmlTags`) berkinerja tinggi. Pemrosesan HTML kursus kini berlangsung dalam hitungan milidetik di memori tanpa memicu layout, reflow, atau pembebanan GPU pada Chromium WebView.
  - **Debounce & Diff-Guard Penjadwalan Alarm**: Menambahkan validasi `_areDeadlinesEqual` pada `ScheduleProvider` untuk mencegah penulisan disk dan penjadwalan ulang jika data tidak berubah. Penjadwalan alarm `AlarmManager` native didebounce 2.000 ms, mengeliminasi banjir ratusan panggilan platform channel IPC yang sebelumnya membekukan thread utama Flutter.
  - **Throttling Evaluasi JavaScript & MutationObserver**: Menghapus eksekusi bertingkat (triplicate calls) pada `_tryExtractDeadlines` menjadi 1 kali evaluasi tertunda (700 ms). Debounce `MutationObserver` dinaikkan menjadi 2.500 ms dengan hash caching payload agar tidak mengirim data duplikat.
  - **Pengujian Otomatis**: 31/31 unit & widget tests lulus, 0 analyzer issues.

## Versi 1.0.46

- **Optimasi Notifikasi Sinkronisasi Deadline (Anti-Spam & Single-Alert)**:
  - **Pembatasan Notifikasi Tunggal (Cukup 1 Kali)**: Notifikasi SnackBar `✓ X deadline/tugas berhasil diperbarui!` kini dibatasi maksimal 1 kali per sesi perkuliahan Mentari, mencegah notifikasi berulang-ulang yang mengganggu pengguna saat berpindah halaman atau saat scanner DOM berjalan.
  - **Debounce Agregasi Multi-Course**: Saat aplikasi memindai banyak mata kuliah di background secara simultan, SnackBar otomatis didebounce (1.200 ms) dan seluruh tugas diagregasi ke dalam 1 pesan ringkasan gabungan di akhir proses.
  - **Pencegahan Penumpukan Antrean SnackBar**: Menambahkan `hideCurrentSnackBar()` sebelum menampilkan notifikasi agar tidak ada penumpukan popup berturut-turut di layar.
  - **JavaScript Batch Accumulator**: Skrip background fetch pada dashboard Mentari kini mengakumulasikan seluruh mata kuliah terlebih dahulu sebelum mengirimkan satu payload terpadu ke aplikasi.
  - **Pengujian Otomatis**: 31/31 unit & widget tests lulus, 0 analyzer issues.

## Versi 1.0.45

- **Ekstraksi Sempurna Accordion Pertemuan Mentari LMS & Proactive Multi-Course Sync**:
  - **Dukungan Struktur Asli Accordion Pertemuan Mentari**: Mengatasi perbedaan arsitektur Mentari LMS (non-standard Moodle layout) dengan parser khusus yang memindai slot aktivitas wajib mahasiswa di setiap pertemuan (`Pertemuan 1` s.d. `Pertemuan 21`):
    - `Pretest`: Terdeteksi otomatis sebagai Kuis ketika berstatus aktif (`QUIZ`).
    - `Posttest`: Terdeteksi otomatis sebagai Kuis ketika berstatus aktif (`QUIZ`).
    - `Penugasan Terstruktur`: Terdeteksi otomatis sebagai Tugas saat dosen mengunggah instruksi/soal (mengabaikan slot berstatus `No content`).
    - `Forum Diskusi`: Terdeteksi otomatis sebagai Tugas diskusi saat topik tersedia (mengabaikan status belum tersedia / `No content`).
  - **Proactive Background Sync dari Dashboard Mentari (`https://mentari.unpam.ac.id/`)**:
    - Saat mahasiswa membuka dashboard Mentari, aplikasi secara otomatis memindai seluruh kartu mata kuliah yang diambil (`a[href*="/u-courses/"]`) dan melakukan background fetch terotentikasi untuk mengekstrak tugas dan kuis dari semua mata kuliah tanpa harus membuka satu per satu.
  - **Kalkulasi Cerdas Jatuh Tempo Mingguan (Smart Due Date Engine)**:
    - Membaca hari jadwal kuliah dari header kursus (contoh: `(Sabtu)` dari `[3] JARINGAN KOMPUTER # 04SIFE001 (Sabtu) [E-1]`) dan menghitung tenggat waktu pengumpulan ke akhir pekan (Minggu 23:59 WIB) atau jadwal kuliah terdekat agar seluruh kuis dan tugas langsung muncul rapi di sub-tab "Mendatang" dengan alarm pengingat aktif.
  - **Pembersihan Nama Mata Kuliah Otomatis**:
    - Menghilangkan noise kode kelas dan bracket (seperti `[3] JARINGAN KOMPUTER # 04SIFE001 (Sabtu) [E-1]` menjadi `JARINGAN KOMPUTER`) untuk tampilan antarmuka dan notifikasi yang bersih dan elegan.
  - **Pengujian Otomatis**: 31/31 unit & widget tests lulus, 0 analyzer issues.

## Versi 1.0.44

- **Penyempurnaan Total Ekstraksi Tugas & Deadline Mentari LMS**:
  - **Perbaikan Root Cause Parser Tanggal Tanpa Tahun & Relatif**: Mengatasi kegagalan scraper akibat format tanggal standar Moodle/Mentari yang tidak mencantumkan tahun (30 Oktober, 23:59, Jumat, 30 Okt, 23:59, Besok, 23:59, Hari ini, 23:59). Semua format tanggal lokal kini 100% terbaca.
  - **Integrasi Soft-Navigation onUrlChange**: Memastikan _tryExtractDeadlines dipanggil otomatis saat navigasi SPA client-side ke halaman mata kuliah (/u-courses/*), dilengkapi retry progresif (0ms, 800ms, 2000ms) untuk menangkap komponen Vue/Next yang di-render secara asinkron.
  - **Dukungan Halaman Rincian Tugas (/mod/assign/view.php)**: Menambahkan parser khusus untuk tabel status pengajuan tugas (submissionstatustable) dengan kolom Batas Waktu, Status Pengumpulan, dan Waktu Tersisa.
  - **Resolusi Cerdas Nama Mata Kuliah**: Menghubungkan kode mata kuliah dari URL Mentari (contoh: 22SIF0242) dengan jadwal resmi MyUnpam, sehingga nama mata kuliah tampil lengkap dan rapi (bukan sekadar kode atau teks generic).
  - **Fallback Tugas Aktif**: Setiap aktivitas tugas, kuis, atau ujian aktif yang tidak mencantumkan tanggal di kartu tetap masuk ke daftar pemantauan deadline agar tidak ada tugas yang terlewat.
  - **Pengujian Otomatis**: 30/30 unit & widget tests lulus, 0 analyzer issues.

## Versi 1.0.43


- **Penyempurnaan Sistem Notifikasi Reminder Deadline Akademik**:
  - **Penjadwalan Alarm Mandiri (zonedSchedule & Timezone WIB)**: Mengaktifkan alarm terjadwal langsung ke subsistem Android AlarmManager untuk pengingat H-3 (08:00 WIB), H-1 (08:00 WIB), H-0 (07:00 WIB), dan H-2 Jam sebelum jatuh tempo.
  - **Konfigurasi AndroidManifest Lengkap**: Menambahkan izin RECEIVE_BOOT_COMPLETED, VIBRATE, SCHEDULE_EXACT_ALARM, USE_EXACT_ALARM, serta receiver ScheduledNotificationReceiver & ScheduledNotificationBootReceiver agar reminder tetap bekerja setelah perangkat reboot atau saat mode Doze.
  - **Fallback Cerdas Mode Alarm**: Mendukung AndroidScheduleMode.exactAllowWhileIdle dengan fallback otomatis ke AndroidScheduleMode.inexactAllowWhileIdle untuk kompatibilitas penuh di Android 12, 13, 14, dan 15 tanpa risiko crash.
  - **Unifikasi NotificationService**: Menyatukan handler kanal notifikasi (NotificationService dan DeadlineReminderService) dalam satu instance plugin terpadu, mencegah hilangnya callback respon tap.
  - **Deep-Navigation saat Notifikasi Diketuk**: Mengetuk notifikasi deadline langsung membuka aplikasi dan mengarahkan pengguna ke sub-tab Deadline pada layar Jadwal & Deadline.
  - **Pemberitahuan Instan Deadline Hari Ini**: Notifikasi Heads-up otomatis muncul saat aplikasi dibuka atau disinkronkan jika terdapat tugas yang jatuh tempo hari ini (<24 jam).
  - **Pengujian Otomatis**: 29/29 unit & widget tests lulus, 0 analyzer issues.

## Versi 1.0.42


- **Penyempurnaan Ekstraksi Deadline & Tugas Mentari LMS**:
  - **Dukungan Halaman Kursus `/u-courses/*`**: Mengekstrak tugas, kuis, dan diskusi langsung dari halaman mata kuliah dan pertemuan Mentari LMS Unpam.
  - **Parser Tanggal Lokal Indonesia Universal**: Mengenali ragam format tanggal Indonesia (`30 Oktober 2026, 23:59`, `30 Okt 2026 23.59`, `30/10/2026 23:59`, dsb.) dengan pemisah jam titik maupun titik dua.
  - **Sinkronisasi Akumulatif (Smart Merge)**: Membuka beberapa mata kuliah berbeda kini mengumpulkan seluruh tugas secara akumulatif tanpa menimpa data yang telah tersimpan sebelumnya.
  - **SPA Soft-Navigation & Network Sniffer**: Menangkap respons API dan memonitor perubahan rute client-side Mentari secara otomatis via `DeadlineChannel`.
  - **Tombol Sinkronisasi Manual Tab Deadline**: Pengguna dapat memicu pemindaian tenggat tugas secara langsung lewat tombol sync di AppBar pada sub-tab Deadline.
  - **Pengujian Otomatis**: 28/28 unit & widget tests lulus, 0 analyzer issues.

## Versi 1.0.41

- **Penyempurnaan Integrasi REST API Jadwal Kuliah MyUnpam**:
  - **Native REST API Payload Adapter**: Menyesuaikan parser `CourseSchedule` agar mengenali struktur JSON asli `https://my.unpam.ac.id/api/jadwal-kuliah` (objek `jadwal` dengan relasi nested `mata_kuliah`, `waktu_kuliah`, `dosen`, dan `ruang`).
  - **Proactive In-WebView Fetch**: Script ekstraksi secara otomatis memanggil endpoint API jadwal menggunakan sesi autentikasi dan cookie aktif dari WebView MyUnpam.
  - **Network Request Sniffer (XHR & Fetch Hook)**: Mengintersep pemanggilan API oleh Single Page Application MyUnpam secara real-time dan meneruskannya ke Flutter via `ScheduleChannel`.
  - **Perbaikan Format Jam Kuliah Unpam**: Mendukung parsing format jam bertitik institusional Unpam (`07.40 - 09.20`) dan menormalkannya ke standar jam `07:40 - 09:20`.
  - **Koreksi Tautan Navigasi MyUnpam**: Memperbaiki routing deep-link ke `/data-akademik/jadwal-kuliah` (sebelumnya `/jadwal-kuliah` yang teredireksi).
  - **Tombol Sinkronisasi Manual**: Menambahkan tombol refresh langsung pada AppBar layar Jadwal dengan indikator proses dan notifikasi SnackBar konfirmasi jumlah mata kuliah tersinkron.
  - **Pengujian Otomatis**: Menambahkan unit test parser API MyUnpam (26/26 unit & widget tests lulus, 0 analyzer issues).

## Versi 1.0.40

- **Fitur Baru: Jadwal Kuliah & Deadline Tracker**:
  - **Tab Jadwal Native**: Menambahkan tab keempat "Jadwal" (ikon `calendar_month`) pada bottom navigation bar tanpa mengganggu tab Mentari dan MyUnpam yang sudah ada.
  - **Scraping Otomatis via JS Injection**: Jadwal kuliah di-scrape otomatis dari halaman MyUnpam SIAKAD, dan deadline/tugas di-scrape dari dashboard Mentari LMS (upcoming events, timeline, assignment tables) menggunakan JavaScript injection pada event `onPageFinished`.
  - **Tiga Sub-Tab Informatif**: Layar Jadwal menampilkan tiga sub-tab — *Hari Ini* (jadwal kuliah aktif hari ini), *Mingguan* (seluruh jadwal 7 hari ke depan dikelompokkan per hari), dan *Deadline* (daftar tugas/kuis/ujian diurutkan berdasarkan urgensi dengan kode warna).
  - **Cache Lokal SharedPreferences**: Data jadwal dan deadline di-cache di `SharedPreferences` tanpa dependensi database baru, dengan indikator "terakhir diperbarui" dan tombol deep-link langsung ke portal terkait.
  - **Notifikasi Reminder Deadline**: `DeadlineReminderService` menampilkan notifikasi immediate saat ditemukan deadline H-0, H-1, dan H-3 — menggunakan kanal notifikasi tersendiri (`the_pams_deadline_reminder_v1`) agar tidak bertabrakan dengan notifikasi OTA.
  - **Banner Deadline Mendesak**: Menampilkan banner peringatan merah di bagian atas sub-tab Deadline jika ada tugas yang jatuh tempo dalam ≤1 hari.
  - **Zero Dependensi Baru**: Seluruh fitur dibangun di atas `flutter_local_notifications` dan `shared_preferences` yang sudah ada, tanpa menambahkan satu pun package baru ke `pubspec.yaml`.
  - **Arsitektur Feature-First**: Semua kode baru terisolasi di `lib/features/schedule/{data,domain,presentation}` sesuai konvensi arsitektur yang sudah ada.
  - **Audit & Pengujian**: 0 analyzer issues dan 100% lulus 25 automated unit tests (zero breaking changes).

## Versi 1.0.39

- **Redesain Floating Action Button (FAB) Menjadi Ramping & Ergonomis**:
  - **Penyusutan Ukuran Drastis (>55% Lebih Ramping)**: Memangkas lebar bentang FAB dari 292dp menjadi ~118–148dp dan menurunkan tinggi tombol dari 50dp menjadi 40dp, sehingga tidak lagi menutupi materi atau tampilan portal perkuliahan.
  - **Penyederhanaan Tipografi & Aksi (Single-Line Compact Title)**: Mengganti label bertumpuk 2 baris menjadi satu baris teks ringkas dan tegas (`compactActionTitle`: *PAMs AI*, *Kuis*, *Draf Forum*, *Kuesioner*, *Tanya AI*).
  - **Integrasi Menu Cepat Terpadu**: Mengganti rentetan tombol horizontal menjadi satu tombol utama aksi cepat dan satu tombol menu `⋮` atau `apps` untuk membuka seluruh menu The PAMs AI tools secara rapi.
  - **Audit & Pengujian**: 0 analyzer issues dan 100% lulus 25 automated unit tests.

## Versi 1.0.38

- **Perbaikan Validasi Pembaruan Aplikasi (Strict Update Guard)**:
  - **Pencegahan Dialog Update False-Positive**: Memperbaiki `_checkAppUpdateSilently()` pada portal web agar memvalidasi `updateInfo.hasUpdate == true` sebelum memicu `UpdateDialog.show()`. Menghilangkan popup notifikasi pembaruan saat pengguna sudah berada di versi terbaru.
  - **Guard Berlapis pada UpdateDialog**: Menambahkan proteksi guard internal pada `UpdateDialog.show()`, otomatis mengembalikan `null` jika tidak ada rilis baru yang valid (`!updateInfo.hasUpdate`).
  - **Proteksi Notifikasi Sistem Heads-up**: Mencegah penayangan banner notifikasi status bar Android di `NotificationService.showUpdateNotification()` jika `hasUpdate == false`.
  - **Peningkatan Presisi Parser Versi Semver**: Memperbarui algoritma sanitasi `_cleanVersion` di `AppUpdateInfo` untuk menghapus sufiks pre-release/build number (`-release`, `-beta`, `+build`) secara bersih sebelum perbandingan semver.
  - **Uji Otomatis Baru**: Menambahkan unit test widget khusus untuk menjamin `UpdateDialog.show` tidak pernah muncul jika `hasUpdate` bernilai `false` (25/25 uji otomatis lulus).

## Versi 1.0.37

- **Finalisasi Migrasi Arsitektur Feature-First Menyeluruh (`lib/features/`)**:
  - **Fitur Onboarding (`lib/features/onboarding/`)**: Memindahkan `UserAgreementScreen` dan `PermissionGateScreen` ke `features/onboarding/presentation/screens/`.
  - **Fitur Asisten AI (`lib/features/ai_assistant/`)**: Memindahkan `AiAssistantScreen`, `AiParaphraseScreen`, dan `MiniAiOverlayPanel` ke presentation layer `features/ai_assistant/`.
  - **Fitur Autentikasi Biometrik (`lib/features/auth/`)**: Memindahkan modal sheet `BiometricVaultSheet` dan `BiometricQuickPromptSheet` ke `features/auth/presentation/widgets/`.
  - **Fitur Pembaruan Sistem & OTA (`lib/features/updater/`)**: Mengelompokkan `AppUpdateInfo`, `GitHubRelease`, `UpdateCheckerService`, `UpdateDialog`, dan `ReleaseHistoryDialog` ke domain, data, dan presentation layer `features/updater/`.
  - **Kompatibilitas Penuh (Zero Breaking Changes)**: Seluruh berkas lama dipertahankan sebagai berkas *barrel re-export*, memastikan import lama tetap valid dan seluruh 24 unit test lulus dengan 0 peringatan analyzer.

## Versi 1.0.36

- **Optimasi Performa & Modularisasi WebView Screen**:
  - **Dekomposisi Berkas Raksasa (229KB, 5.562 baris)**: Memecah berkas monolitik `portal_webview_screen.dart` menjadi modul-modul independen berarsitektur *feature-first* (`lib/features/portal/`), menurunkan bobot layar utama menjadi <95KB.
  - **Ekstraksi Skrip JavaScript Statis (`PortalJsScripts`)**: Memindahkan ~62KB skrip injeksi JS (optimasi frame rate, interceptor download, deteksi form login, ekstraksi kuis & kuesioner otomatis) menjadi konstanta compile-time statis terisolasi.
  - **Isolasi Rendering Frame Rate Tinggi (60–120 FPS)**:
    - Mengganti pemanggilan `setState` global pada gesture floating action button (FAB) dan divider resize split-screen dengan `ValueNotifier<Offset?>` & `ValueNotifier<double>`. Meniadakan jank dan lag frame drop pada UI root saat digeser.
    - Mengisolasi indikator pemuatan progress bar halaman dengan `ValueNotifier<int>`.
    - Membungkus native `IndexedStack` WebView dengan `RepaintBoundary` untuk memisahkan layer compositing GPU Chromium dari elemen Flutter di atasnya.
  - **Pemisahan Dialog Modal & Widget Overlay**:
    - Dialog Forum Draft, Quiz Solver, Questionnaire Solver, AI Tools Menu Sheet, dan Biometric Quick Menu dipisah ke `presentation/dialogs/`.
    - Widget Bottom Navigation, Biometric Banner, White Screen Recovery, Minimized Pill, dan Pull Refresh Indicator dipisah ke `presentation/widgets/`.
  - **Zero Breaking Changes**: Menjaga kompatibilitas penuh via barrel export di `lib/screens/portal_webview_screen.dart` dengan 0 analyzer error/warning dan 100% kelulusan automated unit test.

## Versi 1.0.35

- **Migrasi Arsitektur Modular Feature-First (`lib/features/`)**:
  - Penataan struktur kode modular per-domain bisnis: `features/ai_assistant`, `features/auth`, dan `features/portal`.
  - Pemindahan modul `AiService`, `AiProvider`, dan model AI (`AiMessage`, `ParaphraseResult`, `AiModelConfig`) ke dalam domain & data layer yang terisolasi rapi.
  - Pemindahan modul `BiometricAuthService` dan `BiometricProvider` ke fitur autentikasi terstruktur.
  - Implementasi *backward compatibility* melalui berkas barrel re-export sehingga tidak menimbulkan regresi pada kode eksisting.
  - Lulus audit statis `flutter analyze` dengan 0 peringatan/isu dan seluruh 24 uji otomatis lolos.

## Versi 1.0.34

- **Pembaruan Stabilitas & Sinkronisasi Git**:
  - Sinkronisasi basis kode lokal dengan remote repository (`origin/main`).
  - Pembersihan ambiguitas refname tag dan pembaruan dependensi.
  - Penyiapan rilis OTA otomatis (Over-The-Air) melalui pipeline CI/CD GitHub Actions.

## Versi 1.0.33

- **Pembaruan Konfigurasi Engine AI Mutakhir (Per 21 Oktober 2026)**:
  - **Google Gemini 3.8 Flash & 4 Argon**: Peningkatan default model ID ke `gemini-3.8-flash` dengan Vision OCR canggih untuk lembar soal kuis, jendela konteks 1 Juta token, serta fallback ke `gemini-4-argon` dan seri 3.x.
  - **OpenAI GPT-5 & GPT-4o**: Integrasi model flagship OpenAI terbaru (`gpt-5-mini`, `gpt-5`, `gpt-4o`) dilengkapi fallback otomatis bertingkat dan analisis multimodal vision.
  - **Anthropic Claude 5.5**: Dukungan generasi 5.5 (`claude-sonnet-5-5`, `claude-haiku-5-5`) dengan peningkatan validasi handshake API Key.
  - **DeepSeek V4 & Alibaba Qwen 3.8-Max**: Pembaruan kompatibilitas API Key untuk DeepSeek V4 (`deepseek-v4-flash`, `deepseek-chat`) dan Alibaba Qwen (`qwen3.8-max`).
  - **OpenRouter Multi-Model Hub**: Perutean otomatis ke model global mutakhir dengan basis default `google/gemini-3.8-flash`.

## Versi 1.0.32

- **Rollback to v1.0.25 Engine (Pemulihan Arsitektur Stabil)**:
  - Mengembalikan seluruh basis kode ke arsitektur stabil versi 1.0.25 untuk menjamin keandalan sistem secara menyeluruh.
  - Memungkinkan seluruh pengguna yang telah memasang versi 1.0.26 s/d 1.0.31 untuk menerima pembaruan otomatis tanpa kendala *downgrade*.
- **Fitur Unggulan Basis Mesin v1.0.25**:
  - **Split-Screen AI Overlay & Mini Assistant**: Konsultasi AI responsif di atas portal perkuliahan dengan floating pill dan penyesuaian ukuran tinggi panel (35%, 50%, 65%).
  - **In-Page Contextual Quick Action Floating Pill**: Deteksi cerdas forum diskusi, kuis, tugas, dan materi perkuliahan secara real-time.
  - **Injeksi Jawaban & Draf Diskusi LMS**: Otomatisasi pengisian formulir balasan forum diskusi Mentari LMS.
  - **Pengunduhan Pembaruan Resumable & Toleran Layar Mati**: HTTP Range Request (HTTP 206), auto-reconnect backoff bergradasi, dan notifikasi status bar Android.

## Versi 1.0.25

- **Split-Screen AI Overlay & Mini Assistant**:
  - Menghadirkan panel Split-Screen AI responsif tepat di atas halaman portal perkuliahan (Mentari LMS & MyUnpam SIAKAD). Mahasiswa dapat berkonsultasi, berdiskusi, dan membedah materi tanpa perlu meninggalkan halaman portal.
  - Mendukung penyesuaian tinggi panel secara fleksibel via *drag resize* atau tombol rotasi preset rasio layar (35%, 50%, 65%).
  - Dilengkapi fitur *minimize* menjadi floating pill interaktif serta tombol ekspansi instan ke layar penuh (*Full-Screen AI Assistant*).
  - Terintegrasi langsung dengan ekstraksi teks halaman aktif, ekstraksi seleksi teks di WebView, dan seluruh kapabilitas The PAMs AI Tools.
- **In-Page Contextual Quick Action Floating Pill**:
  - Sistem deteksi cerdas berbasis skrip injeksi peramban yang mengenali konteks halaman aktif secara *real-time*: Forum Diskusi, Tugas / Assignment, Kuis / Ujian Online, Materi Perkuliahan di Mentari LMS, serta KRS, KHS, dan Jadwal Kuliah di MyUnpam.
  - Floating pill kontekstual yang dapat digeser bebas (*draggable*) dengan aksi cepat terpersonalisasi (misal: "Bahas Diskusi", "Bedah Soal Kuis", "Analisis Tugas", "Rangkum Materi").
- **Injeksi Jawaban & Draf Diskusi ke LMS**:
  - Tombol otomatisasi untuk menginjeksi atau menyalin draf argumen diskusi hasil analisis AI langsung ke dalam kolom formulir balasan forum di Mentari LMS.
- **Pengunduhan Pembaruan Resumable & Toleran Layar Mati (Screen-Off)**:
  - Mengatasi kegagalan unduhan pembaruan saat layar ponsel mati/tidur (sleep) menggunakan mekanisme HTTP Range Request (HTTP 206 Partial Content), auto-reconnect backoff bergradasi (hingga 10 kali percobaan tanpa mengulang dari 0%), notifikasi progress unduhan di status bar Android, serta izin sistem WAKE_LOCK.
- **Pengujian & Kualitas**:
  - Seluruh 24 pengujian otomatis unit & widget tests lulus 100%.
  - Bebas dari error atau peringatan analisis (*0 issues*).
