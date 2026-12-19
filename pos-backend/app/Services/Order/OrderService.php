<?php

namespace App\Services\Order;

use App\Events\OrderCreated;
use App\Events\OrderStatusChanged;
use App\Exceptions\InsufficientPaymentException;
use App\Exceptions\OrderNotRefundableException;
use App\Exceptions\PaymentGatewayException;
use App\Models\Order;
use App\Models\Promotion;
use App\Models\User;
use App\Repositories\Contracts\OrderRepositoryInterface;
use App\Repositories\Contracts\ProductRepositoryInterface;
use App\Services\ActivityLog\ActivityLogServiceInterface;
use App\Services\CashierSession\CashierSessionServiceInterface;
use App\Services\Payment\PaymentServiceInterface;
use App\Services\Promotion\PromotionServiceInterface;
use App\Services\Stock\StockServiceInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\ModelNotFoundException;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Str;

class OrderService implements OrderServiceInterface
{
    public function __construct(
        private readonly OrderRepositoryInterface $orderRepository,
        private readonly ProductRepositoryInterface $productRepository,
        private readonly StockServiceInterface $stockService,
        private readonly CashierSessionServiceInterface $cashierSessionService,
        private readonly PaymentServiceInterface $paymentService,
        private readonly PromotionServiceInterface $promotionService,
        private readonly ActivityLogServiceInterface $activityLogService,
    ) {
    }

    public function checkout(
        User $cashier,
        array $items,
        string $paymentMethod,
        ?int $paidAmount,
        ?int $promotionId = null,
    ): Order {
        $session = $this->cashierSessionService->requireActiveSession($cashier);
        $isCash = $paymentMethod === 'cash';

        $promotion = $promotionId ? $this->promotionService->find($promotionId, $cashier->store_id) : null;

        $order = DB::transaction(function () use ($cashier, $items, $paymentMethod, $paidAmount, $session, $isCash, $promotion) {
            [$resolvedItems, $subtotal] = $this->resolveItemsAndSubtotal($items, $cashier->store_id);

            $discount = $promotion
                ? $this->promotionService->calculateDiscount($promotion, $subtotal, $resolvedItems)
                : 0;

            $total = $subtotal - $discount;

            if ($isCash && $paidAmount < $total) {
                throw new InsufficientPaymentException($total, $paidAmount);
            }

            // Hitung nomor antrean HANYA jika TUNAI (langsung paid).
            // Dihitung berdasarkan cashier_session_id agar reset saat buka sesi baru.
            $queueNumber = null;
            if ($isCash) {
                $queueNumber = $this->getNextQueueNumber($session->id);
            }

            $order = $this->orderRepository->create([
                'store_id' => $cashier->store_id,
                'cashier_session_id' => $session->id,
                'cashier_id' => $cashier->id,
                'promotion_id' => $promotion?->id,
                'order_number' => $this->generateOrderNumber($cashier->store_id),
                'queue_number' => $queueNumber,
                'subtotal' => $subtotal,
                'discount' => $discount,
                'tax' => 0,
                'total' => $total,
                'payment_method' => $paymentMethod,
                'status' => $isCash ? 'paid' : 'pending',
                'paid_amount' => $isCash ? $paidAmount : null,
                'change_amount' => $isCash ? $paidAmount - $total : null,
                'paid_at' => $isCash ? now() : null,
            ]);

            foreach ($resolvedItems as $resolved) {
                $this->orderRepository->createItem([
                    'order_id' => $order->id,
                    'product_id' => $resolved['product']->id,
                    'product_name' => $resolved['product']->name,
                    'price' => $resolved['price'],
                    'quantity' => $resolved['quantity'],
                    'subtotal' => $resolved['subtotal'],
                ]);

                if ($isCash) {
                    $this->stockService->adjust(
                        product: $resolved['product'],
                        type: 'out',
                        quantity: $resolved['quantity'],
                        note: "Penjualan order #{$order->order_number}",
                        actor: $cashier,
                        referenceType: Order::class,
                        referenceId: $order->id,
                    );
                }
            }

            return $order;
        });

        if (! $isCash) {
            try {
                $this->paymentService->createQrisPayment($order);
            } catch (PaymentGatewayException $e) {
                Log::warning('QRIS charge failed, cancelling order', [
                    'order_number' => $order->order_number,
                    'error' => $e->getMessage(),
                ]);

                $this->cancel($order);

                throw $e;
            }
        }

        $finalOrder = Order::with(['items', 'cashier', 'store', 'payments'])
            ->where('store_id', $cashier->store_id)
            ->findOrFail($order->id);

        OrderCreated::dispatch($finalOrder);
        $this->activityLogService->log(
            $cashier,
            'order.created',
            "Transaksi #{$finalOrder->order_number} sebesar Rp{$finalOrder->total}"
        );

        return $finalOrder;
    }

    public function find(int $id, int $storeId): Order
    {
        $order = Order::with(['items', 'cashier', 'store', 'payments'])
            ->where('store_id', $storeId)
            ->find($id);

        if (! $order) {
            throw new ModelNotFoundException();
        }

        return $order;
    }

    public function list(int $storeId, int $perPage, array $filters = []): LengthAwarePaginator
    {
        return $this->orderRepository->paginate($storeId, $perPage, $filters);
    }

