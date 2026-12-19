<?php

namespace App\Services\Notification;

use App\Models\User;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

class NotificationService implements NotificationServiceInterface
{
    public function list(User $user, int $perPage, bool $unreadOnly = false): LengthAwarePaginator
    {
        $query = $unreadOnly ? $user->unreadNotifications() : $user->notifications();

        return $query->paginate($perPage);
    }

    public function markAsRead(User $user, string $notificationId): void
    {
        $notification = $user->notifications()->where('id', $notificationId)->first();

        // Diam-diam diabaikan kalau notifikasi tidak ditemukan/bukan milik
        // user ini (bukan 404), supaya tidak membocorkan info ID notifikasi
        // orang lain valid atau tidak.
        $notification?->markAsRead();
    }

    public function markAllAsRead(User $user): void
    {
        $user->unreadNotifications()->update(['read_at' => now()]);
    }

    public function unreadCount(User $user): int
    {
        return $user->unreadNotifications()->count();
    }
}
