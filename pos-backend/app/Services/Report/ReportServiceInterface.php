<?php

namespace App\Services\Report;

interface ReportServiceInterface
{
    public function salesSummary(int $storeId, string $dateFrom, string $dateTo): array;

    public function salesTrend(int $storeId, string $dateFrom, string $dateTo): array;

    public function topProducts(int $storeId, string $dateFrom, string $dateTo, int $limit): array;

    public function salesByCashier(int $storeId, string $dateFrom, string $dateTo): array;

    /**
     * Ringkasan untuk halaman utama dashboard owner: penjualan hari ini,
     * jumlah sesi kasir aktif, dan daftar produk yang stoknya menipis.
     */
    public function dashboardOverview(int $storeId): array;
}
