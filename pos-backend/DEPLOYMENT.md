# Panduan Deployment - Production

## Opsi 1: Docker (Direkomendasikan)

### Prasyarat
- Docker & Docker Compose terinstall di server.
- Domain sudah mengarah ke IP server (untuk SSL nanti).

### Langkah

```bash
# 1. Clone/upload kode ke server
git clone <repo-url> pos-backend
cd pos-backend

# 2. Siapkan .env
cp .env.production.example .env
php artisan key:generate
# edit .env, isi semua value yang masih kosong (password DB, Midtrans key, dll)

# 3. Build & jalankan seluruh service
docker-compose up -d --build

# 4. Migrasi & seed awal
docker-compose exec app php artisan migrate --force
docker-compose exec app php artisan db:seed --class=RolePermissionSeeder

# 5. Optimasi Laravel untuk production
docker-compose exec app php artisan config:cache
docker-compose exec app php artisan route:cache
docker-compose exec app php artisan event:cache
docker-compose exec app php artisan storage:link
```

### Reverse Proxy + SSL (Nginx di host, bukan di dalam Docker)
Kalau server juga melayani domain lain, pasang Nginx di HOST (bukan
container) sebagai reverse proxy ke container `nginx` (port 8000), lalu
pasang SSL pakai Certbot:
```bash
sudo certbot --nginx -d api.cimolstick.example.com
```

## Opsi 2: VPS Tradisional (tanpa Docker)

```bash
# 1. Install PHP 8.3, MySQL, Redis, Nginx, Composer, Supervisor di server

# 2. Clone kode, install dependency
composer install --optimize-autoloader --no-dev

# 3. Setup .env (sama seperti opsi Docker)

# 4. Migrasi
php artisan migrate --force
php artisan db:seed --class=RolePermissionSeeder

# 5. Optimasi
php artisan config:cache
php artisan route:cache
php artisan event:cache
php artisan storage:link

# 6. Setup Supervisor untuk queue worker & Reverb
sudo cp docker/supervisor/pos-backend.conf /etc/supervisor/conf.d/
sudo supervisorctl reread
sudo supervisorctl update
sudo supervisorctl start all

# 7. Setup Nginx (pakai docker/nginx/default.conf sebagai referensi,
#    sesuaikan path php-fpm socket sesuai instalasi server)
```

## Checklist Sebelum Go-Live

- [ ] `APP_DEBUG=false` (WAJIB - jangan expose stack trace error ke client)
- [ ] `APP_ENV=production`
- [ ] `.env` tidak ter-commit ke git (`.env` ada di `.gitignore`)
- [ ] `AUTH_GUARD=sanctum` sudah diset
- [ ] `CORS_ALLOWED_ORIGINS` diisi domain dashboard yang sebenarnya (bukan `*`)
- [ ] `MIDTRANS_IS_PRODUCTION=true` + Server Key & Client Key **production** (bukan sandbox)
- [ ] `QUEUE_CONNECTION` BUKAN `sync` (pakai `redis` atau `database`)
- [ ] Queue worker jalan via Supervisor/Docker (bukan `php artisan queue:work` manual di terminal yang bisa mati kapan saja)
- [ ] `php artisan reverb:start` juga dijaga Supervisor/Docker
- [ ] SSL/HTTPS aktif (jangan expose API production tanpa HTTPS)
- [ ] Database password kuat, bukan default
- [ ] Backup database terjadwal (lihat bagian Backup di bawah)
- [ ] `storage/` dan `bootstrap/cache/` writable oleh web server user
- [ ] Registrasi ulang URL webhook Midtrans ke domain production (bukan ngrok lagi)
- [ ] Jalankan `php artisan test` sekali lagi sebelum deploy sebagai sanity check terakhir

## Backup Database (Sederhana, Cron-based)

```bash
# Tambahkan ke crontab server (jalan tiap hari jam 2 pagi)
0 2 * * * docker-compose exec -T mysql mysqldump -u root -p"${DB_PASSWORD}" pos_backend > /backup/pos-backend-$(date +\%Y\%m\%d).sql
```
Untuk kebutuhan production yang lebih serius, pertimbangkan managed database
(AWS RDS, DigitalOcean Managed MySQL, dll) yang sudah otomatis backup.

## Monitoring Dasar

- **Log aplikasi:** `storage/logs/laravel.log` (atau `docker-compose logs app`)
- **Log queue worker:** `storage/logs/queue-worker.log`
- **Uptime check:** endpoint `GET /up` (bawaan Laravel, sudah terdaftar sejak M1 di `bootstrap/app.php`) - pasang di layanan seperti UptimeRobot/Better Uptime untuk alert kalau server down.

## Rollback Plan

Kalau deployment baru bermasalah:
```bash
git checkout <commit-sebelumnya>
docker-compose up -d --build
docker-compose exec app php artisan migrate:rollback --step=1  # HANYA jika migration baru bermasalah
```
**Catatan:** `migrate:rollback` berisiko kalau migration sudah menghapus/
mengubah data - selalu backup database SEBELUM migrasi apapun di production.
