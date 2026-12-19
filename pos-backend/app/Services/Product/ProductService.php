<?php

namespace App\Services\Product;

use App\Models\Product;
use App\Models\User;
use App\Repositories\Contracts\ProductRepositoryInterface;
use App\Services\ActivityLog\ActivityLogServiceInterface;
use App\Services\Stock\StockServiceInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\ModelNotFoundException;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;

class ProductService implements ProductServiceInterface
{
    public function __construct(
        private readonly ProductRepositoryInterface $productRepository,
        private readonly StockServiceInterface $stockService,
        private readonly ActivityLogServiceInterface $activityLogService,
    ) {
    }

    public function list(int $storeId, int $perPage, ?int $categoryId = null, ?string $search = null): LengthAwarePaginator
    {
        return $this->productRepository->paginate($storeId, $perPage, $categoryId, $search);
    }

    public function find(int $id, int $storeId): Product
    {
        $product = $this->productRepository->findById($id, $storeId);

        if (! $product) {
            throw new ModelNotFoundException();
        }

        return $product;
    }

    public function create(User $actor, array $data, ?UploadedFile $image = null): Product
    {
        $product = DB::transaction(function () use ($actor, $data, $image) {
            $imagePath = $image ? $this->storeImage($image) : null;

            $product = $this->productRepository->create([
                'store_id' => $actor->store_id,
                'category_id' => $data['category_id'],
                'name' => $data['name'],
                'sku' => $data['sku'] ?? null,
                'price' => $data['price'],
                'cost_price' => $data['cost_price'] ?? null,
                'image_path' => $imagePath,
                'is_active' => $data['is_active'] ?? true,
            ]);

            // Setiap produk baru otomatis punya baris stok (default 0 atau
            // sesuai initial_stock yang dikirim), supaya tidak ada produk
            // "yatim" tanpa data stok yang bisa menyebabkan error null di M3.
            $this->stockService->createInitialStock($product, (int) ($data['initial_stock'] ?? 0));

            return $this->productRepository->findById($product->id, $actor->store_id);
        });

        $this->activityLogService->log($actor, 'product.created', "Membuat produk \"{$product->name}\"");

        return $product;
    }

    public function update(User $actor, int $id, array $data, ?UploadedFile $image = null): Product
    {
        $product = $this->find($id, $actor->store_id);

        $updateData = collect($data)->only([
            'category_id', 'name', 'sku', 'price', 'cost_price', 'is_active',
        ])->toArray();

        if ($image) {
            $this->deleteImageIfExists($product->image_path);
            $updateData['image_path'] = $this->storeImage($image);
        }

        $updated = $this->productRepository->update($product, $updateData);

        $this->activityLogService->log($actor, 'product.updated', "Memperbarui produk \"{$updated->name}\"");

        return $updated;
    }

    public function delete(User $actor, int $id): void
    {
        $product = $this->find($id, $actor->store_id);
        $productName = $product->name;

        $this->deleteImageIfExists($product->image_path);
        $this->productRepository->delete($product);

        $this->activityLogService->log($actor, 'product.deleted', "Menghapus produk \"{$productName}\"");
    }

    /**
     * Menyimpan file gambar dengan nama unik (hasil hashName Laravel),
     * mencegah collision dan mencegah user menebak/override file orang lain.
     * Validasi MIME & ukuran sudah dilakukan di StoreProductRequest, bukan
     * di sini, supaya Form Request tetap jadi satu-satunya lapisan validasi input.
     */
    private function storeImage(UploadedFile $image): string
    {
        $disk = config('pos.upload.product_image_disk');

        return $image->store('products', $disk);
    }

    private function deleteImageIfExists(?string $path): void
    {
        if ($path) {
            Storage::disk(config('pos.upload.product_image_disk'))->delete($path);
        }
    }
}
