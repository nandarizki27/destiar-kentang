<?php

/**
 * Daftar permission per modul.
 *
 * Format akhir permission name: "{module}.{action}"
 * Contoh: "product.view", "product.create"
 *
 * File ini menjadi single source of truth untuk RolePermissionSeeder
 * dan untuk pengecekan authorization di controller/policy.
 * Menambah modul baru cukup menambah key di sini, tanpa mengubah kode seeder.
 */

return [

    'modules' => [
        'product'         => ['view', 'create', 'update', 'delete'],
        'category'        => ['view', 'create', 'update', 'delete'],
        'stock'           => ['view', 'adjust'],
        'promotion'       => ['view', 'create', 'update', 'delete'],
        'employee'        => ['view', 'create', 'update', 'delete'],
        'report'          => ['view'],
        'activity-log'    => ['view'],
        'transaction'     => ['view', 'create', 'refund'],
        'cashier-session' => ['view', 'open', 'close'],
    ],

    /**
     * Permission yang dimiliki role "cashier".
     * Owner otomatis mendapat SEMUA permission (di-generate di seeder).
     */
    'cashier_permissions' => [
        'product.view',
        'category.view',
        'stock.view',
        'transaction.view',
        'transaction.create',
        'cashier-session.view',
        'cashier-session.open',
        'cashier-session.close',
        'promotion.view',
    ],

];
