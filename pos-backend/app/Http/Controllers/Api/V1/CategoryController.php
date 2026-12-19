<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\Category\StoreCategoryRequest;
use App\Http\Requests\Category\UpdateCategoryRequest;
use App\Http\Resources\CategoryResource;
use App\Services\Category\CategoryServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use OpenApi\Attributes as OA;

/**
 * @tags Category
 */
class CategoryController extends Controller
{
    public function __construct(
        private readonly CategoryServiceInterface $categoryService,
    ) {
    }

    #[OA\Get(
        path: '/categories',
        summary: 'Daftar kategori (paginated)',
        security: [['sanctum' => []]],
        parameters: [
            new OA\Parameter(name: 'search', in: 'query', schema: new OA\Schema(type: 'string')),
            new OA\Parameter(name: 'per_page', in: 'query', schema: new OA\Schema(type: 'integer')),
        ],
        responses: [new OA\Response(response: 200, description: 'Berhasil')]
    )]
    public function index(Request $request): JsonResponse
    {
        $perPage = min(
            (int) $request->integer('per_page', config('pos.pagination.default_per_page')),
            config('pos.pagination.max_per_page'),
        );

        $categories = $this->categoryService->list(
            storeId: $request->user()->store_id,
            perPage: $perPage,
            search: $request->string('search')->value() ?: null,
        );

        return response()->json([
            'message' => 'Berhasil mengambil daftar kategori.',
            'data' => CategoryResource::collection($categories),
            'meta' => [
                'current_page' => $categories->currentPage(),
                'last_page' => $categories->lastPage(),
                'total' => $categories->total(),
            ],
        ]);
    }

    #[OA\Post(
        path: '/categories',
        summary: 'Membuat kategori baru',
        security: [['sanctum' => []]],
        requestBody: new OA\RequestBody(
            required: true,
            content: new OA\JsonContent(
                required: ['name'],
                properties: [new OA\Property(property: 'name', type: 'string', example: 'Cimol Original')]
            )
        ),
        responses: [
            new OA\Response(response: 201, description: 'Kategori berhasil dibuat'),
            new OA\Response(response: 422, description: 'Validasi gagal'),
        ]
    )]
    public function store(StoreCategoryRequest $request): JsonResponse
    {
        $category = $this->categoryService->create($request->user(), $request->validated());

        return response()->json([
            'message' => 'Kategori berhasil dibuat.',
            'data' => new CategoryResource($category),
        ], 201);
    }

    public function show(Request $request, int $category): JsonResponse
    {
        $result = $this->categoryService->find($category, $request->user()->store_id);

        return response()->json([
            'message' => 'Berhasil mengambil detail kategori.',
            'data' => new CategoryResource($result),
        ]);
    }

    public function update(UpdateCategoryRequest $request, int $category): JsonResponse
    {
        $result = $this->categoryService->update($request->user(), $category, $request->validated());

        return response()->json([
            'message' => 'Kategori berhasil diperbarui.',
            'data' => new CategoryResource($result),
        ]);
    }

    public function destroy(Request $request, int $category): JsonResponse
    {
        $this->categoryService->delete($request->user(), $category);

        return response()->json([
            'message' => 'Kategori berhasil dihapus.',
        ]);
    }
}
