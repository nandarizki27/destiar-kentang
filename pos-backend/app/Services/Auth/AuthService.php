<?php

namespace App\Services\Auth;

use App\Exceptions\AccountInactiveException;
use App\Models\ActivityLog;
use App\Models\User;
use App\Repositories\Contracts\UserRepositoryInterface;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Illuminate\Validation\ValidationException;

class AuthService implements AuthServiceInterface
{
    public function __construct(
        private readonly UserRepositoryInterface $userRepository,
    ) {
    }

    public function login(string $email, string $password, Request $request): array
    {
        $user = $this->userRepository->findByEmail($email);

        if (! $user || ! Hash::check($password, $user->password)) {
            $this->logActivity(null, null, 'login.failed', "Percobaan login gagal untuk email: {$email}", $request);

            // Pesan disamakan untuk email tidak ditemukan maupun password salah,
            // agar tidak membocorkan informasi apakah email terdaftar (mencegah user enumeration).
            throw ValidationException::withMessages([
                'email' => ['Email atau password yang Anda masukkan salah.'],
            ]);
        }

        if (! $user->isEligibleToLogin()) {
            $this->logActivity($user->store_id, $user->id, 'login.blocked', 'Login ditolak: akun/toko nonaktif', $request);

            throw new AccountInactiveException();
        }

        // Token abilities diisi dari permission role user (dipakai Sanctum
        // untuk membatasi aksi apa saja yang boleh dilakukan token ini).
        $abilities = $user->getAllPermissions()->pluck('name')->toArray();

        $token = $user->createToken(
            name: 'auth-token-' . $request->userAgent(),
            abilities: $abilities,
        )->plainTextToken;

        $this->logActivity($user->store_id, $user->id, 'login.success', 'Login berhasil', $request);

        return ['user' => $user, 'token' => $token];
    }

    public function logout(User $user): void
    {
        /** @var \Laravel\Sanctum\PersonalAccessToken $currentToken */
        $currentToken = $user->currentAccessToken();
        $currentToken?->delete();

        $this->logActivity($user->store_id, $user->id, 'logout', 'User logout', request());
    }

    private function logActivity(?int $storeId, ?int $userId, string $action, string $description, Request $request): void
    {
        // Catatan performa (M1): pencatatan dilakukan secara sinkron dulu
        // karena volume login masih rendah. Jika nanti volume tinggi,
        // pindahkan ke Event + Listener + Queue agar tidak menambah latency
        // pada response login (lihat roadmap Milestone 6).
        ActivityLog::create([
            'store_id' => $storeId,
            'user_id' => $userId,
            'action' => $action,
            'description' => $description,
            'ip_address' => $request->ip(),
            'user_agent' => $request->userAgent(),
        ]);
    }
}
