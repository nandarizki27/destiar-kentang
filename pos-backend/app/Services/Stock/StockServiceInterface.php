<?php

namespace App\Services\Stock;

use App\Models\Product;
use App\Models\ProductStock;
use App\Models\User;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

interface StockServiceInterface
{
    public function createInitialStock(Product $product, int $initialQuantity): ProductStock;

    /**
     * @param  string  $type  'in' | 'out' | 'adjustment'
     * @param  string|null  $referenceType  Contoh: Order::class - dipakai untuk menautkan
     *                                       movement ini ke entitas lain (order penjualan, dll)
     */
    public function adjust(
        Product $product,
        string $type,
        int $quantity,
        ?string $note,
        User $actor,
        ?string $referenceType = null,
        ?int $referenceId = null,
    ): ProductStock;

    public function history(int $productId, int $perPage): LengthAwarePaginator;
}
