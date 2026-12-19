<?php

namespace Tests\Feature;

use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\Feature\Concerns\CreatesTestData;
use Tests\TestCase;

class RbacEnforcementTest extends TestCase
{
    use CreatesTestData, RefreshDatabase;

    public function test_cashier_cannot_access_sales_report(): void
    {
        ['cashier' => $cashier] = $this->createStoreWithUsers();
        $token = $this->tokenFor($cashier);

        $response = $this->withHeader('Authorization', "Bearer {$token}")
            ->getJson('/api/v1/reports/summary');

        $response->assertStatus(403);
    }

    public function test_owner_can_access_sales_report(): void
    {
        ['owner' => $owner] = $this->createStoreWithUsers();
        $token = $this->tokenFor($owner);

        $response = $this->withHeader('Authorization', "Bearer {$token}")
            ->getJson('/api/v1/reports/summary');

        $response->assertOk();
    }

    public function test_cashier_cannot_manage_employees(): void
    {
        ['cashier' => $cashier] = $this->createStoreWithUsers();
        $token = $this->tokenFor($cashier);

        $response = $this->withHeader('Authorization', "Bearer {$token}")
            ->getJson('/api/v1/employees');

        $response->assertStatus(403);
    }

    public function test_cashier_cannot_see_product_cost_price(): void
    {
        ['store' => $store, 'cashier' => $cashier] = $this->createStoreWithUsers();
        $product = $this->createProductWithStock($store);
        $product->update(['cost_price' => 5000]);

        $token = $this->tokenFor($cashier);

        $response = $this->withHeader('Authorization', "Bearer {$token}")
            ->getJson("/api/v1/products/{$product->id}");

        $response->assertOk();
        // cost_price harus tersembunyi di response untuk kasir (defense in
        // depth di ProductResource, bukan cuma soal permission).
        $this->assertArrayNotHasKey('cost_price', $response->json('data'));
    }

    public function test_unauthenticated_request_is_rejected(): void
    {
        $response = $this->getJson('/api/v1/products');

        $response->assertStatus(401);
    }
}
