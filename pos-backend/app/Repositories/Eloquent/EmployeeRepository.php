<?php

namespace App\Repositories\Eloquent;

use App\Models\User;
use App\Repositories\Contracts\EmployeeRepositoryInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

class EmployeeRepository implements EmployeeRepositoryInterface
{
    public function paginate(int $storeId, int $perPage, ?string $search = null): LengthAwarePaginator
    {
        return User::where('store_id', $storeId)
            ->role('cashier')
            ->when($search, fn ($q) => $q->where(function ($q2) use ($search) {
                $q2->where('name', 'like', "%{$search}%")
                    ->orWhere('email', 'like', "%{$search}%")
                    ->orWhere('branch_name', 'like', "%{$search}%");
            }))
            ->orderBy('name')
            ->paginate($perPage);
    }

    public function findById(int $id, int $storeId): ?User
    {
        return User::where('store_id', $storeId)
            ->role('cashier')
            ->find($id);
    }

    public function create(array $data): User
    {
        return User::create($data);
    }

    public function update(User $user, array $data): User
    {
        $user->update($data);

        return $user->fresh();
    }
}