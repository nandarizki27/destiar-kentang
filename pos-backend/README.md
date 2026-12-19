# POS Cimol Stick Kentang — Backend API

REST API untuk sistem Point of Sale (POS) UMKM, dibangun dengan **Laravel 12**.
Melayani aplikasi Flutter (kasir & dashboard owner) dengan autentikasi berbasis
token, kontrol akses per role, pembayaran QRIS via Midtrans, dan notifikasi realtime.

> Repo aplikasi klien: [pos_kasir_app](../pos_kasir_app) (Flutter — mobile, tablet, web)

---

## Fitur

**Kasir**
- Buka / tutup sesi kasir dengan rekonsiliasi kas (Kas Seharusnya = Modal Awal + Penjualan Cash − Pengeluaran)
- Checkout **Tunai** dan **QRIS** (Midtrans), harga selalu dihitung ulang di server
- Stok berkurang otomatis saat order lunas, dengan pessimistic locking
- Promo diterapkan dan divalidasi di server
- Pencatatan pengeluaran selama sesi (beli bahan, dll.)
- Riwayat transaksi milik kasir sendiri

**Owner**
- CRUD produk (dengan upload gambar), kategori, promosi, dan karyawan (akun kasir)
- Penyesuaian stok dengan riwayat (`stock_movements`)
- Dashboard ringkasan & laporan (tren penjualan, produk terlaris, performa kasir)
- Activity log dan notifikasi stok menipis

**Sistem**
- Webhook Midtrans dengan verifikasi signature SHA-512 dan idempotency
- Broadcasting realtime (Laravel Reverb)
- Queue untuk activity log & notifikasi, cache untuk promo aktif & dashboard
- Rate limiting, security headers, CORS terkonfigurasi

---

## Tech Stack

| Komponen | Teknologi |
|---|---|
| Framework | Laravel 12 (PHP 8.3) |
| Database | MySQL 8 |
| Auth | Laravel Sanctum (Bearer token) |
| RBAC | Spatie Laravel Permission |
| Pembayaran | Midtrans Core API (QRIS) |
| Realtime | Laravel Reverb |
| Queue / Cache | Database atau Redis |
| Test | PHPUnit |
| Deployment | Docker, docker-compose, GitHub Actions (CI) |

---

## Arsitektur

Clean Architecture berlapis dengan dependency inversion:

```
Controller → Service → Repository → Model
  (HTTP)     (bisnis)   (data)      (Eloquent)
```

- Semua Service dan Repository di-bind lewat interface (`AppServiceProvider`, `RepositoryServiceProvider`)
- Validasi lewat `FormRequest`, respons lewat `JsonResource`
- Payment memakai Strategy Pattern (`PaymentGatewayInterface`) sehingga gateway mudah diganti
- Satu sumber kebenaran permission: `config/permissions.php`

```
app/
├── Http/            # Controllers, Requests, Resources, Middleware
├── Services/        # Logika bisnis (Auth, Order, Payment, Expense, ...)
├── Repositories/    # Contracts + Eloquent implementations
├── Models/
├── Jobs/            # LogActivity (async)
├── Events/          # Broadcasting events
├── Notifications/
└── Exceptions/
config/              # permissions.php, pos.php, cors.php
routes/              # api_v1.php, channels.php, web.php
docker/              # nginx, supervisor
```

---

## Role & Hak Akses

| Aksi | Owner | Kasir |
|---|:---:|:---:|
| Lihat laporan, dashboard, activity log | ✅ | ❌ |
| Kelola produk, kategori, promo, karyawan | ✅ | ❌ |
| Lihat produk, kategori, promo aktif | ✅ | ✅ |
| Buka / tutup sesi kasir | ❌ | ✅ |
| Checkout (membuat transaksi) | ❌ | ✅ |
| Catat pengeluaran | ❌ | ✅ |

Owner **sengaja** tidak punya `transaction.create`, `cashier-session.open`, dan
`cashier-session.close` (lihat `owner_excluded_permissions` di `config/permissions.php`).
Satu endpoint login dipakai kedua role; pemisahan akses dilakukan di level permission.

---

## Instalasi

### Prasyarat
- PHP 8.3+, Composer
- MySQL 8
- (Opsional) Redis, Docker

### Langkah

```bash
git clone <url-repo> pos-backend
cd pos-backend

composer install
cp .env.example .env
php artisan key:generate
```

Atur koneksi database di `.env`, lalu:

```bash
php artisan migrate --seed
```

Jika permission berubah, sinkronkan ulang:

```bash
php artisan db:seed --class=RolePermissionSeeder
```

### Menjalankan (development)

```bash
# API — gunakan 0.0.0.0 agar bisa diakses emulator/device DAN ngrok
php artisan serve --host=0.0.0.0 --port=8000

# Queue worker (activity log & notifikasi)
php artisan queue:work

# Realtime (opsional)
php artisan reverb:start
```

> **Catatan Windows:** gunakan `--host=0.0.0.0`, bukan IP LAN spesifik. Jika memakai IP
> spesifik, tunnel (ngrok) yang meneruskan ke `localhost` akan menghasilkan 502.

---

## Konfigurasi `.env` Penting

