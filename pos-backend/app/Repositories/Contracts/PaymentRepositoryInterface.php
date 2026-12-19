<?php

namespace App\Repositories\Contracts;

use App\Models\Payment;

interface PaymentRepositoryInterface
{
    public function create(array $data): Payment;

    public function update(Payment $payment, array $data): Payment;

    public function findLatestByOrderId(int $orderId): ?Payment;

    public function findByGatewayRefId(string $gateway, string $gatewayRefId): ?Payment;
}
