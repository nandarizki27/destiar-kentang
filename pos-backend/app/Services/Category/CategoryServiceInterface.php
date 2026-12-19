<?php

namespace App\Services\Category;

use App\Models\Category;
use App\Models\User;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

interface CategoryServiceInterface
{
    public function list(int $storeId, int $perPage, ?string $search = null): LengthAwarePaginator;

    public function find(int $id, int $storeId): Category;

    public function create(User $actor, array $data): Category;

    public function update(User $actor, int $id, array $data): Category;

    public function delete(User $actor, int $id): void;
}
