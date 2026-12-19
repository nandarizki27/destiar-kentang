<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\Product\StoreProductRequest;
use App\Http\Requests\Product\UpdateProductRequest;
use App\Http\Resources\ProductResource;
use App\Services\Product\ProductServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * @tags Product
 */
class ProductController extends Controller
{
    public function __construct(
        private readonly ProductServiceInterface $productService,
    ) {
    }

    public function index(Request $request): JsonResponse
    {
        $perPage = min(
            (int) $request->integer('per_page', config('pos.pagination.default_per_page')),
            config('pos.pagination.max_per_page'),
        );

        $products = $this->productService->list(
            storeId: $request->user()->store_id,
            perPage: $perPage,
            categoryId: $request->integer('category_id') ?: null,
            search: $request->string('search')->value() ?: null,
        );

        return response()->json([
            'message' => 'Berhasil mengambil daftar produk.',
            'data' => ProductResource::collection($products),
            'meta' => [
                'current_page' => $products->currentPage(),
                'last_page' => $products->lastPage(),
                'total' => $products->total(),
            ],
        ]);
    }

    public function store(StoreProductRequest $request): JsonResponse
    {
        $product = $this->productService->create(
            actor: $request->user(),
            data: $request->validated(),
            image: $request->file('image'),
        );

        return response()->json([
            'message' => 'Produk berhasil dibuat.',
            'data' => new ProductResource($product),
        ], 201);
    }

    public function show(Request $request, int $product): JsonResponse
    {
        $result = $this->productService->find($product, $request->user()->store_id);

        return response()->json([
            'message' => 'Berhasil mengambil detail produk.',
            'data' => new ProductResource($result),
        ]);
    }

    public function update(UpdateProductRequest $request, int $product): JsonResponse
    {
        $result = $this->productService->update(
            actor: $request->user(),
            id: $product,
            data: $request->validated(),
            image: $request->file('image'),
        );

        return response()->json([
            'message' => 'Produk berhasil diperbarui.',
            'data' => new ProductResource($result),
        ]);
    }

    public function destroy(Request $request, int $product): JsonResponse
    {
        $this->productService->delete($request->user(), $product);

        return response()->json([
            'message' => 'Produk berhasil dihapus.',
        ]);
    }
}
