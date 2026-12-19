<?php

namespace App\Repositories\Eloquent;

use App\Models\Order;
use App\Models\OrderItem;
use App\Models\User;
use App\Repositories\Contracts\OrderRepositoryInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Support\Collection;

class OrderRepository implements OrderRepositoryInterface
{
    public function create(array $data): Order
    {
        return Order::create($data);
    }

    public function createItem(array $data): void
    {
        OrderItem::create($data);
    }

    public function findById(int $id, int $storeId): ?Order
    {
        return Order::with(['items', 'cashier:id,name', 'payments', 'promotion:id,name'])
            ->where('store_id', $storeId)
            ->find($id);
    }

    public function findByOrderNumber(string $orderNumber): ?Order
    {
        // Sengaja TIDAK di-scope by store_id di sini, karena dipanggil dari
        // webhook (konteks tanpa user login/store aktif) - order_number
        // sendiri sudah unique global karena mengandung tanggal + random string.
        return Order::with(['items', 'cashier', 'payments'])->where('order_number', $orderNumber)->first();
    }

    public function orderNumberExists(int $storeId, string $orderNumber): bool
    {
        return Order::where('store_id', $storeId)->where('order_number', $orderNumber)->exists();
    }

    public function paginate(int $storeId, int $perPage, array $filters = []): LengthAwarePaginator
    {
        return Order::query()
            ->with('cashier:id,name')
            ->where('store_id', $storeId)
            ->when($filters['cashier_id'] ?? null, fn ($q, $v) => $q->where('cashier_id', $v))
            ->when($filters['cashier_session_id'] ?? null, fn ($q, $v) => $q->where('cashier_session_id', $v))
            ->when($filters['payment_method'] ?? null, fn ($q, $v) => $q->where('payment_method', $v))
            ->when($filters['status'] ?? null, fn ($q, $v) => $q->where('status', $v))
            ->when($filters['search'] ?? null, fn ($q, $v) => $q->where('order_number', 'like', "%{$v}%"))
            ->when($filters['date_from'] ?? null, fn ($q, $v) => $q->whereDate('created_at', '>=', $v))
            ->when($filters['date_to'] ?? null, fn ($q, $v) => $q->whereDate('created_at', '<=', $v))
            ->latest()
            ->paginate($perPage);
    }

    public function listCashiers(int $storeId): Collection
    {
        // Berbasis ROLE (bukan riwayat transaksi) - supaya user yang pernah
        // punya akses kasir di masa lalu (mis. owner yang dulu sempat bisa
        // melayani pembelian) tidak ikut muncul kalau role-nya sekarang
        // sudah bukan 'cashier' lagi. Asumsi: User model pakai Spatie
        // laravel-permission (trait HasRoles), scope role() disediakan
        // package itu secara otomatis.
        return User::where('store_id', $storeId)
            ->role('cashier')
            ->select('id', 'name')
            ->orderBy('name')
            ->get();
    }
}