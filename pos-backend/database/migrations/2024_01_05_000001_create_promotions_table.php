<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('promotions', function (Blueprint $table) {
            $table->id();
            $table->foreignId('store_id')->constrained('stores')->cascadeOnDelete();
            $table->string('name');

            // "order"   -> diskon berlaku ke seluruh subtotal transaksi
            // "product" -> diskon hanya berlaku ke produk tertentu (lihat promotion_products)
            $table->enum('scope', ['order', 'product'])->default('order');

            $table->enum('type', ['percentage', 'fixed']);
            $table->unsignedBigInteger('value'); // persen (1-100) atau nominal rupiah, tergantung type

            $table->unsignedBigInteger('min_purchase')->nullable(); // syarat minimal subtotal
            $table->unsignedBigInteger('max_discount')->nullable(); // cap diskon, relevan utk type=percentage

            $table->date('start_date');
            $table->date('end_date');
            $table->boolean('is_active')->default(true);

            $table->timestamps();

            $table->index(['store_id', 'is_active', 'start_date', 'end_date']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('promotions');
    }
};
