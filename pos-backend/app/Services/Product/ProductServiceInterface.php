<?php

namespace App\Services\Product;

use App\Models\Product;
use App\Models\User;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Http\UploadedFile;

interface ProductServiceInterface
{
    public function list(int $storeId, int $perPage, ?int $categoryId = null, ?string $search = null): LengthAwarePaginator;

    public function find(int $id, int $storeId): Product;

    public function create(User $actor, array $data, ?UploadedFile $image = null): Product;

    public function update(User $actor, int $id, array $data, ?UploadedFile $image = null): Product;

    public function delete(User $actor, int $id): void;
}
