<?php

namespace App\Events;

use App\Models\Order;
use Illuminate\Broadcasting\Channel;
use Illuminate\Broadcasting\InteractsWithSockets;
use Illuminate\Broadcasting\PrivateChannel;
use Illuminate\Contracts\Broadcasting\ShouldBroadcast;
use Illuminate\Foundation\Events\Dispatchable;
use Illuminate\Queue\SerializesModels;

class OrderCreated implements ShouldBroadcast
{
    use Dispatchable, InteractsWithSockets, SerializesModels;

    public function __construct(
        public readonly Order $order,
    ) {
    }

    /**
     * Broadcast ke channel privat per-store, supaya owner toko A tidak
     * menerima notifikasi transaksi milik toko B (penting untuk kesiapan
     * multi-tenant SaaS di M9).
     */
    public function broadcastOn(): array
    {
        return [new PrivateChannel("store.{$this->order->store_id}")];
    }

    public function broadcastAs(): string
    {
        return 'order.created';
    }

    /**
     * Payload broadcast sengaja diringkas (bukan seluruh model Order),
     * hanya info yang relevan untuk update UI dashboard secara realtime.
     * cost_price dan data sensitif lain TIDAK disertakan.
     */
    public function broadcastWith(): array
    {
        return [
            'order_id' => $this->order->id,
            'order_number' => $this->order->order_number,
            'total' => $this->order->total,
            'payment_method' => $this->order->payment_method,
            'status' => $this->order->status,
            'cashier_name' => $this->order->cashier?->name,
            'created_at' => $this->order->created_at?->toIso8601String(),
        ];
    }
}
