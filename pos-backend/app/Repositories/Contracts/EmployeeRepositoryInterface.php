<?php

namespace App\Repositories\Contracts;

use App\Models\User;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

interface EmployeeRepositoryInterface
{
    public function paginate(int $storeId, int $perPage, ?string $search = null): LengthAwarePaginator;

    public function findById(int $id, int $storeId): ?User;

    public function create(array $data): User;

    public function update(User $user, array $data): User;
}
