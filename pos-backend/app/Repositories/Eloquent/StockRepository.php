<?php

namespace App\Repositories\Eloquent;

use App\Models\Product;
use App\Models\ProductStock;
use App\Models\StockMovement;
use App\Repositories\Contracts\StockRepositoryInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

class StockRepository implements StockRepositoryInterface
{
    public function lockForUpdate(int $productId): ?ProductStock
    {
        return ProductStock::where('product_id', $productId)->lockForUpdate()->first();
    }

    public function createInitial(Product $product, int $quantity, int $minStockAlert): ProductStock
    {
        return ProductStock::create([
            'product_id' => $product->id,
            'quantity' => $quantity,
            'min_stock_alert' => $minStockAlert,
        ]);
    }

    public function recordMovement(array $data): void
    {
        StockMovement::create($data);
    }

    public function movementHistory(int $productId, int $perPage): LengthAwarePaginator
    {
        return StockMovement::where('product_id', $productId)
            ->with('creator:id,name')
            ->latest()
            ->paginate($perPage);
    }
}
