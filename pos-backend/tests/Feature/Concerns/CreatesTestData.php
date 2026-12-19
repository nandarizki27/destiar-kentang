<?php

namespace Tests\Feature\Concerns;

use App\Models\Category;
use App\Models\Product;
use App\Models\Store;
use App\Models\User;
use Database\Seeders\RolePermissionSeeder;

trait CreatesTestData
{
    protected function createStoreWithUsers(): array
    {
        // Seeder asli dipakai (bukan bikin role manual di test), supaya
        // test selalu merefleksikan config/permissions.php yang sesungguhnya
        // dipakai aplikasi - kalau developer lupa update seeder saat nambah
        // permission baru, test ini akan ikut gagal (early warning).
        $this->seed(RolePermissionSeeder::class);

        $store = Store::create([
            'name' => 'Test Store',
            'slug' => 'test-store-'.uniqid(),
            'is_active' => true,
        ]);

        $owner = User::create([
            'store_id' => $store->id,
            'name' => 'Test Owner',
            'email' => 'owner-'.uniqid().'@test.local',
            'password' => bcrypt('password123'),
            'is_active' => true,
            'email_verified_at' => now(),
        ]);
        $owner->assignRole('owner');

        $cashier = User::create([
            'store_id' => $store->id,
            'name' => 'Test Cashier',
            'email' => 'cashier-'.uniqid().'@test.local',
            'password' => bcrypt('password123'),
            'is_active' => true,
            'email_verified_at' => now(),
        ]);
        $cashier->assignRole('cashier');

        return compact('store', 'owner', 'cashier');
    }

    protected function createProductWithStock(Store $store, int $price = 10000, int $quantity = 50): Product
    {
        $category = Category::create([
            'store_id' => $store->id,
            'name' => 'Test Category',
            'is_active' => true,
        ]);

        $product = Product::create([
            'store_id' => $store->id,
            'category_id' => $category->id,
            'name' => 'Test Product',
            'price' => $price,
            'is_active' => true,
        ]);

        $product->stock()->create([
            'quantity' => $quantity,
            'min_stock_alert' => 5,
        ]);

        return $product;
    }

    /**
     * Token dengan abilities sesuai permission user - meniru persis apa
     * yang terjadi di AuthService::login(), supaya test RBAC realistis.
     */
    protected function tokenFor(User $user): string
    {
        $abilities = $user->getAllPermissions()->pluck('name')->toArray();

        return $user->createToken('test-token', $abilities)->plainTextToken;
    }
}
