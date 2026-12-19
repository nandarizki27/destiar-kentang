<?php

namespace App\Events;

use App\Models\CashierSession;
use Illuminate\Broadcasting\InteractsWithSockets;
use Illuminate\Broadcasting\PrivateChannel;
use Illuminate\Contracts\Broadcasting\ShouldBroadcast;
use Illuminate\Foundation\Events\Dispatchable;
use Illuminate\Queue\SerializesModels;

class CashierSessionStatusChanged implements ShouldBroadcast
{
    use Dispatchable, InteractsWithSockets, SerializesModels;

    public function __construct(
        public readonly CashierSession $session,
    ) {
    }

    public function broadcastOn(): array
    {
        return [new PrivateChannel("store.{$this->session->store_id}")];
    }

    public function broadcastAs(): string
    {
        return 'cashier-session.status-changed';
    }

    public function broadcastWith(): array
    {
        return [
            'session_id' => $this->session->id,
            'cashier_name' => $this->session->cashier?->name,
            'status' => $this->session->status,
            'opening_balance' => $this->session->opening_balance,
            'closing_balance' => $this->session->closing_balance,
            'difference' => $this->session->difference,
        ];
    }
}
