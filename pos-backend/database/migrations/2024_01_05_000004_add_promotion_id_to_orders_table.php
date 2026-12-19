<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('orders', function (Blueprint $table) {
            // nullOnDelete: kalau promo dihapus di kemudian hari, histori order
            // tidak boleh ikut rusak - nilai "discount" di order sudah final
            // (snapshot), jadi order_id -> promotion_id cuma sebagai referensi.
            $table->foreignId('promotion_id')->nullable()->after('cashier_id')
                ->constrained('promotions')->nullOnDelete();
        });
    }

    public function down(): void
    {
        Schema::table('orders', function (Blueprint $table) {
            $table->dropConstrainedForeignId('promotion_id');
        });
    }
};
