<?php

namespace App\Repositories\Eloquent;

use App\Models\CashierSession;
use App\Models\Expense;
use App\Models\Order;
use App\Models\OrderItem;
use App\Models\Product;
use App\Repositories\Contracts\ReportRepositoryInterface;

class ReportRepository implements ReportRepositoryInterface
{
    public function salesSummary(int $storeId, string $dateFrom, string $dateTo, ?int $cashierId = null): array
    {
        // Hanya hitung sesi kasir yang sudah ditutup (status = 'closed')
        // Difilter berdasarkan user_id (kasir) jika filter cashierId dikirim
        $closedSessions = CashierSession::where('store_id', $storeId)
            ->where('status', 'closed')
            ->whereNotNull('closed_at')
            ->whereDate('closed_at', '>=', $dateFrom)
            ->whereDate('closed_at', '<=', $dateTo)
            ->when($cashierId, fn ($q) => $q->where('user_id', $cashierId))
            ->get();

        $closedSessionIds = $closedSessions->pluck('id');

        if ($closedSessions->isEmpty()) {
            return [
                'total_revenue' => 0,
                'cash_revenue' => 0,
                'qris_revenue' => 0,
                'total_transactions' => 0,
                'average_transaction_value' => 0,
                'total_items_sold' => 0,
                'total_opening_balance' => 0,
                'total_expenses' => 0,
            ];
        }

        $baseQuery = Order::where('store_id', $storeId)
            ->where('status', 'paid')
            ->whereIn('cashier_session_id', $closedSessionIds)
            ->when($cashierId, fn ($q) => $q->where('cashier_id', $cashierId));

        $totalRevenue = (int) (clone $baseQuery)->sum('total');
        $cashRevenue = (int) (clone $baseQuery)->where('payment_method', 'cash')->sum('total');
        $qrisRevenue = (int) (clone $baseQuery)->where('payment_method', 'qris')->sum('total');
        $totalTransactions = (clone $baseQuery)->count();

        $totalItemsSold = (int) OrderItem::join('orders', 'orders.id', '=', 'order_items.order_id')
            ->where('orders.store_id', $storeId)
            ->where('orders.status', 'paid')
            ->whereIn('orders.cashier_session_id', $closedSessionIds)
            ->when($cashierId, fn ($q) => $q->where('orders.cashier_id', $cashierId))
            ->sum('order_items.quantity');

        $totalOpeningBalance = (int) $closedSessions->sum('opening_balance');

        $totalExpenses = (int) Expense::where('store_id', $storeId)
            ->whereIn('cashier_session_id', $closedSessionIds)
            ->when($cashierId, fn ($q) => $q->where('user_id', $cashierId))
            ->sum('amount');

        return [
            'total_revenue' => $totalRevenue,
            'cash_revenue' => $cashRevenue,
            'qris_revenue' => $qrisRevenue,
            'total_transactions' => $totalTransactions,
            'average_transaction_value' => $totalTransactions > 0
                ? (int) round($totalRevenue / $totalTransactions)
                : 0,
            'total_items_sold' => $totalItemsSold,
            'total_opening_balance' => $totalOpeningBalance,
            'total_expenses' => $totalExpenses,
        ];
    }

    public function salesTrend(int $storeId, string $dateFrom, string $dateTo, ?int $cashierId = null): array
    {
        return Order::join('cashier_sessions', 'cashier_sessions.id', '=', 'orders.cashier_session_id')
            ->selectRaw('DATE(cashier_sessions.closed_at) as date, SUM(orders.total) as revenue, COUNT(orders.id) as transactions')
            ->where('orders.store_id', $storeId)
            ->where('orders.status', 'paid')
            ->where('cashier_sessions.status', 'closed')
            ->whereNotNull('cashier_sessions.closed_at')
            ->whereDate('cashier_sessions.closed_at', '>=', $dateFrom)
            ->whereDate('cashier_sessions.closed_at', '<=', $dateTo)
            ->when($cashierId, fn ($q) => $q->where('orders.cashier_id', $cashierId))
            ->groupBy('date')
            ->orderBy('date')
            ->get()
            ->map(fn ($row) => [
                'date' => $row->date,
                'total_revenue' => (int) $row->revenue,
                'revenue' => (int) $row->revenue,
                'total_transactions' => (int) $row->transactions,
            ])
            ->toArray();
    }

    public function topProducts(int $storeId, string $dateFrom, string $dateTo, int $limit, ?int $cashierId = null): array
    {
        return OrderItem::join('orders', 'orders.id', '=', 'order_items.order_id')
            ->join('cashier_sessions', 'cashier_sessions.id', '=', 'orders.cashier_session_id')
            ->where('orders.store_id', $storeId)
            ->where('orders.status', 'paid')
            ->where('cashier_sessions.status', 'closed')
            ->whereNotNull('cashier_sessions.closed_at')
            ->whereDate('cashier_sessions.closed_at', '>=', $dateFrom)
            ->whereDate('cashier_sessions.closed_at', '<=', $dateTo)
            ->when($cashierId, fn ($q) => $q->where('orders.cashier_id', $cashierId))
            ->selectRaw('order_items.product_id, order_items.product_name, SUM(order_items.quantity) as quantity_sold, SUM(order_items.subtotal) as revenue')
            ->groupBy('order_items.product_id', 'order_items.product_name')
            ->orderByDesc('quantity_sold')
            ->limit($limit)
            ->get()
            ->values()
            ->map(fn ($row, $idx) => [
                'product_id' => $row->product_id,
                'product_name' => $row->product_name,
                'quantity_sold' => (int) $row->quantity_sold,
                'total_quantity' => (int) $row->quantity_sold,
                'total_revenue' => (int) $row->revenue,
                'revenue' => (int) $row->revenue,
                'rank' => $idx + 1,
            ])
            ->toArray();
    }

