<?php

namespace App\Notifications;

use App\Models\Product;
use Illuminate\Bus\Queueable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Notifications\Notification;

class LowStockNotification extends Notification implements ShouldQueue
{
    use Queueable;

    public function __construct(
        private readonly Product $product,
        private readonly int $currentQuantity,
    ) {
    }

    /**
     * Hanya via "database" (persisten, muncul di /notifications, bisa ditandai
     * dibaca) - BUKAN "broadcast", karena notifikasi realtime untuk order/sesi
     * kasir sudah ditangani terpisah lewat Event class sejak M5. Memisahkan
     * keduanya menghindari 2 mekanisme berbeda saling tumpang tindih untuk
     * tujuan yang sama.
     */
    public function via($notifiable): array
    {
        return ['database'];
    }

    public function toArray($notifiable): array
    {
        return [
            'type' => 'low_stock',
            'title' => 'Stok menipis',
            'message' => "Stok \"{$this->product->name}\" tersisa {$this->currentQuantity} unit.",
            'product_id' => $this->product->id,
            'product_name' => $this->product->name,
            'current_quantity' => $this->currentQuantity,
        ];
    }
}
