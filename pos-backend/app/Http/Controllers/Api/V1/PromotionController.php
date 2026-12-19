<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\Promotion\StorePromotionRequest;
use App\Http\Requests\Promotion\UpdatePromotionRequest;
use App\Http\Resources\PromotionResource;
use App\Services\Promotion\PromotionServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * @tags Promotion
 */
class PromotionController extends Controller
{
    public function __construct(
        private readonly PromotionServiceInterface $promotionService,
    ) {
    }

    public function index(Request $request): JsonResponse
    {
        $perPage = min(
            (int) $request->integer('per_page', config('pos.pagination.default_per_page')),
            config('pos.pagination.max_per_page'),
        );

        $promotions = $this->promotionService->list($request->user()->store_id, $perPage);

        return response()->json([
            'message' => 'Berhasil mengambil daftar promo.',
            'data' => PromotionResource::collection($promotions),
            'meta' => [
                'current_page' => $promotions->currentPage(),
                'last_page' => $promotions->lastPage(),
                'total' => $promotions->total(),
            ],
        ]);
    }

    /**
     * Daftar promo yang aktif HARI INI - dipakai kasir untuk memilih promo
     * saat checkout (bukan endpoint index yang menampilkan semua promo
     * termasuk yang sudah expired/nonaktif, itu khusus manajemen oleh owner).
     */
    public function active(Request $request): JsonResponse
    {
        $promotions = $this->promotionService->activeToday($request->user()->store_id);

        return response()->json([
            'message' => 'Berhasil mengambil promo aktif hari ini.',
            'data' => PromotionResource::collection($promotions),
        ]);
    }

    public function store(StorePromotionRequest $request): JsonResponse
    {
        $promotion = $this->promotionService->create($request->user()->store_id, $request->validated());

        return response()->json([
            'message' => 'Promo berhasil dibuat.',
            'data' => new PromotionResource($promotion),
        ], 201);
    }

    public function show(Request $request, int $promotion): JsonResponse
    {
        $result = $this->promotionService->find($promotion, $request->user()->store_id);

        return response()->json([
            'message' => 'Berhasil mengambil detail promo.',
            'data' => new PromotionResource($result),
        ]);
    }

    public function update(UpdatePromotionRequest $request, int $promotion): JsonResponse
    {
        $result = $this->promotionService->update($promotion, $request->user()->store_id, $request->validated());

        return response()->json([
            'message' => 'Promo berhasil diperbarui.',
            'data' => new PromotionResource($result),
        ]);
    }

    public function destroy(Request $request, int $promotion): JsonResponse
    {
        $this->promotionService->delete($promotion, $request->user()->store_id);

        return response()->json([
            'message' => 'Promo berhasil dihapus.',
        ]);
    }
}
