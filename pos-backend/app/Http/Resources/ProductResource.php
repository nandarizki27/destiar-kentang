<?php

namespace App\Http\Resources;

use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

class ProductResource extends JsonResource
{
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'name' => $this->name,
            'sku' => $this->sku,
            'price' => $this->price,
            'cost_price' => $this->when(
                $request->user()?->hasRole('owner'), // harga modal/margin hanya boleh dilihat owner, bukan kasir
                $this->cost_price
            ),
            'image_url' => $this->image_url,
            'is_active' => $this->is_active,
            'category' => $this->whenLoaded('category', fn () => [
                'id' => $this->category->id,
                'name' => $this->category->name,
            ]),
            'stock' => $this->whenLoaded('stock', fn () => new ProductStockResource($this->stock)),
            'created_at' => $this->created_at?->toIso8601String(),
        ];
    }
}
