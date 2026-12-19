<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\Auth\LoginRequest;
use App\Http\Resources\UserResource;
use App\Services\Auth\AuthServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * @tags Authentication
 */
class AuthController extends Controller
{
    public function __construct(
        private readonly AuthServiceInterface $authService,
    ) {
    }

    /**
     * Login user (Owner/Kasir) dan menerbitkan token akses.
     *
     * @unauthenticated
     */
    public function login(LoginRequest $request): JsonResponse
    {
        $result = $this->authService->login(
            email: $request->validated('email'),
            password: $request->validated('password'),
            request: $request,
        );

        return response()->json([
            'message' => 'Login berhasil.',
            'data' => [
                'user' => new UserResource($result['user']->load('store')),
                'token' => $result['token'],
            ],
        ]);
    }

    /**
     * Logout - mencabut token yang sedang digunakan.
     */
    public function logout(Request $request): JsonResponse
    {
        $this->authService->logout($request->user());

        return response()->json([
            'message' => 'Logout berhasil.',
        ]);
    }

    /**
     * Mengambil data user yang sedang login beserta role & permission-nya.
     */
    public function me(Request $request): JsonResponse
    {
        return response()->json([
            'message' => 'Berhasil mengambil data user.',
            'data' => new UserResource($request->user()->load('store')),
        ]);
    }
}
