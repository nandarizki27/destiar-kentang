<?php

namespace Database\Seeders;

use App\Models\Category;
use App\Models\Product;
use App\Models\Store;
use Illuminate\Database\Seeder;

class DemoProductSeeder extends Seeder
{
    public function run(): void
    {
        $store = Store::where('slug', 'cimol-stick-kentang-demo')->first();

        if (! $store) {
            $this->command->warn('Store demo tidak ditemukan, jalankan DemoStoreSeeder terlebih dahulu.');

            return;
        }

        $categoryOriginal = Category::firstOrCreate(
            ['store_id' => $store->id, 'name' => 'Cimol Original'],
            ['is_active' => true]
        );

        $categoryKentang = Category::firstOrCreate(
            ['store_id' => $store->id, 'name' => 'Stick Kentang'],
            ['is_active' => true]
        );

        $products = [
            ['category_id' => $categoryOriginal->id, 'name' => 'Cimol Pedas Level 1', 'sku' => 'CML-001', 'price' => 10000, 'cost_price' => 6000, 'stock' => 50],
            ['category_id' => $categoryOriginal->id, 'name' => 'Cimol Pedas Level 3', 'sku' => 'CML-003', 'price' => 12000, 'cost_price' => 7000, 'stock' => 30],
            ['category_id' => $categoryKentang->id, 'name' => 'Stick Kentang Original', 'sku' => 'SKK-001', 'price' => 15000, 'cost_price' => 9000, 'stock' => 20],
        ];

        foreach ($products as $item) {
            $product = Product::firstOrCreate(
                ['store_id' => $store->id, 'sku' => $item['sku']],
                [
                    'category_id' => $item['category_id'],
                    'name' => $item['name'],
                    'price' => $item['price'],
                    'cost_price' => $item['cost_price'],
                    'is_active' => true,
                ]
            );

            if (! $product->stock) {
                $product->stock()->create([
                    'quantity' => $item['stock'],
                    'min_stock_alert' => config('pos.stock.default_min_stock_alert'),
                ]);
            }
        }

        $this->command->info('Demo kategori & produk berhasil di-seed.');
    }
}
