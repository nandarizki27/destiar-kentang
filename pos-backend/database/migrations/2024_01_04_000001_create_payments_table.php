<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('payments', function (Blueprint $table) {
            $table->id();
            $table->foreignId('order_id')->constrained('orders')->cascadeOnDelete();

            // "midtrans" satu-satunya gateway saat ini, tapi dibuat string
            // (bukan enum kaku) supaya menambah gateway baru (Xendit dll)
            // di masa depan tidak butuh migration untuk ubah enum.
            $table->string('gateway', 30);
            $table->string('gateway_ref_id')->nullable(); // transaction_id dari Midtrans
            $table->enum('status', ['pending', 'paid', 'failed', 'expired'])->default('pending');
            $table->unsignedBigInteger('amount');
            $table->text('qr_string')->nullable();
            $table->string('qr_url')->nullable();
            $table->json('raw_response')->nullable(); // simpan response asli utk audit/debug
            $table->timestamp('paid_at')->nullable();
            $table->timestamp('expired_at')->nullable();
            $table->timestamps();

            $table->index('order_id');
            $table->index(['gateway', 'gateway_ref_id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('payments');
    }
};
