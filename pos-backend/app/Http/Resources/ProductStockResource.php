<?php

namespace App\Http\Resources;

use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

class ProductStockResource extends JsonResource
{
    public function toArray(Request $request): array
    {
        return [
            'quantity' => $this->quantity,
            'min_stock_alert' => $this->min_stock_alert,
            'is_low_stock' => $this->isLowStock(),
        ];
    }
}
