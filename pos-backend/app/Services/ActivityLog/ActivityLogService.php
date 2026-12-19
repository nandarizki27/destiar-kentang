<?php

namespace App\Services\ActivityLog;

use App\Jobs\LogActivity;
use App\Models\User;
use App\Repositories\Contracts\ActivityLogRepositoryInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Support\Facades\Request;

class ActivityLogService implements ActivityLogServiceInterface
{
    public function __construct(
        private readonly ActivityLogRepositoryInterface $activityLogRepository,
    ) {
    }

    public function log(User $actor, string $action, string $description): void
    {
        // Dipindah ke queue job (M8) - sebelumnya sinkron sejak M1. Data
        // request (ip/user-agent) HARUS diambil di sini (bukan di dalam job),
        // karena saat job diproses nanti oleh queue worker, tidak ada
        // HTTP request aktif untuk diambil datanya.
        LogActivity::dispatch([
            'store_id' => $actor->store_id,
            'user_id' => $actor->id,
            'action' => $action,
            'description' => $description,
            'ip_address' => Request::ip(),
            'user_agent' => Request::header('User-Agent'),
        ]);
    }

    public function list(int $storeId, int $perPage, array $filters = []): LengthAwarePaginator
    {
        return $this->activityLogRepository->paginate($storeId, $perPage, $filters);
    }
}
