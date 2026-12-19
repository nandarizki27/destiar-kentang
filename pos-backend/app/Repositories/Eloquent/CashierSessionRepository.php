<?php

namespace App\Repositories\Eloquent;

use App\Models\CashierSession;
use App\Models\Order;
use App\Repositories\Contracts\CashierSessionRepositoryInterface;

class CashierSessionRepository implements CashierSessionRepositoryInterface
{
    public function findActiveByUser(int $userId): ?CashierSession
    {
        return CashierSession::where('user_id', $userId)->where('status', 'open')->first();
    }

    public function findById(int $id, int $storeId): ?CashierSession
    {
        return CashierSession::where('store_id', $storeId)->find($id);
    }

    public function create(array $data): CashierSession
    {
        return CashierSession::create($data);
    }

    public function update(CashierSession $session, array $data): CashierSession
    {
        $session->update($data);

        return $session->fresh();
    }

    public function sumCashSales(int $sessionId): int
    {
        return (int) Order::where('cashier_session_id', $sessionId)
            ->where('payment_method', 'cash')
            ->where('status', 'paid')
            ->sum('total');
    }

    public function sumSalesByPaymentMethod(int $sessionId, string $paymentMethod): int
    {
        return (int) Order::where('cashier_session_id', $sessionId)
            ->where('payment_method', $paymentMethod)
            ->where('status', 'paid')
            ->sum('total');
    }
}