<?php

use Illuminate\Foundation\Inspiring;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\Schedule;

Artisan::command('inspire', function () {
    $this->comment(Inspiring::quote());
})->purpose('Display an inspiring quote');

// Tandai order QRIS pending yang sudah lewat waktu expired-nya sebagai
// cancelled - lihat catatan lengkap di ExpireStaleOrders.php. Jalan tiap
// menit supaya order yang stuck di "pending" tidak menggantung lama.
Schedule::command('orders:expire-stale')->everyMinute();