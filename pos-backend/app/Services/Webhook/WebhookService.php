<?php

namespace App\Services\Webhook;

use App\Exceptions\InvalidWebhookSignatureException;
use App\Repositories\Contracts\OrderRepositoryInterface;
use App\Repositories\Contracts\PaymentRepositoryInterface;
use App\Services\Order\OrderServiceInterface;
use App\Services\Payment\PaymentServiceInterface;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;

class WebhookService implements WebhookServiceInterface
{
    public function __construct(
        private readonly PaymentServiceInterface $paymentService,
        private readonly OrderServiceInterface $orderService,
        private readonly OrderRepositoryInterface $orderRepository,
        private readonly PaymentRepositoryInterface $paymentRepository,
    ) {
    }

    public function handleMidtransNotification(array $payload): void
    {
        if (! $this->paymentService->verifySignature($payload)) {
            Log::warning('Midtrans webhook signature tidak valid', ['payload' => $payload]);

            throw new InvalidWebhookSignatureException();
        }

        $order = $this->orderRepository->findByOrderNumber($payload['order_id'] ?? '');

        if (! $order) {
            Log::warning('Midtrans webhook: order tidak ditemukan', ['order_id' => $payload['order_id'] ?? null]);

            return;
        }

        $payment = $this->paymentRepository->findLatestByOrderId($order->id);

        if (! $payment) {
            Log::warning('Midtrans webhook: payment record tidak ditemukan', ['order_number' => $order->order_number]);

            return;
        }

        $trulyFinalStatuses = ['failed', 'expired', 'refunded'];

        if (in_array($payment->status, $trulyFinalStatuses, true)) {
            Log::info('Midtrans webhook diabaikan (payment sudah dalam status final)', [
                'order_number' => $order->order_number,
                'current_status' => $payment->status,
            ]);

            return;
        }

        $normalizedStatus = $this->paymentService->normalizeStatus($payload);

        if ($payment->status === $normalizedStatus) {
            Log::info('Midtrans webhook diabaikan (status sama dengan sebelumnya)', [
                'order_number' => $order->order_number,
                'status' => $normalizedStatus,
            ]);

            return;
        }

        $this->paymentService->recordWebhookResult($payment, $payload, $normalizedStatus);

        match ($normalizedStatus) {
            'paid' => $this->handlePaidOrder($order),
            'failed', 'expired' => $this->orderService->markAsCancelled($order),
            'refunded' => $this->orderService->markAsRefunded($order),
            default => null,
        };
    }

    /**
     * Menangani aksi ketika pesanan berhasil dibayar (paid)
     */
    private function handlePaidOrder($order): void
    {
        // 1. Konfirmasi pembayaran via order service
        $this->orderService->confirmPayment($order);

        // 2. Generate Nomor Antrean Harian jika belum ada
        if (empty($order->queue_number)) {
            $today = now()->toDateString();
            $lastQueue = \App\Models\Order::where('store_id', $order->store_id)
                ->whereDate('created_at', $today)
                ->max('queue_number') ?? 0;

            $queueNumber = $lastQueue + 1;

            $order->update([
                'queue_number' => $queueNumber,
            ]);
        } else {
            $queueNumber = $order->queue_number;
        }

        // 3. JIKA PESANAN BERASAL DARI WHATSAPP, KIRIM STRUK WA & MASUKKAN KE ANTREAN BANNER POS
        if ($order->order_source === 'whatsapp') {
            if (!empty($order->customer_phone)) {
                $this->sendWhatsAppReceiptAndQueue($order->load(['items', 'store']), $queueNumber);
            }

            // Simpan ID order ke Cache agar layar POS Flutter dapat menampilkan banner "Pembayaran Berhasil!"
            $cacheKey = "pos_wa_paid_orders_store_{$order->store_id}";
            $pendingBannerIds = \Illuminate\Support\Facades\Cache::get($cacheKey, []);
            if (!in_array($order->id, $pendingBannerIds, true)) {
                $pendingBannerIds[] = $order->id;
                \Illuminate\Support\Facades\Cache::put($cacheKey, $pendingBannerIds, now()->addMinutes(15));
            }
        }
    }

    /**
     * Mengirimkan pesan konfirmasi lunas, nomor antrean, dan struk ke WhatsApp Pelanggan
     */
    private function sendWhatsAppReceiptAndQueue($order, int $queueNumber): void
    {
        $token = '';
        if (file_exists(base_path('.env'))) {
            $envContent = file_get_contents(base_path('.env'));
            if (preg_match('/^FONNTE_TOKEN=(.*)$/m', $envContent, $matches)) {
                $token = trim($matches[1], " \t\n\r\0\x0B\"'");
            }
        }

        if (empty($token)) {
            $token = trim((string) env('FONNTE_TOKEN', ''));
        }

        $itemLines = "";
        foreach ($order->items as $item) {
            $itemLines .= "- {$item->product_name} x{$item->quantity}: Rp " . number_format($item->subtotal, 0, ',', '.') . "\n";
        }

        $message = "✅ *PEMBAYARAN BERHASIL (LUNAS)*\n\n"
            . "Terima kasih! Pesanan Anda di *{$order->store->name}* telah dikonfirmasi.\n\n"
            . "🔢 Nomor Antrean Anda:\n*#{$queueNumber}*\n\n"
            . "📄 *STRUK PEMBAYARAN*\n"
            . "No. Order: {$order->order_number}\n"
            . "------------------------\n"
            . $itemLines
            . "------------------------\n"
            . "*Total Dibayar: Rp " . number_format($order->total, 0, ',', '.') . "*\n\n"
            . "Silakan tunjukkan pesan/nomor antrean ini kepada kasir saat mengambil pesanan Anda. Selamat menikmati! 🍟";

        try {
            Http::withoutVerifying()
                ->withHeaders(['Authorization' => $token])
                ->post('https://api.fonnte.com/send', [
                    'target' => $order->customer_phone,
                    'message' => $message,
                ]);
        } catch (\Exception $e) {
            Log::error('Gagal mengirim WhatsApp Struk & Antrean: ' . $e->getMessage());
        }
    }
}