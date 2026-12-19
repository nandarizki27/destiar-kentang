<?php

namespace App\Repositories\Contracts;

use App\Models\CashierSession;

interface CashierSessionRepositoryInterface
{
    public function findActiveByUser(int $userId): ?CashierSession;

    public function findById(int $id, int $storeId): ?CashierSession;

    public function create(array $data): CashierSession;

    public function update(CashierSession $session, array $data): CashierSession;

    /**
     * Total penjualan tunai (kolom "total", bukan "paid_amount") dalam satu
     * sesi kasir, dipakai untuk menghitung expected_balance saat tutup sesi.
     */
    public function sumCashSales(int $sessionId): int;

    /**
     * Total penjualan (kolom "total") dalam satu sesi kasir, difilter
     * berdasarkan payment_method tertentu (mis. 'cash' atau 'qris').
     * Dipakai untuk ringkasan sesi (getSessionSummary) di layar Tutup Sesi.
     *
     * Catatan: sumCashSales() di atas secara efektif setara dengan
     * sumSalesByPaymentMethod($sessionId, 'cash') — kalau mau, bisa
     * disederhanakan supaya sumCashSales() memanggil method ini, tapi saya
     * tidak mengubahnya di sini karena saya belum lihat implementasi
     * Eloquent-nya (CashierSessionRepositoryImpl.php belum di-upload).
     */
    public function sumSalesByPaymentMethod(int $sessionId, string $paymentMethod): int;
}