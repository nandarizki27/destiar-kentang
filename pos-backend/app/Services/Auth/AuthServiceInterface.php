<?php

namespace App\Services\Auth;

use App\Models\User;
use Illuminate\Http\Request;

interface AuthServiceInterface
{
    /**
     * @return array{user: User, token: string}
     */
    public function login(string $email, string $password, Request $request): array;

    public function logout(User $user): void;
}
