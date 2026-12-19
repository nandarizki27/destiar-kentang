<?php

namespace App\Services\CashierSession;

use App\Events\CashierSessionStatusChanged;
use App\Exceptions\ActiveCashierSessionExistsException;
use App\Exceptions\NoActiveCashierSessionException;
use App\Models\CashierSession;
use App\Models\User;
use App\Repositories\Contracts\CashierSessionRepositoryInterface;
use App\Services\ActivityLog\ActivityLogServiceInterface;

class CashierSessionService implements CashierSessionServiceInterface
{
    public function __construct(
        private readonly CashierSessionRepositoryInterface $cashierSessionRepository,
        private readonly ActivityLogServiceInterface $activityLogService,
    ) {
    }

    public function open(User $user, int $openingBalance): CashierSession
    {
        if ($this->cashierSessionRepository->findActiveByUser($user->id)) {
            throw new ActiveCashierSessionExistsException();
        }

        $session = $this->cashierSessionRepository->create([
            'store_id' => $user->store_id,
            'user_id' => $user->id,
            'opening_balance' => $openingBalance,
            'status' => 'open',
            'opened_at' => now(),
        ]);

        CashierSessionStatusChanged::dispatch($session);
        $this->activityLogService->log($user, 'cashier-session.opened', "Membuka sesi kasir dengan modal awal Rp{$openingBalance}");

        return $session;
    }

    public function close(User $user, int $closingBalance, ?string $note): CashierSession
    {
        $session = $this->requireActiveSession($user);

        $cashSales = $this->cashierSessionRepository->sumCashSales($session->id);
        
        // Ambil total pengeluaran sesi ini
        $totalExpenses = (int) $session->expenses()->sum('amount');

        // Kas Seharusnya = Modal Awal + Penjualan Tunai - Pengeluaran
        $expectedBalance = $session->opening_balance + $cashSales - $totalExpenses;
        $difference = $closingBalance - $expectedBalance;

        $updatedSession = $this->cashierSessionRepository->update($session, [
            'closing_balance' => $closingBalance,
            'expected_balance' => $expectedBalance,
            'difference' => $difference,
            'status' => 'closed',
            'note' => $note,
            'closed_at' => now(),
        ]);

        CashierSessionStatusChanged::dispatch($updatedSession);
        $this->activityLogService->log(
            $user,
            'cashier-session.closed',
            "Menutup sesi kasir. Selisih kas: Rp{$difference}"
        );

        return $updatedSession;
    }

    public function current(User $user): ?CashierSession
    {
        return $this->cashierSessionRepository->findActiveByUser($user->id);
    }

    public function requireActiveSession(User $user): CashierSession
    {
        $session = $this->cashierSessionRepository->findActiveByUser($user->id);

        if (! $session) {
            throw new NoActiveCashierSessionException();
        }

        return $session;
    }

    public function getSessionSummary(User $user): array
    {
        $session = $this->requireActiveSession($user);

        $cashSales = $this->cashierSessionRepository->sumCashSales($session->id);
        $qrisSales = $this->cashierSessionRepository->sumSalesByPaymentMethod($session->id, 'qris');
        $totalSales = $cashSales + $qrisSales;

        // Ambil data detail dan total pengeluaran
        $expenses = $session->expenses()->get(['amount', 'description']);
        $totalExpenses = (int) $expenses->sum('amount');

        // Kas Seharusnya = Modal Awal + Penjualan Tunai - Total Pengeluaran
        $expectedBalance = $session->opening_balance + $cashSales - $totalExpenses;

        return [
            'opening_balance'  => (int) $session->opening_balance,
            'cash_sales'       => (int) $cashSales,
            'qris_sales'       => (int) $qrisSales,
            'total_sales'      => (int) $totalSales,
            'total_expenses'   => $totalExpenses,
            'expected_balance' => $expectedBalance,
            'expenses'         => $expenses->map(fn ($e) => [
                'amount'      => (int) $e->amount,
                'description' => $e->description,
            ])->values()->all(),
        ];
    }
}