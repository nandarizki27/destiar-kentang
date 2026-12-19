<?php

namespace App\Jobs;

use App\Repositories\Contracts\ActivityLogRepositoryInterface;
use Illuminate\Bus\Queueable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Bus\Dispatchable;
use Illuminate\Queue\InteractsWithQueue;
use Illuminate\Queue\SerializesModels;

class LogActivity implements ShouldQueue
{
    use Dispatchable, InteractsWithQueue, Queueable, SerializesModels;

    /**
     * Retry terbatas & tidak terlalu agresif - kalau job ini gagal terus,
     * activity log memang "nice to have" untuk audit, bukan data kritis
     * seperti transaksi/stok yang wajib retry sampai berhasil.
     */
    public int $tries = 3;

    public function __construct(
        private readonly array $data,
    ) {
    }

    public function handle(ActivityLogRepositoryInterface $activityLogRepository): void
    {
        $activityLogRepository->create($this->data);
    }
}
