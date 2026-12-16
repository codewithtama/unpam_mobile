# Integrasi Muse Network Lab di The PAMs (Flutter)

## 1. Arsitektur Fitur (`lib/features/network_lab/`)
- `data/network_lab_settings_store.dart`: Menyimpan API URL di `SharedPreferences` dan Bearer token di `FlutterSecureStorage`.
- `data/network_lab_service.dart`: Klien HTTP `Dio` untuk `/health`, `/api/validate`, `/api/analyze`, `/api/ping-matrix`, `/api/security-audit`, `/api/build`, `/api/extract-topology`, `/api/svg`, `/api/drawio`, dan seluruh generator lanjutan.
- `data/network_lab_templates.dart`: 9 tipe perangkat, 6 template topologi cepat, dan validator lokal instan.
- `data/network_lab_history_store.dart`: Riwayat generate lokal (nama, tanggal, jumlah perangkat, status validasi, file hasil).
- `presentation/screens/network_lab_screen.dart`: Layar utama dengan tab **Editor**, **Diagram**, **JSON**, plus tombol **Riwayat** & **Fitur Lanjutan**.
- `presentation/screens/network_lab_review_screen.dart`: Layar review & edit JSON hasil ekstraksi AI Vision sebelum build.

## 2. Troubleshooting Cepat
- **Server Offline / Timeout:** Pastikan container `muse-network-lab` aktif (`docker compose ps`) dan Nginx berjalan.
- **Token Salah (HTTP 401):** Cocokkan token di aplikasi dengan `NETWORK_LAB_TOKEN` di `/opt/muse-network-lab/.env`.
- **HTTPS Error:** Jalankan `certbot renew --dry-run` di VPS untuk memastikan sertifikat SSL valid.
- **`.pkt` Tidak Bisa Dibuka:** Buka file `.pkt` menggunakan Cisco Packet Tracer versi 8.x+ di desktop, atau gunakan `diagram-topologi.svg` / `diagram-topologi.drawio`.
- **Gambar Tidak Terbaca AI:** Pastikan `GEMINI_API_KEY` atau `OPENAI_API_KEY` sudah diisi di `.env` VPS dan gambar beresolusi jelas (< 4 MB).
- **Validasi Gagal:** Periksa daftar error di kartu merah (IP duplikat, port bentrok, atau gateway di luar subnet).
