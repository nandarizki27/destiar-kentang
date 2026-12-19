<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('stock_movements', function (Blueprint $table) {
            $table->id();
            $table->foreignId('product_id')->constrained('products')->cascadeOnDelete();

            // "in"         -> stok masuk (restock manual, retur, dll)
            // "out"        -> stok keluar (dipakai di M3 saat ada transaksi penjualan)
            // "adjustment" -> koreksi manual (stok opname / selisih fisik)
            $table->enum('type', ['in', 'out', 'adjustment']);

            $table->integer('quantity'); // selalu positif, arah ditentukan oleh "type"
            $table->integer('quantity_before');
            $table->integer('quantity_after');

            // reference_type/reference_id: dipakai mulai M3 untuk menautkan
            // pergerakan stok ke order tertentu (polymorphic-style reference),
            // tanpa perlu foreign key kaku ke tabel yang belum tentu ada.
            $table->string('reference_type')->nullable();
            $table->unsignedBigInteger('reference_id')->nullable();

            $table->string('note')->nullable();
            $table->foreignId('created_by')->nullable()->constrained('users')->nullOnDelete();
            $table->timestamps();

            $table->index(['product_id', 'created_at']);
            $table->index(['reference_type', 'reference_id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('stock_movements');
    }
};
