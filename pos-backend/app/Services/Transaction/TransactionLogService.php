<?php

namespace App\Services\Transaction;

use App\Models\Order;
use App\Models\User;
use App\Repositories\Contracts\OrderRepositoryInterface;
use App\Services\Order\OrderServiceInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\ModelNotFoundException;
use Illuminate\Support\Collection;

class TransactionLogService implements TransactionLogServiceInterface
{
    public function __construct(
        private readonly OrderRepositoryInterface $orderRepository,
        private readonly OrderServiceInterface $orderService,
    ) {
    }

    public function list(int $storeId, int $perPage, array $filters = []): LengthAwarePaginator
    {
        // Sengaja pakai OrderRepository langsung (bukan OrderService::list()),
        // karena OrderService::list() dipanggil dari OrderController::index()
        // yang membatasi hasil ke transaksi/sesi milik kasir yang login.
        // Transaction Log SELALU lintas kasir & lintas sesi - aman karena
        // akses ke sini sudah dijaga permission:report.view (khusus owner)
        // di routes/api_v1.php.
        return $this->orderRepository->paginate($storeId, $perPage, $filters);
    }

    public function listCashiers(int $storeId): Collection
    {
        return $this->orderRepository->listCashiers($storeId);
    }

    public function refund(User $actor, int $orderId, ?string $reason = null): Order
    {
        $order = $this->orderRepository->findById($orderId, $actor->store_id);

        if (! $order) {
            throw new ModelNotFoundException();
        }

        // Sengaja TIDAK menulis ulang logic refund (panggil gateway, validasi
        // status/payment_method, idempotency guard, activity log) di sini -
        // semua itu sudah ada dan sudah diuji di OrderService::refund().
        // Class ini murni delegasi, supaya tidak ada dua jalur refund yang
        // independen dan berpotensi berbeda perilaku seiring waktu.
        return $this->orderService->refund($order, $actor, $reason);
    }
}