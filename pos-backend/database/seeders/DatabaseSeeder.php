<?php

namespace Database\Seeders;

use Illuminate\Database\Seeder;

class DatabaseSeeder extends Seeder
{
    public function run(): void
    {
        $this->call([
            RolePermissionSeeder::class, // harus dijalankan lebih dulu
            DemoStoreSeeder::class,      // baru assign role ke user
            DemoProductSeeder::class,    // butuh store yang sudah ada
        ]);
    }
}
