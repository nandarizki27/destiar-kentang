<?php

namespace Tests\Feature;

use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\Feature\Concerns\CreatesTestData;
use Tests\TestCase;

class CheckoutSecurityTest extends TestCase
{
    use CreatesTestData, RefreshDatabase;

    private function openCashierSession(string $token): void
    {
        $this->withHeader('Authorization', "Bearer {$token}")
            ->postJson('/api/v1/cashier-sessions/open', ['opening_balance' => 100000])
            ->assertCreated();
    }

    public function test_checkout_is_rejected_without_active_cashier_session(): void
    {
        ['store' => $store, 'cashier' => $cashier] = $this->createStoreWithUsers();
        $product = $this->createProductWithStock($store, price: 10000, quantity: 20);
        $token = $this->tokenFor($cashier);

        $response = $this->withHeader('Authorization', "Bearer {$token}")
            ->postJson('/api/v1/orders', [
                'items' => [['product_id' => $product->id, 'quantity' => 1]],
                'payment_method' => 'cash',
                'paid_amount' => 10000,
            ]);

        $response->assertStatus(409);
    }

    public function test_price_sent_by_client_is_ignored_server_uses_database_price(): void
    {
        ['store' => $store, 'cashier' => $cashier] = $this->createStoreWithUsers();
        $product = $this->createProductWithStock($store, price: 10000, quantity: 20);
        $token = $this->tokenFor($cashier);
        $this->openCashierSession($token);

        // Kasir/attacker mencoba menyelipkan harga palsu di body request.
        $response = $this->withHeader('Authorization', "Bearer {$token}")
            ->postJson('/api/v1/orders', [
                'items' => [[
                    'product_id' => $product->id,
                    'quantity' => 1,
                    'price' => 1, // <- diabaikan, tidak ada di validated() StoreOrderRequest
                ]],
                'payment_method' => 'cash',
                'paid_amount' => 10000,
            ]);

        $response->assertCreated();
        // Total harus tetap Rp10.000 (harga asli dari DB), bukan Rp1.
        $this->assertSame(10000, $response->json('data.total'));
    }

    public function test_checkout_rejected_when_paid_amount_less_than_total(): void
    {
        ['store' => $store, 'cashier' => $cashier] = $this->createStoreWithUsers();
        $product = $this->createProductWithStock($store, price: 10000, quantity: 20);
        $token = $this->tokenFor($cashier);
        $this->openCashierSession($token);

        $response = $this->withHeader('Authorization', "Bearer {$token}")
            ->postJson('/api/v1/orders', [
                'items' => [['product_id' => $product->id, 'quantity' => 2]], // total 20.000
                'payment_method' => 'cash',
                'paid_amount' => 5000,
            ]);

        $response->assertStatus(422);
    }

    public function test_checkout_rejected_when_stock_insufficient(): void
    {
        ['store' => $store, 'cashier' => $cashier] = $this->createStoreWithUsers();
        $product = $this->createProductWithStock($store, price: 10000, quantity: 2);
        $token = $this->tokenFor($cashier);
        $this->openCashierSession($token);

        $response = $this->withHeader('Authorization', "Bearer {$token}")
            ->postJson('/api/v1/orders', [
                'items' => [['product_id' => $product->id, 'quantity' => 10]], // stok cuma 2
                'payment_method' => 'cash',
                'paid_amount' => 100000,
            ]);

        $response->assertStatus(422);

        // Pastikan stok TIDAK ikut berkurang meski sebagian proses sempat
        // jalan (DB transaction harus rollback penuh).
        $product->refresh();
        $this->assertSame(2, $product->stock->quantity);
    }

    public function test_successful_cash_checkout_reduces_stock(): void
    {
        ['store' => $store, 'cashier' => $cashier] = $this->createStoreWithUsers();
        $product = $this->createProductWithStock($store, price: 10000, quantity: 20);
        $token = $this->tokenFor($cashier);
        $this->openCashierSession($token);

        $response = $this->withHeader('Authorization', "Bearer {$token}")
            ->postJson('/api/v1/orders', [
                'items' => [['product_id' => $product->id, 'quantity' => 3]],
                'payment_method' => 'cash',
                'paid_amount' => 50000,
            ]);

        $response->assertCreated();
        $this->assertSame('paid', $response->json('data.status'));
        $this->assertSame(20000, $response->json('data.change_amount')); // 50000 - 30000

        $product->refresh();
        $this->assertSame(17, $product->stock->quantity);
    }

    public function test_cashier_cannot_see_other_cashiers_order(): void
    {
        ['store' => $store, 'cashier' => $cashierA] = $this->createStoreWithUsers();
        $cashierB = \App\Models\User::create([
            'store_id' => $store->id,
            'name' => 'Cashier B',
            'email' => 'cashierb-'.uniqid().'@test.local',
            'password' => bcrypt('password123'),
            'is_active' => true,
            'email_verified_at' => now(),
        ]);
        $cashierB->assignRole('cashier');

        $product = $this->createProductWithStock($store);
        $tokenA = $this->tokenFor($cashierA);
        $this->openCashierSession($tokenA);

        $order = $this->withHeader('Authorization', "Bearer {$tokenA}")
            ->postJson('/api/v1/orders', [
                'items' => [['product_id' => $product->id, 'quantity' => 1]],
                'payment_method' => 'cash',
                'paid_amount' => 10000,
            ])->json('data');

        $tokenB = $this->tokenFor($cashierB);

        // Reset cache guard sebelum request kedua - tanpa ini, Laravel bisa
        // saja masih memakai hasil autentikasi cashierA dari request pertama
        // (lihat penjelasan di AuthTest::test_authenticated_user_can_logout).
        auth()->forgetGuards();

        $this->withHeader('Authorization', "Bearer {$tokenB}")
            ->getJson("/api/v1/orders/{$order['id']}")
            ->assertStatus(403);
    }
}
