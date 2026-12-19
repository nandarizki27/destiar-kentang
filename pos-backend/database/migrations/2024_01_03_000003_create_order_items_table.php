<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('order_items', function (Blueprint $table) {
            $table->id();
            $table->foreignId('order_id')->constrained('orders')->cascadeOnDelete();

            // nullOnDelete (bukan cascade/restrict): produk boleh dihapus di
            // masa depan tanpa merusak histori transaksi, karena nama & harga
            // sudah di-snapshot di kolom product_name & price di bawah ini.
            $table->foreignId('product_id')->nullable()->constrained('products')->nullOnDelete();

            $table->string('product_name'); // snapshot, tidak berubah meski produk di-edit
            $table->unsignedBigInteger('price'); // snapshot harga saat transaksi
            $table->unsignedInteger('quantity');
            $table->unsignedBigInteger('subtotal'); // price * quantity

            $table->timestamps();

            $table->index('order_id');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('order_items');
    }
};
