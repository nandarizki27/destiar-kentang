<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Tabel stores merepresentasikan satu UMKM/tenant.
     * Untuk saat ini sistem berjalan single-tenant (hanya 1 baris di tabel ini),
     * tapi seluruh tabel transaksional (users, products, orders, dll) sudah
     * mereferensikan store_id sejak awal. Ini membuat migrasi ke multi-tenant
     * SaaS nanti tidak memerlukan perubahan skema besar-besaran,
     * cukup menambah mekanisme tenant resolution (misal via subdomain/header).
     */
    public function up(): void
    {
        Schema::create('stores', function (Blueprint $table) {
            $table->id();
            $table->string('name');
            $table->string('slug')->unique();
            $table->string('phone', 20)->nullable();
            $table->string('address')->nullable();
            $table->boolean('is_active')->default(true);
            $table->timestamps();

            $table->index('is_active');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('stores');
    }
};
