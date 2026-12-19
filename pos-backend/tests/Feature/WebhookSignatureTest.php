<?php

namespace Tests\Feature;

use App\Models\CashierSession;
use App\Models\Order;
use App\Models\Payment;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\Feature\Concerns\CreatesTestData;
use Tests\TestCase;

class WebhookSignatureTest extends TestCase
{
    use CreatesTestData, RefreshDatabase;

    private function createPendingQrisOrder(): array
    {
        ['store' => $store, 'cashier' => $cashier] = $this->createStoreWithUsers();
        $product = $this->createProductWithStock($store, price: 10000, quantity: 20);

        $session = CashierSession::create([
            'store_id' => $store->id,
            'user_id' => $cashier->id,
            'opening_balance' => 100000,
            'status' => 'open',
            'opened_at' => now(),
        ]);

        $order = Order::create([
            'store_id' => $store->id,
            'cashier_session_id' => $session->id,
            'cashier_id' => $cashier->id,
            'order_number' => 'INV-TEST-'.uniqid(),
            'subtotal' => 10000,
            'discount' => 0,
            'tax' => 0,
            'total' => 10000,
            'payment_method' => 'qris',
            'status' => 'pending',
        ]);

        $order->items()->create([
            'product_id' => $product->id,
            'product_name' => $product->name,
            'price' => 10000,
            'quantity' => 1,
            'subtotal' => 10000,
        ]);

        $payment = Payment::create([
            'order_id' => $order->id,
            'gateway' => 'midtrans',
            'gateway_ref_id' => 'test-txn-'.uniqid(),
            'status' => 'pending',
            'amount' => 10000,
        ]);

        return compact('order', 'payment', 'product');
    }

    public function test_webhook_with_invalid_signature_is_rejected(): void
    {
        ['order' => $order] = $this->createPendingQrisOrder();

        $response = $this->postJson('/api/v1/webhooks/midtrans', [
            'order_id' => $order->order_number,
            'status_code' => '200',
            'gross_amount' => '10000.00',
            'transaction_status' => 'settlement',
            'signature_key' => 'signature-palsu-asal-asalan',
        ]);

        $response->assertStatus(403);

        // Pastikan order TIDAK ikut berubah status meski signature palsu.
        $order->refresh();
        $this->assertSame('pending', $order->status);
    }

    public function test_webhook_with_valid_signature_confirms_payment_and_reduces_stock(): void
    {
        ['order' => $order, 'product' => $product] = $this->createPendingQrisOrder();

        $serverKey = config('services.midtrans.server_key');
        $statusCode = '200';
        $grossAmount = '10000.00';

        // Hitung signature persis sesuai algoritma Midtrans (harus sama
        // dengan yang dipakai MidtransGateway::verifySignature()).
        $signature = hash('sha512', $order->order_number.$statusCode.$grossAmount.$serverKey);

        $response = $this->postJson('/api/v1/webhooks/midtrans', [
            'order_id' => $order->order_number,
            'status_code' => $statusCode,
            'gross_amount' => $grossAmount,
            'transaction_status' => 'settlement',
            'signature_key' => $signature,
        ]);

        $response->assertOk();

        $order->refresh();
        $this->assertSame('paid', $order->status);

        // Stok baru berkurang SETELAH webhook konfirmasi paid (bukan saat
        // order dibuat) - inti desain QRIS sejak M4.
        $product->refresh();
        $this->assertSame(19, $product->stock->quantity);
    }

    public function test_duplicate_webhook_does_not_reduce_stock_twice(): void
    {
        ['order' => $order, 'product' => $product] = $this->createPendingQrisOrder();

        $serverKey = config('services.midtrans.server_key');
        $statusCode = '200';
        $grossAmount = '10000.00';
        $signature = hash('sha512', $order->order_number.$statusCode.$grossAmount.$serverKey);

        $payload = [
            'order_id' => $order->order_number,
            'status_code' => $statusCode,
            'gross_amount' => $grossAmount,
            'transaction_status' => 'settlement',
            'signature_key' => $signature,
        ];

        // Kirim webhook yang sama 2 kali (simulasi retry Midtrans).
        $this->postJson('/api/v1/webhooks/midtrans', $payload)->assertOk();
        $this->postJson('/api/v1/webhooks/midtrans', $payload)->assertOk();

        $product->refresh();
        // Harus tetap 19 (berkurang 1x saja), bukan 18.
        $this->assertSame(19, $product->stock->quantity);
    }
}
