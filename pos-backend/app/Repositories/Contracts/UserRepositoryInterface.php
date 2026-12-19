<?php

namespace App\Repositories\Contracts;

use App\Models\User;

/**
 * Kontrak akses data User.
 *
 * Service layer bergantung pada interface ini, bukan pada implementasi
 * Eloquent secara langsung (Dependency Inversion Principle - SOLID).
 * Ini memudahkan unit testing (bisa di-mock) dan mengganti sumber data
 * di masa depan tanpa mengubah business logic di service.
 */
interface UserRepositoryInterface
{
    public function findByEmail(string $email): ?User;

    public function findById(int $id): ?User;
}
