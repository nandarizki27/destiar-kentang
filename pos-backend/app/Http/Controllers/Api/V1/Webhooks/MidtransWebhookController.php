<?php

namespace App\Http\Controllers\Api\V1\Webhooks;

use App\Http\Controllers\Api\V1\BotCustomerController;
use App\Http\Controllers\Controller;
use App\Models\Order;
use App\Services\Webhook\WebhookServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class MidtransWebhookController extends Controller
{
    public function __construct(
        private readonly WebhookServiceInterface $webhookService,
    ) {
    }

    public function handle(Request $request): JsonResponse
    {
        $payload = $request->all();
        $orderId = (string) ($payload['order_id'] ?? '');

        // Cek apakah notifikasi Midtrans ini berasal dari pesanan WhatsApp Bot (WA-...)
        $isWhatsAppOrder = str_starts_with($orderId, 'WA-');
        if (!$isWhatsAppOrder && $orderId !== '') {
            $order = Order::where('order_number', $orderId)->first();
            $isWhatsAppOrder = $order && $order->order_source === 'whatsapp';
        }

        if ($isWhatsAppOrder) {
            // Tangani langsung di BotCustomerController agar HANYA mengirim 1 pesan:
            // "PEMBAYARAN BERHASIL (STRUK ORDER)"
            app(BotCustomerController::class)->handleMidtransWebhook($payload);

            return response()->json(['message' => 'Notifikasi WhatsApp order diterima.']);
        }

        // Untuk transaksi kasir reguler (INV-...), tetap gunakan WebhookService bawaan
        $this->webhookService->handleMidtransNotification($payload);

        return response()->json(['message' => 'Notifikasi diterima.']);
    }
}