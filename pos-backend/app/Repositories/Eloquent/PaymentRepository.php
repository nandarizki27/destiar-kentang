<?php

namespace App\Repositories\Eloquent;

use App\Models\Payment;
use App\Repositories\Contracts\PaymentRepositoryInterface;

class PaymentRepository implements PaymentRepositoryInterface
{
    public function create(array $data): Payment
    {
        return Payment::create($data);
    }

    public function update(Payment $payment, array $data): Payment
    {
        $payment->update($data);

        return $payment->fresh();
    }

    public function findLatestByOrderId(int $orderId): ?Payment
    {
        return Payment::where('order_id', $orderId)->latest()->first();
    }

    public function findByGatewayRefId(string $gateway, string $gatewayRefId): ?Payment
    {
        return Payment::where('gateway', $gateway)->where('gateway_ref_id', $gatewayRefId)->first();
    }
}
