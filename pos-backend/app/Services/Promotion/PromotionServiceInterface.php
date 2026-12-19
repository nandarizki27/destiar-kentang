<?php

namespace App\Services\Promotion;

use App\Models\Promotion;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Support\Collection;

interface PromotionServiceInterface
{
    public function list(int $storeId, int $perPage): LengthAwarePaginator;

    public function find(int $id, int $storeId): Promotion;

    public function activeToday(int $storeId): Collection;

    public function create(int $storeId, array $data): Promotion;

    public function update(int $id, int $storeId, array $data): Promotion;

    public function delete(int $id, int $storeId): void;

    /**
     * Menghitung nominal diskon untuk sebuah order berdasarkan promo yang dipilih.
     * Melempar PromotionNotApplicableException kalau promo tidak valid dipakai
     * (expired, nonaktif, syarat minimum belum terpenuhi, dll).
     *
     * @param  array<int, array{product_id: int, quantity: int, subtotal: int}>  $resolvedItems
     */
    public function calculateDiscount(Promotion $promotion, int $subtotal, array $resolvedItems): int;
}
