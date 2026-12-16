# Muse Network Lab — Panduan Deploy, Update, Rollback & Rotasi Token VPS

Panduan ini mendokumentasikan deployment REST API **Muse Network Lab** di VPS Ubuntu (`202.155.132.215`) untuk aplikasi **The PAMs**.

---

## 1. Arsitektur & Keamanan Produksi

- **Direktori repo:** `/opt/muse-network-lab`
- **Container:** `muse-network-lab` (`restart: unless-stopped`, Docker `healthcheck` aktif tiap 30 detik, batas `mem_limit: 256m`, `cpus: 1.0`)
- **Binding port:** Hanya `127.0.0.1:8765` (tidak terekspos langsung ke internet)
- **File `.env`:** `/opt/muse-network-lab/.env` dengan permission `600` (`chmod 600`) dan dikecualikan di `.git/info/exclude` (tidak pernah di-commit ke Git)
- **Reverse Proxy & HTTPS:** Nginx (`/etc/nginx/sites-available/network-lab`) + Let's Encrypt Certbot pada `https://network-lab.202.155.132.215.sslip.io`

---

## 2. Prosedur Update Backend

```bash
cd /opt/muse-network-lab
git pull --ff-only
docker compose up -d --build
docker compose ps
curl -fsS https://network-lab.202.155.132.215.sslip.io/health
```

---

## 3. Prosedur Rollback

Jika versi terbaru bermasalah, kembalikan ke commit sebelumnya:

```bash
cd /opt/muse-network-lab
git log -n 5 --oneline
git checkout <COMMIT_SHA_SEBELUMNYA>
docker compose up -d --build
docker compose ps
```

Untuk kembali ke branch `main` setelah perbaikan:

```bash
git checkout main
git pull --ff-only
docker compose up -d --build
```

---

## 4. Rotasi `NETWORK_LAB_TOKEN`

1. Buat token acak baru di VPS dan perbarui `.env`:
   ```bash
   TOKEN=$(openssl rand -hex 32)
   echo "NETWORK_LAB_TOKEN=$TOKEN" > /opt/muse-network-lab/.env
   chmod 600 /opt/muse-network-lab/.env
   echo "Token baru: $TOKEN"
   ```
2. Recreate container agar membaca token baru:
   ```bash
   cd /opt/muse-network-lab && docker compose up -d --force-recreate
   ```
3. Perbarui token di aplikasi **The PAMs → Muse Network Lab → Token**.

---

## 5. Pindah ke Subdomain Kustom (`network-lab.dimasalfapratama.cloud`)

Jika A-record `network-lab.dimasalfapratama.cloud -> 202.155.132.215` sudah ditambahkan di Cloudflare:

1. Tambahkan `network-lab.dimasalfapratama.cloud` ke `server_name` di `/etc/nginx/sites-available/network-lab`.
2. Jalankan:
   ```bash
   nginx -t && systemctl reload nginx
   certbot --nginx -d network-lab.dimasalfapratama.cloud --non-interactive --agree-tos --redirect
   ```
