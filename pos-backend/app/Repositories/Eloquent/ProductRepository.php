<?php

namespace App\Repositories\Eloquent;

use App\Models\Product;
use App\Repositories\Contracts\ProductRepositoryInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

class ProductRepository implements ProductRepositoryInterface
{
    public function paginate(int $storeId, int $perPage, ?int $categoryId = null, ?string $search = null): LengthAwarePaginator
    {
        return Product::query()
            ->with(['category:id,name', 'stock']) // eager load, cegah N+1
            ->where('store_id', $storeId)
            ->when($categoryId, fn ($query) => $query->where('category_id', $categoryId))
            ->when($search, fn ($query) => $query->where(function ($q) use ($search) {
                $q->where('name', 'like', "%{$search}%")
                    ->orWhere('sku', 'like', "%{$search}%");
            }))
            ->orderBy('name')
            ->paginate($perPage);
    }

    public function findById(int $id, int $storeId): ?Product
    {
        return Product::with(['category:id,name', 'stock'])
            ->where('store_id', $storeId)
            ->find($id);
    }

    public function create(array $data): Product
    {
        return Product::create($data);
    }

    public function update(Product $product, array $data): Product
    {
        $product->update($data);

        return $product->fresh(['category:id,name', 'stock']);
    }

    public function delete(Product $product): void
    {
        $product->delete();
    }
}
