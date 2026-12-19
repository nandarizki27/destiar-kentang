<?php

namespace App\Services\Stock;

use App\Exceptions\InsufficientStockException;
use App\Models\Product;
use App\Models\ProductStock;
use App\Models\User;
use App\Notifications\LowStockNotification;
use App\Repositories\Contracts\StockRepositoryInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Notification;

class StockService implements StockServiceInterface
{
    public function __construct(
        private readonly StockRepositoryInterface $stockRepository,
    ) {
    }

    public function createInitialStock(Product $product, int $initialQuantity): ProductStock
    {
        return $this->stockRepository->createInitial(
            product: $product,
            quantity: $initialQuantity,
            minStockAlert: config('pos.stock.default_min_stock_alert'),
        );
    }

    /**
     * Menyesuaikan stok produk.
     *
     * Arti parameter $quantity berbeda tergantung $type:
     * - 'in'  / 'out'    : magnitude perubahan (harus > 0), ditambah/dikurangi dari stok berjalan.
     * - 'adjustment'     : angka HASIL AKHIR stok (dipakai untuk stok opname / koreksi fisik).
     *
     * Menggunakan DB transaction + row lock (lockForUpdate) untuk mencegah
     * race condition ketika dua request mengubah stok produk yang sama
     * secara bersamaan (misal 2 kasir checkout produk sama di waktu hampir sama).
     */
    public function adjust(
        Product $product,
        string $type,
        int $quantity,
        ?string $note,
        User $actor,
        ?string $referenceType = null,
        ?int $referenceId = null,
    ): ProductStock {
        $updatedStock = DB::transaction(function () use ($product, $type, $quantity, $note, $actor, $referenceType, $referenceId) {
            $stock = $this->stockRepository->lockForUpdate($product->id);

            $quantityBefore = $stock->quantity;
            $movementQuantity = $quantity;

            $quantityAfter = match ($type) {
                'in' => $quantityBefore + $quantity,
                'out' => $quantityBefore - $quantity,
                'adjustment' => $quantity,
            };

            if ($type === 'out' && $quantityAfter < 0) {
                throw new InsufficientStockException($product->name, $quantity, $quantityBefore);
            }

            if ($type === 'adjustment') {
                // Untuk movement log, simpan selisihnya (bisa negatif) supaya
                // riwayat tetap informatif ("stok dikoreksi -3" misalnya).
                $movementQuantity = $quantityAfter - $quantityBefore;
            }

            $stock->update(['quantity' => $quantityAfter]);

            $this->stockRepository->recordMovement([
                'product_id' => $product->id,
                'type' => $type,
                'quantity' => $movementQuantity,
                'quantity_before' => $quantityBefore,
                'quantity_after' => $quantityAfter,
                'note' => $note,
                'created_by' => $actor->id,
                'reference_type' => $referenceType,
                'reference_id' => $referenceId,
            ]);

            $updated = $stock->fresh();

            // Notifikasi hanya dikirim tepat saat TRANSISI dari "aman" ke
            // "menipis" (bukan tiap kali stok berubah selama masih di bawah
            // ambang batas) - mencegah spam notifikasi berulang-ulang untuk
            // produk yang memang stoknya sedang menipis dalam waktu lama.
            if ($quantityBefore > $updated->min_stock_alert && $updated->quantity <= $updated->min_stock_alert) {
                $this->notifyLowStock($product, $updated->quantity);
            }

            return $updated;
        });

        return $updatedStock;
    }

    public function history(int $productId, int $perPage): LengthAwarePaginator
    {
        return $this->stockRepository->movementHistory($productId, $perPage);
    }

    private function notifyLowStock(Product $product, int $currentQuantity): void
    {
        $owners = User::where('store_id', $product->store_id)->role('owner')->get();

        if ($owners->isNotEmpty()) {
            Notification::send($owners, new LowStockNotification($product, $currentQuantity));
        }
    }
}
