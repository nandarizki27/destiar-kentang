<?php

namespace App\Services\Employee;

use App\Models\User;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

interface EmployeeServiceInterface
{
    public function list(int $storeId, int $perPage, ?string $search = null): LengthAwarePaginator;

    public function find(int $id, int $storeId): User;

    public function create(User $actor, array $data): User;

    public function update(User $actor, int $id, array $data): User;

    public function deactivate(User $actor, int $id): User;
}
