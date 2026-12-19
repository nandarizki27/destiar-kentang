<?php

namespace App\Repositories\Eloquent;

use App\Models\Category;
use App\Repositories\Contracts\CategoryRepositoryInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

class CategoryRepository implements CategoryRepositoryInterface
{
    public function paginate(int $storeId, int $perPage, ?string $search = null): LengthAwarePaginator
    {
        return Category::query()
            ->where('store_id', $storeId)
            ->when($search, fn ($query) => $query->where('name', 'like', "%{$search}%"))
            ->withCount('products')
            ->orderBy('name')
            ->paginate($perPage);
    }

    public function findById(int $id, int $storeId): ?Category
    {
        return Category::where('store_id', $storeId)->find($id);
    }

    public function create(array $data): Category
    {
        return Category::create($data);
    }

    public function update(Category $category, array $data): Category
    {
        $category->update($data);

        return $category->fresh();
    }

    public function delete(Category $category): void
    {
        $category->delete();
    }

    public function countProducts(Category $category): int
    {
        return $category->products()->count();
    }
}
