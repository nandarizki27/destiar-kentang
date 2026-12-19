<?php

namespace App\Http\Resources;

use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

class PaymentResource extends JsonResource
{
    public function toArray(Request $request): array
    {
        return [
            'gateway' => $this->gateway,
            'status' => $this->status,
            'qr_url' => $this->qr_url,
            'qr_string' => $this->qr_string,
            'expired_at' => $this->expired_at?->toIso8601String(),
        ];
    }
}
