<?php

namespace App\Repositories\Eloquent;

use App\Models\Promotion;
use App\Repositories\Contracts\PromotionRepositoryInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Support\Collection;

class PromotionRepository implements PromotionRepositoryInterface
{
    public function paginate(int $storeId, int $perPage): LengthAwarePaginator
    {
        return Promotion::where('store_id', $storeId)
            ->with('products:id,name')
            ->latest()
            ->paginate($perPage);
    }

    public function findById(int $id, int $storeId): ?Promotion
    {
        return Promotion::where('store_id', $storeId)
            ->with('products:id,name')
            ->find($id);
    }

    public function activeToday(int $storeId): Collection
    {
        $today = now()->toDateString();

        return Promotion::where('store_id', $storeId)
            ->where('is_active', true)
            ->whereDate('start_date', '<=', $today)
            ->whereDate('end_date', '>=', $today)
            ->with('products:id,name') // Disamakan agar name tidak null di PromotionResource
            ->get();
    }

    public function create(array $data, array $productIds = []): Promotion
    {
        $promotion = Promotion::create($data);

        if ($data['scope'] === 'product' && ! empty($productIds)) {
            $promotion->products()->sync($productIds);
        }

        return $promotion->fresh('products:id,name');
    }

    public function update(Promotion $promotion, array $data, ?array $productIds = null): Promotion
    {
        $promotion->update($data);

        // Jika scope diubah ke 'order', kosongkan relasi produk lama
        if (isset($data['scope']) && $data['scope'] === 'order') {
            $promotion->products()->sync([]);
        } elseif ($productIds !== null) {
            $promotion->products()->sync($productIds);
        }

        return $promotion->fresh('products:id,name');
    }

    public function delete(Promotion $promotion): void
    {
        $promotion->delete();
    }
}