<?php

namespace App\Repositories\Eloquent;

use App\Models\User;
use App\Repositories\Contracts\UserRepositoryInterface;

class UserRepository implements UserRepositoryInterface
{
    public function findByEmail(string $email): ?User
    {
        return User::with('store')->where('email', $email)->first();
    }

    public function findById(int $id): ?User
    {
        return User::with('store')->find($id);
    }
}
