<?php

namespace App\Services\Order;

use App\Models\Order;
use App\Models\User;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

interface OrderServiceInterface
{
    /**
     * @param  array<int, array{product_id: int, quantity: int}>  $items
     */
    public function checkout(
        User $cashier,
        array $items,
        string $paymentMethod,
        ?int $paidAmount,
        ?int $promotionId = null,
    ): Order;

    public function find(int $id, int $storeId): Order;

    public function list(int $storeId, int $perPage, array $filters = []): LengthAwarePaginator;

    /**
     * Dipanggil oleh WebhookService ketika payment gateway mengonfirmasi
     * pembayaran QRIS berhasil. Mengurangi stok (yang belum dikurangi saat
     * order dibuat) dan menandai order sebagai "paid".
     */
    public function confirmPayment(Order $order): Order;

    /**
     * Dipanggil ketika pembayaran QRIS gagal/expired/kadaluarsa,
     * atau ketika permintaan charge ke gateway gagal setelah order dibuat.
     */
    public function markAsCancelled(Order $order): Order;

    /**
     * Dipanggil oleh WebhookService ketika payment gateway mengirim notifikasi
     * refund (transaction_status: refund/partial_refund) untuk order yang
     * sebelumnya sudah "paid". Menandai order sebagai "refunded" dan
     * menyimpan alasan refund (kalau ada) + waktu refund.
     *
     * Sengaja TIDAK mengembalikan stok secara otomatis di sini - refund
     * Midtrans berarti uang dikembalikan ke customer, bukan berarti barang
     * pasti dikembalikan juga. Kalau barangnya memang dikembalikan, owner
     * mengembalikan stok secara manual lewat fitur stock adjustment.
     */
    public function markAsRefunded(Order $order, ?string $reason = null): Order;

    /**
     * Dipanggil saat OWNER menekan tombol "Refund" (di layar detail
     * transaksi maupun Log Transaksi) - inisiasi refund PENUH untuk order
     * yang sudah "paid", metode bayar apapun (cash atau qris):
     * - QRIS: memanggil Refund API Midtrans langsung (bukan menunggu webhook).
     * - Cash: tidak ada panggilan API - cuma menandai status, dengan asumsi
     *   uang tunai sudah dikembalikan secara fisik oleh kasir/owner.
     *
     * @throws \App\Exceptions\OrderNotRefundableException kalau order tidak memenuhi syarat direfund
     * @throws \App\Exceptions\PaymentGatewayException kalau gateway menolak permintaan refund (khusus QRIS)
     */
    public function refund(Order $order, User $actor, ?string $reason = null): Order;

    public function cancel(Order $order): array;
}