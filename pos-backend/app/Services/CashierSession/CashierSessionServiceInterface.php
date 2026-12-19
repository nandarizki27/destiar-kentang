<?php

namespace App\Services\CashierSession;

use App\Models\CashierSession;
use App\Models\User;

interface CashierSessionServiceInterface
{
    public function open(User $user, int $openingBalance): CashierSession;

    public function close(User $user, int $closingBalance, ?string $note): CashierSession;

    public function current(User $user): ?CashierSession;

    /**
     * Dipakai OrderService untuk memastikan ada sesi aktif sebelum checkout.
     * Melempar NoActiveCashierSessionException jika tidak ada.
     */
    public function requireActiveSession(User $user): CashierSession;

    /**
     * Ringkasan penjualan sesi kasir yang sedang aktif milik $user
     * (Modal Awal, Penjualan Cash, Penjualan QRIS, Total Penjualan,
     * Kas Seharusnya) — dipakai layar Tutup Sesi.
     *
     * Melempar NoActiveCashierSessionException jika tidak ada sesi aktif,
     * konsisten dengan requireActiveSession().
     *
     * @return array{
     *     opening_balance: int,
     *     cash_sales: int,
     *     qris_sales: int,
     *     total_sales: int,
     *     expected_balance: int,
     * }
     */
    public function getSessionSummary(User $user): array;
}