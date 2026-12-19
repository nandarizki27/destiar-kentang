<?php

namespace App\Repositories\Contracts;

use App\Models\Expense;
use Illuminate\Support\Collection;

interface ExpenseRepositoryInterface
{
    /** Seluruh pengeluaran pada sesi tertentu, diurutkan terbaru. */
    public function findBySession(int $cashierSessionId): Collection;

    /** Total pengeluaran pada sesi tertentu. */
    public function totalBySession(int $cashierSessionId): int;

    public function create(array $data): Expense;

    public function delete(int $id, int $storeId): void;
}
