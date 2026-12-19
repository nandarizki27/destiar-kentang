<?php

namespace App\Services\Webhook;

interface WebhookServiceInterface
{
    /**
     * Memproses notifikasi webhook dari Midtrans: verifikasi signature,
     * cek idempotency, update data payment, lalu beri tahu OrderService
     * konsekuensi bisnisnya (paid -> kurangi stok, failed/expired -> cancel).
     */
    public function handleMidtransNotification(array $payload): void;
}
