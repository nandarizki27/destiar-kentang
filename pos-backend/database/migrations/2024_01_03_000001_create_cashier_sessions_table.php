<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('cashier_sessions', function (Blueprint $table) {
            $table->id();
            $table->foreignId('store_id')->constrained('stores')->cascadeOnDelete();
            $table->foreignId('user_id')->constrained('users')->cascadeOnDelete();

            $table->unsignedBigInteger('opening_balance');
            $table->unsignedBigInteger('closing_balance')->nullable();
            $table->unsignedBigInteger('expected_balance')->nullable();
            $table->bigInteger('difference')->nullable(); // bisa negatif (kurang) atau positif (lebih)

            $table->enum('status', ['open', 'closed'])->default('open');
            $table->string('note')->nullable();

            $table->timestamp('opened_at')->nullable();
            $table->timestamp('closed_at')->nullable();
            $table->timestamps();

            // Satu user hanya boleh punya 1 sesi berstatus "open" pada satu waktu.
            // Constraint ini ditegakkan di service layer (dicek eksplisit),
            // bukan lewat unique index, karena unique index tidak bisa
            // mensyaratkan "unique WHERE status=open" secara native di MySQL.
            $table->index(['user_id', 'status']);
            $table->index(['store_id', 'status']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('cashier_sessions');
    }
};
