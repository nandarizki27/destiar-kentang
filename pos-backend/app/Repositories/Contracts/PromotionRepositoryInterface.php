<?php

namespace App\Repositories\Contracts;

use App\Models\Promotion;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Support\Collection;

interface PromotionRepositoryInterface
{
    public function paginate(int $storeId, int $perPage): LengthAwarePaginator;

    public function findById(int $id, int $storeId): ?Promotion;

    /**
     * Daftar promo yang sedang aktif hari ini - dipakai kasir saat checkout.
     */
    public function activeToday(int $storeId): Collection;

    public function create(array $data, array $productIds = []): Promotion;

    public function update(Promotion $promotion, array $data, ?array $productIds = null): Promotion;

    public function delete(Promotion $promotion): void;
}
