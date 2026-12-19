<?php

namespace App\Repositories\Contracts;

use App\Models\Product;
use App\Models\ProductStock;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

interface StockRepositoryInterface
{
    /**
     * Mengambil baris product_stocks dengan row lock (SELECT ... FOR UPDATE).
     * WAJIB dipanggil di dalam DB::transaction() untuk mencegah race condition
     * saat 2 request mengubah stok produk yang sama secara bersamaan.
     */
    public function lockForUpdate(int $productId): ?ProductStock;

    public function createInitial(Product $product, int $quantity, int $minStockAlert): ProductStock;

    public function recordMovement(array $data): void;

    public function movementHistory(int $productId, int $perPage): LengthAwarePaginator;
}
