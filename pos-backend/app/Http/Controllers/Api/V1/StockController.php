<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\Stock\AdjustStockRequest;
use App\Http\Resources\ProductStockResource;
use App\Http\Resources\StockMovementResource;
use App\Services\Product\ProductServiceInterface;
use App\Services\Stock\StockServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * @tags Stock
 */
class StockController extends Controller
{
    public function __construct(
        private readonly StockServiceInterface $stockService,
        private readonly ProductServiceInterface $productService,
    ) {
    }

    public function adjust(AdjustStockRequest $request, int $product): JsonResponse
    {
        $productModel = $this->productService->find($product, $request->user()->store_id);

        $stock = $this->stockService->adjust(
            product: $productModel,
            type: $request->validated('type'),
            quantity: $request->validated('quantity'),
            note: $request->validated('note'),
            actor: $request->user(),
        );

        return response()->json([
            'message' => 'Stok berhasil diperbarui.',
            'data' => new ProductStockResource($stock),
        ]);
    }

    public function movements(Request $request, int $product): JsonResponse
    {
        // Pastikan produk memang milik store user ini sebelum menampilkan riwayat.
        $this->productService->find($product, $request->user()->store_id);

        $perPage = min(
            (int) $request->integer('per_page', config('pos.pagination.default_per_page')),
            config('pos.pagination.max_per_page'),
        );

        $movements = $this->stockService->history($product, $perPage);

        return response()->json([
            'message' => 'Berhasil mengambil riwayat stok.',
            'data' => StockMovementResource::collection($movements),
            'meta' => [
                'current_page' => $movements->currentPage(),
                'last_page' => $movements->lastPage(),
                'total' => $movements->total(),
            ],
        ]);
    }
}
