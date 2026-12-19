<?php

namespace App\Services\Category;

use App\Exceptions\CategoryHasProductsException;
use App\Models\Category;
use App\Models\User;
use App\Repositories\Contracts\CategoryRepositoryInterface;
use App\Services\ActivityLog\ActivityLogServiceInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\ModelNotFoundException;

class CategoryService implements CategoryServiceInterface
{
    public function __construct(
        private readonly CategoryRepositoryInterface $categoryRepository,
        private readonly ActivityLogServiceInterface $activityLogService,
    ) {
    }

    public function list(int $storeId, int $perPage, ?string $search = null): LengthAwarePaginator
    {
        return $this->categoryRepository->paginate($storeId, $perPage, $search);
    }

    public function find(int $id, int $storeId): Category
    {
        $category = $this->categoryRepository->findById($id, $storeId);

        if (! $category) {
            throw new ModelNotFoundException();
        }

        return $category;
    }

    public function create(User $actor, array $data): Category
    {
        $category = $this->categoryRepository->create([
            'store_id' => $actor->store_id,
            'name' => $data['name'],
            'is_active' => $data['is_active'] ?? true,
        ]);

        $this->activityLogService->log($actor, 'category.created', "Membuat kategori \"{$category->name}\"");

        return $category;
    }

    public function update(User $actor, int $id, array $data): Category
    {
        $category = $this->find($id, $actor->store_id);

        $updated = $this->categoryRepository->update($category, $data);

        $this->activityLogService->log($actor, 'category.updated', "Memperbarui kategori \"{$updated->name}\"");

        return $updated;
    }

    public function delete(User $actor, int $id): void
    {
        $category = $this->find($id, $actor->store_id);

        // Dicek eksplisit dulu di sini, bukan mengandalkan foreign key
        // restrictOnDelete di database, supaya pesan error jelas dan
        // bisa dipakai langsung oleh frontend tanpa parsing error SQL mentah.
        $productCount = $this->categoryRepository->countProducts($category);

        if ($productCount > 0) {
            throw new CategoryHasProductsException($productCount);
        }

        $categoryName = $category->name;
        $this->categoryRepository->delete($category);

        $this->activityLogService->log($actor, 'category.deleted', "Menghapus kategori \"{$categoryName}\"");
    }
}
