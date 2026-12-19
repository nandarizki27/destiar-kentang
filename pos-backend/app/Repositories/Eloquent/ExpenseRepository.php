<?php

namespace App\Repositories\Eloquent;

use App\Models\Expense;
use App\Repositories\Contracts\ExpenseRepositoryInterface;
use Illuminate\Database\Eloquent\ModelNotFoundException;
use Illuminate\Support\Collection;

class ExpenseRepository implements ExpenseRepositoryInterface
{
    public function findBySession(int $cashierSessionId): Collection
    {
        return Expense::where('cashier_session_id', $cashierSessionId)
            ->latest()
            ->get();
    }

    public function totalBySession(int $cashierSessionId): int
    {
        return (int) Expense::where('cashier_session_id', $cashierSessionId)->sum('amount');
    }

    public function create(array $data): Expense
    {
        return Expense::create($data);
    }

    public function delete(int $id, int $storeId): void
    {
        $expense = Expense::where('id', $id)
            ->where('store_id', $storeId)
            ->first();

        if (! $expense) {
            throw new ModelNotFoundException();
        }

        $expense->delete();
    }
}
