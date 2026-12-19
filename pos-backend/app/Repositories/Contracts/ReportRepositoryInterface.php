<?php

namespace App\Repositories\Contracts;

interface ReportRepositoryInterface
{
    /**
     * @return array{total_revenue: int, total_transactions: int, average_transaction_value: int, total_items_sold: int}
     */
    public function salesSummary(int $storeId, string $dateFrom, string $dateTo, ?int $cashierId = null): array;

    /**
     * @return array<int, array{date: string, revenue: int, transactions: int}>
     */
    public function salesTrend(int $storeId, string $dateFrom, string $dateTo, ?int $cashierId = null): array;

    /**
     * @return array<int, array{product_id: int, product_name: string, quantity_sold: int, revenue: int}>
     */
    public function topProducts(int $storeId, string $dateFrom, string $dateTo, int $limit, ?int $cashierId = null): array;

    /**
     * @return array<int, array{cashier_id: int, cashier_name: string, total_revenue: int, total_transactions: int}>
     */
    public function salesByCashier(int $storeId, string $dateFrom, string $dateTo, ?int $cashierId = null): array;

    /**
     * @return array<int, array{product_id: int, product_name: string, quantity: int, min_stock_alert: int}>
     */
    public function lowStockProducts(int $storeId, int $limit): array;

    public function activeCashierSessionsCount(int $storeId): int;
}