    public function salesByCashier(int $storeId, string $dateFrom, string $dateTo, ?int $cashierId = null): array
    {
        $sessions = CashierSession::with(['cashier', 'expenses'])
            ->where('store_id', $storeId)
            ->where('status', 'closed')
            ->where(function ($query) use ($dateFrom, $dateTo) {
                $query->whereDate('closed_at', '>=', $dateFrom)
                      ->whereDate('closed_at', '<=', $dateTo)
                      ->orWhere(function ($q) use ($dateFrom, $dateTo) {
                          $q->whereDate('opened_at', '>=', $dateFrom)
                            ->whereDate('opened_at', '<=', $dateTo);
                      });
            })
            ->when($cashierId, fn ($q) => $q->where('user_id', $cashierId))
            ->orderByDesc('id')
            ->get();

        if ($sessions->isEmpty()) {
            return [];
        }

        return $sessions->map(function ($session) {
            $cashSales = (int) Order::where('cashier_session_id', $session->id)
                ->where('status', 'paid')
                ->where('payment_method', 'cash')
                ->sum('total');

            $qrisSales = (int) Order::where('cashier_session_id', $session->id)
                ->where('status', 'paid')
                ->where('payment_method', 'qris')
                ->sum('total');

            $totalRevenue = $cashSales + $qrisSales;

            $totalTransactions = Order::where('cashier_session_id', $session->id)
                ->where('status', 'paid')
                ->count();

            $expenseItems = $session->expenses->map(fn ($e) => [
                'title' => $e->description,
                'amount' => (int) $e->amount,
            ])->values()->toArray();

            $totalExpenses = (int) $session->expenses->sum('amount');

            $finalCashBalance = $session->closing_balance !== null
                ? (int) $session->closing_balance
                : (int) $session->expected_balance;

            $openedAt = $session->opened_at;
            $closedAt = $session->closed_at;

            if (! $openedAt) {
                $shiftDisplay = '-';
            } elseif (! $closedAt) {
                $shiftDisplay = $openedAt->format('d M Y')
                    . "\n" . $openedAt->format('H:i') . ' - Selesai';
            } elseif ($openedAt->isSameDay($closedAt)) {
                $shiftDisplay = $openedAt->format('d M Y')
                    . "\n" . $openedAt->format('H:i') . ' - ' . $closedAt->format('H:i') . ' WIB';
            } else {
                $shiftDisplay = $openedAt->format('d M Y') . ', ' . $openedAt->format('H:i') . ' -'
                    . "\n" . $closedAt->format('d M Y') . ', ' . $closedAt->format('H:i') . ' WIB';
            }

            $topProductsForSession = OrderItem::join('orders', 'orders.id', '=', 'order_items.order_id')
                ->where('orders.cashier_session_id', $session->id)
                ->where('orders.status', 'paid')
                ->selectRaw('order_items.product_id, order_items.product_name, SUM(order_items.quantity) as quantity_sold, SUM(order_items.subtotal) as revenue')
                ->groupBy('order_items.product_id', 'order_items.product_name')
                ->orderByDesc('quantity_sold')
                ->limit(5)
                ->get()
                ->values()
                ->map(fn ($p, $idx) => [
                    'product_id' => $p->product_id,
                    'product_name' => $p->product_name,
                    'total_quantity' => (int) $p->quantity_sold,
                    'total_revenue' => (int) $p->revenue,
                    'rank' => $idx + 1,
                ])
                ->toArray();

            return [
                'cashier_id' => $session->user_id,
                'cashier_name' => $session->cashier?->name ?? 'Kasir',
                'branch_name' => $session->cashier?->branch_name ?? '-',
                'session_id' => $session->id,
                'shift_name' => $shiftDisplay,
                'opening_balance' => (int) $session->opening_balance,
                'expenses' => $totalExpenses,
                'cash_sales' => $cashSales,
                'qris_sales' => $qrisSales,
                'total_revenue' => $totalRevenue,
                'total_transactions' => $totalTransactions,
                'final_cash_balance' => $finalCashBalance,
                'note' => $session->note,
                'expense_items' => $expenseItems,
                'cashier_top_products' => $topProductsForSession,
            ];
        })->values()->toArray();
    }

    public function lowStockProducts(int $storeId, int $limit): array
    {
        return Product::query()
            ->select('products.id as product_id', 'products.name as product_name', 'product_stocks.quantity', 'product_stocks.min_stock_alert')
            ->join('product_stocks', 'product_stocks.product_id', '=', 'products.id')
            ->where('products.store_id', $storeId)
            ->where('products.is_active', true)
            ->whereColumn('product_stocks.quantity', '<=', 'product_stocks.min_stock_alert')
            ->orderBy('product_stocks.quantity')
            ->limit($limit)
            ->get()
            ->map(fn ($row) => [
                'product_id' => $row->product_id,
                'product_name' => $row->product_name,
                'quantity' => (int) $row->quantity,
                'min_stock_alert' => (int) $row->min_stock_alert,
            ])
            ->toArray();
    }

    public function activeCashierSessionsCount(int $storeId): int
    {
        return CashierSession::where('cashier_sessions.store_id', $storeId)
            ->where('cashier_sessions.status', 'open')
            ->join('model_has_roles', function ($join) {
                $join->on('model_has_roles.model_id', '=', 'cashier_sessions.user_id')
                    ->where('model_has_roles.model_type', '=', 'App\\Models\\User');
            })
            ->join('roles', function ($join) {
                $join->on('roles.id', '=', 'model_has_roles.role_id')
                    ->where('roles.name', '=', 'cashier');
            })
            ->count();
    }
}