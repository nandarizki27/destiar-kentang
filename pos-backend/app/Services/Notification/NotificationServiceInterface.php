<?php

namespace App\Services\Notification;

use App\Models\User;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

interface NotificationServiceInterface
{
    public function list(User $user, int $perPage, bool $unreadOnly = false): LengthAwarePaginator;

    public function markAsRead(User $user, string $notificationId): void;

    public function markAllAsRead(User $user): void;

    public function unreadCount(User $user): int;
}
