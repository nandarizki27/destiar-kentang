<?php

namespace Database\Seeders;

use App\Models\Store;
use App\Models\User;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\Hash;

class DemoStoreSeeder extends Seeder
{
    public function run(): void
    {
        $store = Store::firstOrCreate(
            ['slug' => 'cimol-stick-kentang-demo'],
            [
                'name' => 'Cimol Stick Kentang - Demo',
                'phone' => '081234567890',
                'address' => 'Semarang, Jawa Tengah',
                'is_active' => true,
            ]
        );

        $owner = User::firstOrCreate(
            ['email' => 'owner@demo.test'],
            [
                'store_id' => $store->id,
                'name' => 'Demo Owner',
                'password' => Hash::make('password123'),
                'is_active' => true,
                'email_verified_at' => now(),
            ]
        );
        $owner->syncRoles(['owner']);

        $cashier = User::firstOrCreate(
            ['email' => 'kasir@demo.test'],
            [
                'store_id' => $store->id,
                'name' => 'Demo Kasir',
                'password' => Hash::make('password123'),
                'is_active' => true,
                'email_verified_at' => now(),
            ]
        );
        $cashier->syncRoles(['cashier']);

        $this->command->info('Demo store & user berhasil di-seed.');
        $this->command->info('Owner  -> owner@demo.test / password123');
        $this->command->info('Kasir  -> kasir@demo.test / password123');
    }
}
