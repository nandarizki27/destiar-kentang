<?php

namespace App\Services\ActivityLog;

use App\Models\User;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

interface ActivityLogServiceInterface
{
    public function log(User $actor, string $action, string $description): void;

    public function list(int $storeId, int $perPage, array $filters = []): LengthAwarePaginator;
}
