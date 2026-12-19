<?php

namespace App\Services\Expense;

use App\Exceptions\NoActiveCashierSessionException;
use App\Models\Expense;
use App\Models\User;
use App\Repositories\Contracts\CashierSessionRepositoryInterface;
use App\Repositories\Contracts\ExpenseRepositoryInterface;
use Illuminate\Support\Collection;

class ExpenseService implements ExpenseServiceInterface
{
    public function __construct(
        private readonly ExpenseRepositoryInterface $expenseRepository,
        private readonly CashierSessionRepositoryInterface $cashierSessionRepository,
    ) {
    }

    public function listByActiveSession(User $cashier): Collection
    {
        $session = $this->cashierSessionRepository->findActiveByUser($cashier->id);

        // Tidak ada sesi aktif → kembalikan koleksi kosong, bukan error.
        // Kasir mungkin membuka layar pengeluaran sebelum buka sesi,
        // layar Flutter cukup menampilkan empty state.
        if (! $session) {
            return collect();
        }

        return $this->expenseRepository->findBySession($session->id);
    }

    public function create(User $cashier, array $data): Expense
    {
        $session = $this->cashierSessionRepository->findActiveByUser($cashier->id);

        if (! $session) {
            throw new NoActiveCashierSessionException();
        }

        return $this->expenseRepository->create([
            'store_id' => $cashier->store_id,
            'cashier_session_id' => $session->id,
            'user_id' => $cashier->id,
            'amount' => $data['amount'],
            'description' => $data['description'],
        ]);
    }

    public function delete(User $cashier, int $expenseId): void
    {
        $this->expenseRepository->delete($expenseId, $cashier->store_id);
    }
}