<?php

use Illuminate\Support\Facades\Broadcast;

/*
|--------------------------------------------------------------------------
| Broadcast Channels
|--------------------------------------------------------------------------
| Channel "store.{storeId}" dipakai untuk semua event realtime (order baru,
| perubahan status order, aktivitas buka/tutup sesi kasir). Otorisasi
| memastikan user hanya bisa subscribe ke channel milik store-nya sendiri -
| ini krusial untuk kesiapan multi-tenant SaaS (M9), mencegah owner toko A
| menguping data toko B.
*/
Broadcast::channel('store.{storeId}', function ($user, $storeId) {
    return (int) $user->store_id === (int) $storeId;
});
