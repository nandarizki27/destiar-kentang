<?php

namespace App\Repositories\Contracts;

use App\Models\Order;
use App\Models\User;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Support\Collection;

interface OrderRepositoryInterface
{
    public function create(array $data): Order;

    public function createItem(array $data): void;

    public function findById(int $id, int $storeId): ?Order;

    public function findByOrderNumber(string $orderNumber): ?Order;

    public function orderNumberExists(int $storeId, string $orderNumber): bool;

    public function paginate(int $storeId, int $perPage, array $filters = []): LengthAwarePaginator;

    /**
     * Daftar kasir (User) yang punya role "cashier" di store ini - dipakai
     * untuk populate dropdown filter "Semua Kasir" di Log Transaksi. Berbasis
     * role, bukan riwayat transaksi, supaya user yang role-nya sudah bukan
     * cashier lagi (mis. owner) tidak ikut muncul.
     *
     * @return Collection<int, User>
     */
    public function listCashiers(int $storeId): Collection;
}