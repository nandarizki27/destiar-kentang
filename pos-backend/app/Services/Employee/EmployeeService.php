<?php

namespace App\Services\Employee;

use App\Exceptions\CannotDeactivateSelfException;
use App\Models\User;
use App\Repositories\Contracts\EmployeeRepositoryInterface;
use App\Services\ActivityLog\ActivityLogServiceInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\ModelNotFoundException;
use Illuminate\Support\Facades\Hash;

class EmployeeService implements EmployeeServiceInterface
{
    public function __construct(
        private readonly EmployeeRepositoryInterface $employeeRepository,
        private readonly ActivityLogServiceInterface $activityLogService,
    ) {
    }

    public function list(int $storeId, int $perPage, ?string $search = null): LengthAwarePaginator
    {
        return $this->employeeRepository->paginate($storeId, $perPage, $search);
    }

    public function find(int $id, int $storeId): User
    {
        $user = $this->employeeRepository->findById($id, $storeId);

        if (! $user) {
            throw new ModelNotFoundException();
        }

        return $user;
    }

    public function create(User $actor, array $data): User
    {
        $employee = $this->employeeRepository->create([
            'store_id' => $actor->store_id,
            'name' => $data['name'],
            'email' => $data['email'],
            'branch_name' => $data['branch_name'] ?? null,
            'phone' => $data['phone'] ?? null,
            'address' => $data['address'] ?? null,
            'password' => Hash::make($data['password']),
            'is_active' => true,
            'email_verified_at' => now(),
        ]);

        $employee->assignRole('cashier');

        $this->activityLogService->log(
            $actor,
            'employee.created',
            "Menambahkan karyawan \"{$employee->name}\" ({$employee->email})"
        );

        return $employee;
    }

    public function update(User $actor, int $id, array $data): User
    {
        $employee = $this->find($id, $actor->store_id);

        $updateData = collect($data)->only([
            'name',
            'email',
            'branch_name',
            'phone',
            'address',
            'is_active',
        ])->toArray();

        if (! empty($data['password'])) {
            $updateData['password'] = Hash::make($data['password']);
        }

        $updated = $this->employeeRepository->update($employee, $updateData);

        $this->activityLogService->log(
            $actor,
            'employee.updated',
            "Memperbarui data karyawan \"{$updated->name}\""
        );

        return $updated;
    }

    public function deactivate(User $actor, int $id): User
    {
        if ($actor->id === $id) {
            throw new CannotDeactivateSelfException();
        }

        $employee = $this->find($id, $actor->store_id);

        $updated = $this->employeeRepository->update($employee, ['is_active' => false]);

        $this->activityLogService->log(
            $actor,
            'employee.deactivated',
            "Menonaktifkan karyawan \"{$updated->name}\""
        );

        return $updated;
    }
}