    public function confirmPayment(Order $order): Order
    {
        if ($order->status === 'paid') {
            return $order;
        }

        return DB::transaction(function () use ($order) {
            foreach ($order->items as $item) {
                if (! $item->product_id) {
                    continue;
                }

                $product = $this->productRepository->findById($item->product_id, $order->store_id);

                if ($product) {
                    $this->stockService->adjust(
                        product: $product,
                        type: 'out',
                        quantity: $item->quantity,
                        note: "Penjualan order #{$order->order_number} (QRIS)",
                        actor: $order->cashier,
                        referenceType: Order::class,
                        referenceId: $order->id,
                    );
                }
            }

            // Tetapkan nomor antrean jika masih null (khusus QRIS yang baru lunas).
            // Diambil berdasarkan cashier_session_id pesanan ini.
            $queueNumber = $order->queue_number;
            if (! $queueNumber) {
                $queueNumber = $this->getNextQueueNumber($order->cashier_session_id);
            }

            $order->update([
                'status' => 'paid',
                'queue_number' => $queueNumber,
                'paid_amount' => $order->total,
                'change_amount' => 0,
                'paid_at' => now(),
            ]);

            $updatedOrder = $order->fresh(['items', 'cashier', 'store', 'payments']);

            OrderStatusChanged::dispatch($updatedOrder);

            return $updatedOrder;
        });
    }

    /**
     * Membatalkan pesanan (mengimplementasikan OrderServiceInterface::cancel).
     * Jika pesanan QRIS masih pending, trigger pembatalan ke Midtrans.
     * Mengembalikan array sesuai kontrak OrderServiceInterface::cancel.
     */
    public function cancel(Order $order): array
    {
        if ($order->payment_method === 'qris' && $order->status === 'pending') {
            try {
                $this->paymentService->cancelPayment($order);
            } catch (\Exception $e) {
                Log::warning("Gagal membatalkan transaksi di Midtrans untuk order #{$order->order_number}: {$e->getMessage()}");
            }
        }

        $order->update(['status' => 'cancelled']);

        $updatedOrder = $order->fresh(['items', 'cashier', 'store', 'payments']);

        OrderStatusChanged::dispatch($updatedOrder);

        return $updatedOrder->toArray();
    }

    /**
     * Alias method bertipe Order jika masih dipanggil di bagian internal service/checkout.
     */
    public function markAsCancelled(Order $order): Order
    {
        $this->cancel($order);

        return $order->fresh(['items', 'cashier', 'store', 'payments']);
    }

    public function markAsRefunded(Order $order, ?string $reason = null): Order
    {
        if ($order->status === 'refunded') {
            return $order;
        }

        $order->update([
            'status' => 'refunded',
            'refund_reason' => $reason,
            'refunded_at' => now(),
        ]);

        $updatedOrder = $order->fresh(['items', 'cashier', 'store', 'payments']);

        OrderStatusChanged::dispatch($updatedOrder);

        return $updatedOrder;
    }

    public function refund(Order $order, User $actor, ?string $reason = null): Order
    {
        if ($order->status !== 'paid') {
            throw new OrderNotRefundableException(
                "Order dengan status \"{$order->status}\" tidak bisa direfund. Hanya order dengan status \"paid\" yang bisa direfund."
            );
        }

        if ($order->payment_method === 'qris') {
            $this->paymentService->refundPayment($order, $reason);
        }

        $updatedOrder = $this->markAsRefunded($order, $reason);

        $logMessage = $order->payment_method === 'qris'
            ? "Order #{$order->order_number} sebesar Rp{$order->total} di-refund (QRIS) oleh {$actor->name}"
            : "Order #{$order->order_number} sebesar Rp{$order->total} ditandai refund tunai (dikembalikan manual) oleh {$actor->name}";

        $this->activityLogService->log($actor, 'order.refunded', $logMessage);

        return $updatedOrder;
    }

    /**
     * Hitung nomor antrean urut berdasarkan sesi kasir aktif.
     * Reset ke 1 setiap kali sesi kasir baru dibuka.
     */
    private function getNextQueueNumber(int $cashierSessionId): int
    {
        $lastQueue = Order::where('cashier_session_id', $cashierSessionId)
            ->whereNotNull('queue_number')
            ->lockForUpdate()
            ->max('queue_number') ?? 0;

        return $lastQueue + 1;
    }

    /**
     * @return array{0: array<int, array{product: \App\Models\Product, quantity: int, price: int, subtotal: int, product_id: int}>, 1: int}
     */
    private function resolveItemsAndSubtotal(array $items, int $storeId): array
    {
        $resolvedItems = [];
        $subtotal = 0;

        foreach ($items as $item) {
            $product = $this->productRepository->findById($item['product_id'], $storeId);

            if (! $product || ! $product->is_active) {
                throw new ModelNotFoundException("Produk dengan ID {$item['product_id']} tidak ditemukan atau tidak aktif.");
            }

            $lineSubtotal = $product->price * $item['quantity'];
            $subtotal += $lineSubtotal;

            $resolvedItems[] = [
                'product' => $product,
                'product_id' => $product->id,
                'quantity' => $item['quantity'],
                'price' => $product->price,
                'subtotal' => $lineSubtotal,
            ];
        }

        return [$resolvedItems, $subtotal];
    }

    private function generateOrderNumber(int $storeId): string
    {
        do {
            $candidate = 'INV-'.now()->format('Ymd').'-'.strtoupper(Str::random(5));
        } while ($this->orderRepository->orderNumberExists($storeId, $candidate));

        return $candidate;
    }
}