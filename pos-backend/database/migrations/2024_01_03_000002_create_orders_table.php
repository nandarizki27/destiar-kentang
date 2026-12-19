<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('orders', function (Blueprint $table) {
            $table->id();
            $table->foreignId('store_id')->constrained('stores')->cascadeOnDelete();
            $table->foreignId('cashier_session_id')->constrained('cashier_sessions')->restrictOnDelete();
            $table->foreignId('cashier_id')->constrained('users')->restrictOnDelete();

            $table->string('order_number');

            $table->unsignedBigInteger('subtotal');
            $table->unsignedBigInteger('discount')->default(0);
            $table->unsignedBigInteger('tax')->default(0);
            $table->unsignedBigInteger('total');

            // "qris" sudah disiapkan di enum sejak sekarang supaya skema tidak
            // perlu diubah lagi di M4, meskipun logic pemrosesannya baru
            // diimplementasikan nanti.
            $table->enum('payment_method', ['cash', 'qris']);
            $table->enum('status', ['pending', 'paid', 'cancelled'])->default('pending');

            $table->unsignedBigInteger('paid_amount')->nullable();
            $table->unsignedBigInteger('change_amount')->nullable();
            $table->timestamp('paid_at')->nullable();

            $table->timestamps();

            $table->unique(['store_id', 'order_number']);
            $table->index(['store_id', 'created_at']);
            $table->index('cashier_session_id');
            $table->index('status');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('orders');
    }
};
