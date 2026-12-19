<?php

namespace App\Services\Transaction;

use App\Models\Order;
use App\Models\User;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Support\Collection;

interface TransactionLogServiceInterface
{
    /**
     * Daftar SEMUA transaksi milik store (lintas kasir, lintas sesi, semua
     * payment_method & status) - beda dari OrderService::list() yang
     * dipakai kasir (dibatasi ke transaksi/sesi sendiri). Endpoint ini
     * khusus owner (dijaga permission report.view di route).
     */
    public function list(int $storeId, int $perPage, array $filters = []): LengthAwarePaginator;

    /**
     * Daftar kasir yang pernah bertransaksi di store ini - dipakai untuk
     * dropdown filter "Semua Kasir" di layar Log Transaksi.
     *
     * @return Collection<int, User>
     */
    public function listCashiers(int $storeId): Collection;

    /**
     * Refund PENUH untuk order QRIS yang sudah "paid".
     *
     * @throws \Illuminate\Database\Eloquent\ModelNotFoundException kalau order tidak ditemukan di store ini
     * @throws \App\Exceptions\OrderNotRefundableException kalau order tidak memenuhi syarat direfund
     * @throws \App\Exceptions\PaymentGatewayException kalau gateway menolak permintaan refund
     */
    public function refund(User $actor, int $orderId, ?string $reason = null): Order;
}