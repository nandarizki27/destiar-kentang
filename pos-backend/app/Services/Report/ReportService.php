<?php

namespace App\Services\Report;

use App\Repositories\Contracts\ReportRepositoryInterface;
use Illuminate\Support\Facades\Cache;

class ReportService implements ReportServiceInterface
{
    private const DASHBOARD_CACHE_TTL_SECONDS = 30;

    public function __construct(
        private readonly ReportRepositoryInterface $reportRepository,
    ) {
    }

    public function salesSummary(int $storeId, string $dateFrom, string $dateTo, ?int $cashierId = null): array
    {
        return $this->reportRepository->salesSummary($storeId, $dateFrom, $dateTo, $cashierId);
    }

    public function salesTrend(int $storeId, string $dateFrom, string $dateTo, ?int $cashierId = null): array
    {
        return $this->reportRepository->salesTrend($storeId, $dateFrom, $dateTo, $cashierId);
    }

    public function topProducts(int $storeId, string $dateFrom, string $dateTo, int $limit, ?int $cashierId = null): array
    {
        return $this->reportRepository->topProducts($storeId, $dateFrom, $dateTo, $limit, $cashierId);
    }

    public function salesByCashier(int $storeId, string $dateFrom, string $dateTo, ?int $cashierId = null): array
    {
        return $this->reportRepository->salesByCashier($storeId, $dateFrom, $dateTo, $cashierId);
    }

    public function dashboardOverview(int $storeId): array
    {
        return Cache::remember(
            "dashboard:overview:{$storeId}",
            self::DASHBOARD_CACHE_TTL_SECONDS,
            function () use ($storeId) {
                $today = now()->toDateString();

                return [
                    'today' => $this->reportRepository->salesSummary($storeId, $today, $today),
                    'active_cashier_sessions' => $this->reportRepository->activeCashierSessionsCount($storeId),
                    'low_stock_products' => $this->reportRepository->lowStockProducts($storeId, 10),
                    'cashier_performance' => $this->reportRepository->salesByCashier($storeId, $today, $today),
                ];
            },
        );
    }
}