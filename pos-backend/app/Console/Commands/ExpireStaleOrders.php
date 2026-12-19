<?php

namespace App\Console\Commands;

use App\Models\Order;
use App\Services\Order\OrderServiceInterface;
use App\Services\Payment\Contracts\PaymentGatewayInterface;
use Illuminate\Console\Command;
use Throwable;

/**
 * Menandai order QRIS yang statusnya masih "pending" tapi sudah lewat waktu
 * expired-nya (kolom payments.expired_at, disimpan lokal dari respons
 * charge Midtrans) sebagai "cancelled".
 *
 * Sebelum cancel lokal, command ini AKTIF memanggil Expire Transaction API
 * Midtrans (POST /v2/{order_id}/expire) supaya status di sisi mereka ikut
 * disinkronkan - ini sesuai rekomendasi resmi dari Midtrans Support (per
 * tiket dukungan tanggal 22 Sep 2026) untuk kasus di mana status expire
 * mereka tidak selalu berubah tepat waktu secara otomatis, terutama di
 * Sandbox.
 *
 * Panggilan ke Midtrans dibungkus try/catch - kalau gagal (network error,
 * atau Midtrans menolak karena transaksi sudah final di sisi mereka),
 * order TETAP ditandai cancelled di sistem kita. Command ini sengaja
 * TIDAK bergantung pada keberhasilan panggilan Midtrans sama sekali -
 * itulah tujuan utamanya (independen dari ketidakpastian Midtrans).
 */
class ExpireStaleOrders extends Command
{
    protected $signature = 'orders:expire-stale';

    protected $description = 'Expire transaksi di Midtrans + tandai order QRIS pending yang sudah lewat waktu expired sebagai cancelled';

    public function __construct(
        private readonly OrderServiceInterface $orderService,
        private readonly PaymentGatewayInterface $gateway,
    ) {
        parent::__construct();
    }

    public function handle(): int
    {
        $orders = Order::where('status', 'pending')
            ->where('payment_method', 'qris')
            ->whereHas('payments', function ($query) {
                $query->where('status', 'pending')->where('expired_at', '<', now());
            })
            ->get();

        foreach ($orders as $order) {
            try {
                $this->gateway->expire($order);
            } catch (Throwable $e) {
                $this->warn("Gagal memanggil Expire API Midtrans untuk #{$order->order_number}: {$e->getMessage()}");
            }

            $this->orderService->markAsCancelled($order);
            $this->info("Order #{$order->order_number} ditandai cancelled (expired).");
        }

        $this->info("Selesai. {$orders->count()} order di-cancel.");

        return self::SUCCESS;
    }
}