```env
APP_URL=http://localhost:8000

DB_DATABASE=pos_backend
DB_USERNAME=root
DB_PASSWORD=

QUEUE_CONNECTION=database          # jangan 'sync' di production
CACHE_STORE=database               # 'redis' disarankan di production
BROADCAST_CONNECTION=reverb

# Midtrans (Sandbox)
MIDTRANS_SERVER_KEY=
MIDTRANS_CLIENT_KEY=
MIDTRANS_IS_PRODUCTION=false

# Origin yang boleh akses API dari browser (Flutter Web). Kosong = '*' hanya saat APP_ENV=local
CORS_ALLOWED_ORIGINS=http://localhost:5173
```

Template lengkap untuk production: `.env.production.example`.

---

## Integrasi Midtrans (QRIS)

1. Daftar di Midtrans dan ambil **Server Key** & **Client Key** (Sandbox).
2. Isi `.env`. Kode memakai `Http::withBasicAuth()` sehingga encoding Base64 ditangani otomatis — **jangan** meng-encode manual.
3. Di Dashboard Midtrans → *Settings → Payment → Notification URL*, isi:
   ```
   https://<domain-atau-ngrok>/api/v1/webhooks/midtrans
   ```
4. Saat development, jalankan `ngrok http 8000`. URL ngrok gratis **berubah tiap restart** — perbarui di Midtrans setiap kali.
5. Uji pembayaran dengan [Midtrans QRIS Simulator](https://simulator.sandbox.midtrans.com/qris/index).

Webhook memverifikasi `signature_key` dan idempoten (notifikasi ganda tidak mengurangi stok dua kali).

---

## Ringkasan Endpoint

Base URL: `/api/v1` — semua kecuali login & webhook membutuhkan `Authorization: Bearer <token>`.

| Area | Endpoint |
|---|---|
| Auth | `POST /auth/login`, `POST /auth/logout`, `GET /auth/me` |
| Katalog | `/categories`, `/products` (CRUD), `POST /products/{id}/stock/adjust` |
| Sesi kasir | `POST /cashier-sessions/open`, `POST /cashier-sessions/close`, `GET /cashier-sessions/current`, `GET /cashier-sessions/summary` |
| Order | `POST /orders`, `GET /orders`, `GET /orders/{id}`, `GET /orders/{id}/payment/status` |
| Pengeluaran | `GET/POST /expenses`, `DELETE /expenses/{id}` |
| Promosi | `/promotions` (CRUD), `GET /promotions/active` |
| Karyawan | `/employees` (CRUD, "hapus" = nonaktifkan) |
| Laporan | `GET /dashboard/overview`, `/reports/summary`, `/reports/sales-trend`, `/reports/top-products`, `/reports/by-cashier` |
| Lainnya | `GET /activity-logs`, `GET /notifications`, `POST /webhooks/midtrans` |
| Gambar | `GET /images/products/{filename}` (via controller, bukan symlink) |

Dokumentasi OpenAPI/Swagger: anotasi tersedia di sebagian controller (sedang dilengkapi).

---

## Testing

```bash
php artisan test
```

Mencakup autentikasi, enforcement RBAC, keamanan checkout (anti-manipulasi harga,
validasi stok & pembayaran), dan verifikasi signature webhook.

Tambahkan di `phpunit.xml` agar test tidak mencoba terhubung ke layanan nyata:

```xml
<env name="BROADCAST_CONNECTION" value="log"/>
<env name="QUEUE_CONNECTION" value="sync"/>
<env name="MIDTRANS_SERVER_KEY" value="SB-Mid-server-testing-dummy-key"/>
```

---

## Deployment

```bash
docker-compose up -d --build
docker-compose exec app php artisan migrate --force
docker-compose exec app php artisan db:seed --class=RolePermissionSeeder
docker-compose exec app php artisan config:cache && php artisan route:cache
```

Layanan dalam compose: `app` (PHP-FPM), `nginx`, `mysql`, `redis`, `queue`, `reverb`.
Checklist go-live lengkap ada di [`DEPLOYMENT.md`](DEPLOYMENT.md) (APP_DEBUG=false, HTTPS,
CORS terbatas, key Midtrans production, worker di Supervisor/Docker, backup DB).

CI: GitHub Actions menjalankan test pada setiap push/PR (`.github/workflows/tests.yml`).

---

## Keamanan

Password di-hash (bcrypt) · rate limiting login/API/webhook · pesan error login seragam
(anti user-enumeration) · harga & diskon dihitung server · query selalu via Eloquent ·
upload gambar divalidasi MIME & ukuran · security headers · CORS dibatasi.
Detail audit: [`SECURITY_REVIEW.md`](SECURITY_REVIEW.md).

---

## Roadmap

- [ ] Refund QRIS dari dashboard owner (Log Transaksi) + status `refunded`
- [ ] Filter riwayat transaksi kasir hanya untuk sesi aktif
- [ ] Kelengkapan dokumentasi Swagger di semua controller
- [ ] Multi-tenant (SaaS), storage S3 untuk gambar

---

## Lisensi

Tentukan lisensi sebelum repo dipublikasikan (mis. MIT atau proprietary).
