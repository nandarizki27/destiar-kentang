<?php

namespace App\Services\Payment\Contracts;

use App\Models\Order;

/**
 * Kontrak untuk komunikasi dengan payment gateway apapun.
 *
 * OrderService dan PaymentService bergantung pada interface ini,
 * bukan pada MidtransGateway secara langsung. Menambah gateway baru
 * (misal Xendit) cukup membuat class baru yang implement interface ini,
 * lalu ganti binding di service provider - tanpa menyentuh business logic.
 */
interface PaymentGatewayInterface
{
    /**
     * Membuat charge QRIS untuk sebuah order.
     *
     * @return array{gateway_ref_id: string, qr_string: ?string, qr_url: ?string, raw_response: array, expired_at: ?\DateTimeInterface}
     */
    public function chargeQris(Order $order): array;

    /**
     * Memverifikasi bahwa payload webhook benar-benar berasal dari gateway ini
     * (bukan spoofing), berdasarkan signature yang dikirim gateway.
     */
    public function verifySignature(array $payload): bool;

    /**
     * Menerjemahkan status mentah dari gateway menjadi status standar
     * yang dipahami sistem kita: 'paid' | 'pending' | 'failed' | 'expired' | 'refunded'.
     */
    public function normalizeStatus(array $payload): string;

    /**
     * Nama gateway, dipakai untuk menandai kolom "gateway" di tabel payments.
     */
    public function name(): string;

    /**
     * Melakukan refund PENUH (bukan sebagian) untuk sebuah order yang
     * status pembayarannya sudah Settlement/paid di sisi gateway. Dipanggil
     * saat owner menekan tombol "Refund" - jadi ini inisiasi refund dari
     * sisi kita, bukan menunggu webhook.
     *
     * @return array{transaction_status: string, refund_amount: ?string, raw_response: array}
     *
     * @throws \App\Exceptions\PaymentGatewayException kalau permintaan refund ditolak gateway
     */
    public function refund(Order $order, ?string $reason = null): array;
}