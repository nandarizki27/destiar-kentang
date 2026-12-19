<?php

namespace App\Services\Expense;

use App\Models\Expense;
use App\Models\User;
use Illuminate\Support\Collection;

interface ExpenseServiceInterface
{
    public function listByActiveSession(User $cashier): Collection;

    public function create(User $cashier, array $data): Expense;

    public function delete(User $cashier, int $expenseId): void;
}
