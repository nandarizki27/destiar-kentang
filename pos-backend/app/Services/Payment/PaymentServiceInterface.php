<?php

namespace App\Services\Payment;

use App\Models\Order;
use App\Models\Payment;

interface PaymentServiceInterface
{
    /**
     * Meminta QR code QRIS ke gateway untuk sebuah order, lalu menyimpan
     * hasilnya sebagai record Payment baru.
     */
    public function createQrisPayment(Order $order): Payment;

    public function verifySignature(array $payload): bool;

    public function normalizeStatus(array $payload): string;

    /**
     * Update record Payment berdasarkan payload webhook (raw response, status).
     */
    public function recordWebhookResult(Payment $payment, array $payload, string $status): Payment;

    /**
     * Memicu refund PENUH untuk order yang sudah "paid" via QRIS, memanggil
     * Refund API gateway secara langsung (bukan menunggu webhook). Dipanggil
     * dari OrderService::refund() saat owner menekan tombol "Refund".
     *
     * @throws \App\Exceptions\PaymentGatewayException kalau gateway menolak permintaan refund
     */
    public function refundPayment(Order $order, ?string $reason = null): Payment;

    public function cancelPayment(Order $order): Payment;
}