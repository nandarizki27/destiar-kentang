<?php

namespace App\Services\Promotion;

use App\Exceptions\PromotionNotApplicableException;
use App\Models\Promotion;
use App\Repositories\Contracts\PromotionRepositoryInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\ModelNotFoundException;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\Cache;

class PromotionService implements PromotionServiceInterface
{
    /**
     * TTL singkat (bukan sampai akhir hari) - promo bisa saja dinonaktifkan
     * mendadak oleh owner di tengah hari, jadi cache tidak boleh terlalu awet.
     */
    private const CACHE_TTL_SECONDS = 300;

    public function __construct(
        private readonly PromotionRepositoryInterface $promotionRepository,
    ) {
    }

    public function list(int $storeId, int $perPage): LengthAwarePaginator
    {
        return $this->promotionRepository->paginate($storeId, $perPage);
    }

    public function find(int $id, int $storeId): Promotion
    {
        $promotion = $this->promotionRepository->findById($id, $storeId);

        if (! $promotion) {
            throw new ModelNotFoundException();
        }

        return $promotion;
    }

    public function activeToday(int $storeId): Collection
    {
        // Dicek berulang kali tiap kasir buka layar checkout - kandidat
        // caching yang jelas karena data ini jarang berubah (cuma berubah
        // saat owner CRUD promo), tapi sering dibaca.
        return Cache::remember(
            $this->activeTodayCacheKey($storeId),
            self::CACHE_TTL_SECONDS,
            fn () => $this->promotionRepository->activeToday($storeId),
        );
    }

    public function create(int $storeId, array $data): Promotion
    {
        $productIds = $data['product_ids'] ?? [];
        unset($data['product_ids']);

        $data['store_id'] = $storeId;

        $promotion = $this->promotionRepository->create($data, $productIds);

        $this->forgetActiveTodayCache($storeId);

        return $promotion;
    }

    public function update(int $id, int $storeId, array $data): Promotion
    {
        $promotion = $this->find($id, $storeId);

        $productIds = array_key_exists('product_ids', $data) ? $data['product_ids'] : null;
        unset($data['product_ids']);

        $updated = $this->promotionRepository->update($promotion, $data, $productIds);

        $this->forgetActiveTodayCache($storeId);

        return $updated;
    }

    public function delete(int $id, int $storeId): void
    {
        $promotion = $this->find($id, $storeId);

        $this->promotionRepository->delete($promotion);

        $this->forgetActiveTodayCache($storeId);
    }

    public function calculateDiscount(Promotion $promotion, int $subtotal, array $resolvedItems): int
    {
        if (! $promotion->isCurrentlyActive()) {
            throw new PromotionNotApplicableException('promo sudah tidak aktif atau di luar periode berlaku.');
        }

        $eligibleSubtotal = $this->resolveEligibleSubtotal($promotion, $subtotal, $resolvedItems);

        if ($eligibleSubtotal <= 0) {
            throw new PromotionNotApplicableException('tidak ada produk di keranjang yang memenuhi syarat promo ini.');
        }

        // Jika scope product: cek syarat min_purchase dari total belanja produk promo saja.
        // Jika scope order: cek syarat min_purchase dari total belanja keseluruhan transaksi.
        $checkAmount = $promotion->scope === 'product' ? $eligibleSubtotal : $subtotal;

        if ($promotion->min_purchase && $checkAmount < $promotion->min_purchase) {
            $scopeText = $promotion->scope === 'product' ? 'produk promo' : 'transaksi';
            throw new PromotionNotApplicableException("minimal pembelian {$scopeText} Rp{$promotion->min_purchase} untuk memakai promo ini.");
        }

        $discount = $promotion->type === 'percentage'
            ? (int) round($eligibleSubtotal * $promotion->value / 100)
            : $promotion->value;

        if ($promotion->type === 'percentage' && $promotion->max_discount) {
            $discount = min($discount, $promotion->max_discount);
        }

        // Diskon tidak boleh melebihi bagian yang berlaku agar tidak menghasilkan angka negatif
        return min($discount, $eligibleSubtotal);
    }

    /**
     * @param  array<int, array{product_id: int, quantity: int, subtotal: int}>  $resolvedItems
     */
    private function resolveEligibleSubtotal(Promotion $promotion, int $subtotal, array $resolvedItems): int
    {
        if ($promotion->scope === 'order') {
            return $subtotal;
        }

        // scope === 'product': hanya subtotal dari item yang produknya
        // terdaftar di promotion_products yang dihitung.
        $eligibleProductIds = $promotion->products->pluck('id')->toArray();

        return collect($resolvedItems)
            ->filter(fn ($item) => in_array($item['product_id'], $eligibleProductIds, true))
            ->sum('subtotal');
    }

    private function activeTodayCacheKey(int $storeId): string
    {
        return "promotions:active:{$storeId}:".now()->toDateString();
    }

    private function forgetActiveTodayCache(int $storeId): void
    {
        Cache::forget($this->activeTodayCacheKey($storeId));
    }
}
