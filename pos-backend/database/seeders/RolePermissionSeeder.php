<?php

namespace Database\Seeders;

use Illuminate\Database\Seeder;
use Spatie\Permission\Models\Permission;
use Spatie\Permission\Models\Role;

class RolePermissionSeeder extends Seeder
{
    public function run(): void
    {
        $modules = config('permissions.modules');
        $allPermissionNames = [];

        // Generate semua permission dari config, contoh: "product.view", "product.create"
        foreach ($modules as $module => $actions) {
            foreach ($actions as $action) {
                $name = "{$module}.{$action}";
                $allPermissionNames[] = $name;

                Permission::firstOrCreate(['name' => $name, 'guard_name' => 'sanctum']);
            }
        }

        $ownerRole = Role::firstOrCreate(['name' => 'owner', 'guard_name' => 'sanctum']);
        $cashierRole = Role::firstOrCreate(['name' => 'cashier', 'guard_name' => 'sanctum']);

        // Owner mendapat semua permission KECUALI aksi transaksi/sesi kasir
        // itu sendiri (transaction.create, cashier-session.open/close).
        //
        // Ini keputusan pemisahan tegas antar role: owner fokus manajemen &
        // laporan, kasir fokus transaksi penjualan - bukan cuma dibatasi di
        // tampilan UI (Dashboard/App Kasir), tapi juga di level permission
        // API, supaya walau owner nekat panggil endpoint kasir langsung
        // (skip UI), tetap ditolak 403 (defense in depth).
        //
        // transaction.view & transaction.refund TETAP dimiliki owner, karena
        // itu untuk meninjau/mengelola transaksi yang sudah terjadi (laporan,
        // refund) - beda konteks dari "melakukan" transaksi baru sebagai kasir.
        $ownerExcludedPermissions = [
            'transaction.create',
            'cashier-session.open',
            'cashier-session.close',
        ];
        $ownerRole->syncPermissions(array_diff($allPermissionNames, $ownerExcludedPermissions));

        // Cashier hanya mendapat subset sesuai config.
        $cashierRole->syncPermissions(config('permissions.cashier_permissions'));

        $this->command->info('Role & permission berhasil di-seed.');
    }
}
