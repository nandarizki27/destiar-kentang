# POS Cimol Stick Kentang — Aplikasi Flutter

Satu aplikasi **Flutter** untuk kasir dan owner, berjalan di **Android, tablet, dan web
(termasuk browser HP)**. Satu halaman login; setelah masuk, sistem otomatis mengarahkan
berdasarkan role:

- **Kasir** → layar penjualan (POS)
- **Owner** → dashboard manajemen

> Backend: [pos-backend](../pos-backend) (Laravel 12 REST API)

<!-- Tambahkan screenshot di sini, mis.:
![POS](docs/screenshots/pos.png)
![Dashboard](docs/screenshots/dashboard.png)
-->

---

## Fitur

### Kasir
- Buka sesi dengan modal awal; tutup sesi dengan ringkasan otomatis (Cash, QRIS, Total Penjualan, Kas Seharusnya) dan input **Kas Fisik Aktual**
- Grid produk dengan filter kategori & pencarian, badge stok menipis/habis
- Keranjang dengan validasi stok
- Checkout **Tunai** (kembalian otomatis) dan **QRIS** (QR dibuat lokal dari `qr_string`, polling status otomatis tiap 3 detik)
- Struk digital dan riwayat transaksi
- Pencatatan **pengeluaran** selama sesi (mengurangi Kas Seharusnya)
- Cetak struk pembeli & tiket dapur ke printer thermal 58mm (Bluetooth, Android)

### Owner
- Dashboard ringkasan: penjualan hari ini, jumlah transaksi, rata-rata, sesi kasir aktif, stok menipis
- CRUD **Produk** (upload gambar, stok awal/koreksi stok), **Kategori**, **Promosi**, **Karyawan** (akun kasir; "hapus" = nonaktifkan)
- **Laporan**: filter tanggal (hari ini / 7 / 30 hari / custom), grafik tren, produk terlaris, performa kasir
- Layout responsif: sidebar permanen di layar lebar (≥ 900 px), drawer di layar sempit

---

## Tech Stack

| Komponen | Package |
|---|---|
| State management | `flutter_riverpod` |
| Routing | `go_router` (redirect berbasis role, `ShellRoute` untuk dashboard) |
| HTTP | `dio` (interceptor token + pemetaan error) |
| Token | `flutter_secure_storage` |
| Gambar | `image_picker` (upload via **bytes**, kompatibel web) |
| QR | `qr_flutter` |
| Format | `intl` |
| Printer | `blue_thermal_printer`, `shared_preferences` |

---

## Arsitektur

Clean Architecture per fitur (`data` / `domain` / `presentation`):

```
lib/
├── core/
│   ├── config/        # AppConfig (API_BASE_URL via --dart-define)
│   ├── network/       # DioClient, ApiException
│   ├── routing/       # app_router.dart (auth + role guard)
│   ├── storage/       # SecureStorageService
│   ├── printing/      # ESC/POS formatter, PrinterService
│   ├── theme/ utils/ widgets/
└── features/
    ├── auth/  pos/  cart/  cashier_session/  order/  expense/
    ├── product/            # browsing untuk POS (read-only)
    ├── catalog_management/ # CRUD produk & kategori (owner)
    ├── promotion_management/  employee_management/
    ├── dashboard/  report/  printer_settings/
```

Provider selalu diberi **tipe eksplisit** (mis. `final Provider<DioClient> dioClientProvider = ...`)
untuk menghindari error *circularity during type inference*.

---

## Menjalankan

### Prasyarat
- Flutter SDK (Dart ≥ 3.3)
- Backend sudah berjalan: `php artisan serve --host=0.0.0.0`

### Install & run

```bash
git clone <url-repo> pos_kasir_app
cd pos_kasir_app
flutter pub get
```

`API_BASE_URL` diberikan saat run/build (tidak di-hardcode):

```bash
# Emulator Android
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1

# Device fisik / web (IP LAN komputer backend)
flutter run --dart-define=API_BASE_URL=http://192.168.1.X:8000/api/v1

# Web
flutter run -d chrome --dart-define=API_BASE_URL=http://192.168.1.X:8000/api/v1
```

### Build

```bash
# APK Android (untuk tablet kasir + printer Bluetooth)
flutter build apk --dart-define=API_BASE_URL=https://domain-anda.com/api/v1

# Web
flutter build web --dart-define=API_BASE_URL=https://domain-anda.com/api/v1
```

---

## Catatan Platform

- **Android + backend HTTP (dev):** tambahkan `android:usesCleartextTraffic="true"` di
  `AndroidManifest.xml`. **Hapus** untuk build production (gunakan HTTPS).
- **Flutter Web & gambar/QR:** browser menerapkan CORS. QR dibuat lokal (bukan memuat gambar
  eksternal), dan gambar produk disajikan backend lewat route `/images/products/{filename}`.
- **Printer Bluetooth:** hanya Android. Tambahkan permission Bluetooth di `AndroidManifest.xml`
  (`BLUETOOTH_CONNECT`, `BLUETOOTH_SCAN`, dst.). Di web, tombol cetak menampilkan pesan bahwa
  fitur tidak tersedia.
- Pair printer lebih dulu di pengaturan Bluetooth sistem, lalu pilih di **Pengaturan Printer**
  (Printer 1 = struk pembeli, Printer 2 = tiket dapur, opsional).

---

## Akun Demo (development)

| Role | Email | Password |
|---|---|---|
| Owner | `owner@demo.test` | `password123` |
| Kasir | `kasir@demo.test` | `password123` |

Ganti/hapus akun demo sebelum production.

---

## Alur Singkat

```
Login → (role)
  ├─ Kasir : Buka Sesi → Pilih produk → Checkout → [Tunai → Struk] / [QRIS → Halaman QR → Struk]
  │          → Pengeluaran / Riwayat → Tutup Sesi
  └─ Owner : Dashboard → Produk / Kategori / Promosi / Karyawan / Laporan
```

---

## Status & Roadmap

- [x] Auth, role-based routing, dashboard responsif
- [x] POS, checkout Tunai & QRIS, sesi kasir, riwayat, pengeluaran
- [x] Manajemen produk, kategori, promosi, karyawan, laporan
- [~] Integrasi printer — struk & tiket dapur sudah dirender (ESC/POS); koneksi Bluetooth
      perlu difinalisasi sesuai versi `blue_thermal_printer` yang dipakai
- [ ] Layout POS satu layar (produk + panel pesanan), promo otomatis per produk
- [ ] Log Transaksi & refund QRIS untuk owner
- [ ] Mode offline, ikon aplikasi

---

## Lisensi

Tentukan lisensi sebelum repo dipublikasikan.
