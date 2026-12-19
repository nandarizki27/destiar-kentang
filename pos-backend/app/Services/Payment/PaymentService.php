<?php

namespace App\Services\Payment;

use App\Exceptions\PaymentGatewayException;
use App\Models\Order;
use App\Models\Payment;
use App\Repositories\Contracts\PaymentRepositoryInterface;
use App\Services\Payment\Contracts\PaymentGatewayInterface;

class PaymentService implements PaymentServiceInterface
{
    public function __construct(
        private readonly PaymentGatewayInterface $gateway,
        private readonly PaymentRepositoryInterface $paymentRepository,
    ) {
    }

    public function createQrisPayment(Order $order): Payment
    {
        // Panggilan ke gateway (network call) sengaja dilakukan di sini,
        // DI LUAR DB transaction milik OrderService::checkout() - lihat
        // catatan desain di README M4.
        $result = $this->gateway->chargeQris($order);

        return $this->paymentRepository->create([
            'order_id' => $order->id,
            'gateway' => $this->gateway->name(),
            'gateway_ref_id' => $result['gateway_ref_id'],
            'status' => 'pending',
            'amount' => $order->total,
            'qr_string' => $result['qr_string'],
            'qr_url' => $result['qr_url'],
            'raw_response' => $result['raw_response'],
            'expired_at' => $result['expired_at'],
        ]);
    }

    public function verifySignature(array $payload): bool
    {
        return $this->gateway->verifySignature($payload);
    }

    public function normalizeStatus(array $payload): string
    {
        return $this->gateway->normalizeStatus($payload);
    }

    public function recordWebhookResult(Payment $payment, array $payload, string $status): Payment
    {
        return $this->paymentRepository->update($payment, [
            'status' => $status,
            'raw_response' => $payload,
            'paid_at' => $status === 'paid' ? now() : $payment->paid_at,
        ]);
    }

    public function refundPayment(Order $order, ?string $reason = null): Payment
    {
        $payment = $this->paymentRepository->findLatestByOrderId($order->id);

        if (! $payment) {
            throw new PaymentGatewayException(
                $this->gateway->name(),
                'Data pembayaran untuk order ini tidak ditemukan.'
            );
        }

        $result = $this->gateway->refund($order, $reason);

        // Pakai normalizeStatus() yang sama dipakai WebhookService, supaya
        // mapping 'refund'/'partial_refund' -> 'refunded' konsisten di kedua
        // jalur (refund via webhook Midtrans, maupun refund yang di-trigger
        // langsung dari tombol owner di sini).
        $normalizedStatus = $this->normalizeStatus(['transaction_status' => $result['transaction_status']]);

        return $this->paymentRepository->update($payment, [
            'status' => $normalizedStatus,
            'raw_response' => $result['raw_response'],
        ]);
    }

    public function cancelPayment(Order $order): Payment
    {
        $payment = $this->paymentRepository->findLatestByOrderId($order->id);

        if (! $payment) {
            throw new PaymentGatewayException(
                $this->gateway->name(),
                'Data pembayaran untuk order ini tidak ditemukan.'
            );
        }

        $result = $this->gateway->cancel($order);

        $normalizedStatus = $this->normalizeStatus(['transaction_status' => $result['transaction_status'] ?? 'cancel']);

        return $this->paymentRepository->update($payment, [
            'status' => $normalizedStatus,
            'raw_response' => $result['raw_response'] ?? $result,
        ]);
    }
}